#!/usr/bin/env python3
"""Programador USB para la SPI Flash externa de configuración FPGA (W25Q16JV)."""
import argparse
from datetime import datetime
import hashlib
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

# Resolver las rutas desde el repositorio, sin depender del directorio de ejecución.
ROOT = Path(__file__).resolve().parents[1]
ROMS = ROOT / 'roms'
PENDING_NOR = ROOT / '.operacion_nor_pendiente'

# Reutilizar el cargador SSPI y el transporte USB v7 sin duplicar código.
sys.path.insert(0, str(ROOT / 'micro' / 'pc'))
from fpga_config import execute, read_fs, upload
from protocolo import ErrorProtocolo, MAX_BLOQUE, VERSION, transaccion

# Tabla de inversión de bits por byte (opcional con --bitrev).
_BITREV_TABLE = bytes(int(f'{b:08b}'[::-1], 2) for b in range(256))

# Familia Winbond W25QxxJV utilizada en placas FPGBC (referencia: W25Q16JV = 2 MiB).
KNOWN_CHIPS = {
    (0xEF, 0x40, 0x15): ('Winbond W25Q16JV (IQ/JQ)', 2 * 1024 * 1024),
    (0xEF, 0x70, 0x15): ('Winbond W25Q16JV (IM/JM)', 2 * 1024 * 1024),
    (0xEF, 0x40, 0x16): ('Winbond W25Q32JV (IQ/JQ)', 4 * 1024 * 1024),
    (0xEF, 0x70, 0x16): ('Winbond W25Q32JV (IM/JM)', 4 * 1024 * 1024),
    (0xEF, 0x40, 0x17): ('Winbond W25Q64JV (IQ/JQ)', 8 * 1024 * 1024),
    (0xEF, 0x70, 0x17): ('Winbond W25Q64JV (IM/JM)', 8 * 1024 * 1024),
    (0xEF, 0x40, 0x18): ('Winbond W25Q128JV (IQ/JQ)', 16 * 1024 * 1024),
    (0xEF, 0x70, 0x18): ('Winbond W25Q128JV (IM/JM)', 16 * 1024 * 1024),
}

PAGE_SIZE = 256
SECTOR_SIZE = 4096
BLOCK_SIZE = 65536
# CMD 0x05 admite hasta 4096 bytes: 4 bytes de comando+dirección + 4092 de datos.
MAX_READ_CHUNK = MAX_BLOQUE - 4


class VerificationError(Exception):
    """La verificación final leyó bytes distintos a los esperados."""


def reverse_bits(data: bytes) -> bytes:
    """Invertir el orden de bits dentro de cada byte."""
    return data.translate(_BITREV_TABLE)


def ensure_bridge_bitstream() -> bytes:
    """Compilar fpga/build/flash_bridge.fs solo si falta o cambió."""
    project = ROOT / 'fpga'
    bitstream = project / 'build' / 'flash_bridge.fs'
    make = ['make', '--no-print-directory', '-C', str(project), 'flash-bridge']
    if subprocess.run(make + ['-q']).returncode != 0:
        print('Compilando puente SPI hacia Flash externa...', flush=True)
        if all(shutil.which(t) for t in ('yosys', 'nextpnr-himbaechel', 'gowin_pack')):
            subprocess.run(make, check=True)
        else:
            default = Path.home() / 'gitPackages/digital-logic-design-tools/oss-cad-suite-2026-07-24/environment'
            env = Path(os.environ.get('OSS_CAD_ENV', str(default))).expanduser()
            if not env.is_file():
                raise ValueError('Activa OSS CAD Suite o define OSS_CAD_ENV con la ruta de su archivo environment')
            subprocess.run(['bash', '-c', 'source "$1" && shift && exec "$@"', 'oss-cad', str(env), *make], check=True)
    return read_fs(bitstream)


def load_image(path: Path, bitrev: bool = False) -> bytes:
    """Cargar un bitstream Gowin (.fs) o una imagen binaria cruda (.bin)."""
    suffix = path.suffix.lower()
    if suffix == '.fs':
        data = read_fs(path)
    elif suffix == '.bin':
        data = path.read_bytes()
        if not data:
            raise ValueError('archivo binario vacío')
    else:
        raise ValueError(f'formato no admitido ({path.suffix or "sin extensión"}): usa .fs o .bin')
    return reverse_bits(data) if bitrev else data


def detect_gowin_header(header: bytes) -> str:
    """Inspeccionar los primeros bytes de Flash buscando la firma Gowin A5 C3."""
    if header.startswith(b'\xff' * 16) and len(header) >= 32 and all(b == 0xFF for b in header):
        return 'aparentemente borrada (todo 0xFF)'
    idx = header.find(b'\xa5\xc3')
    if idx != -1 and idx + 2 < len(header):
        nxt = header[idx + 2]
        if nxt == 0x06:
            return f'firma Gowin A5 C3 06 en offset 0x{idx:02X} (MSB-first)'
        if nxt == 0x60:
            return f'firma Gowin A5 C3 60 en offset 0x{idx:02X} (bit-reversed)'
        return f'firma A5 C3 en offset 0x{idx:02X} (siguiente byte 0x{nxt:02X})'
    return 'sin firma Gowin A5 C3 en los primeros bytes'


class UsbSpiBridge:
    """Transporte SPI transparente (CMD 0x05) sobre el protocolo USB v7."""

    def __init__(self, ser):
        self.ser = ser
        self.seq = 0
        status = self.request(0x10)
        if status != bytes([VERSION, 2]):
            raise ErrorProtocolo('FPGA no lista tras cargar el puente; se requiere firmware USB v7')

    def request(self, cmd: int, payload: bytes = b'', timeout: float = 5.0) -> bytes:
        seq = self.seq
        self.seq = (seq + 1) & 0xFF
        return transaccion(self.ser, cmd, seq, payload, esperado=(cmd + 0x80,), timeout=timeout)[1]

    def xfer(self, tx: bytes) -> bytes:
        if not 1 <= len(tx) <= MAX_BLOQUE:
            raise ValueError(f'transferencia SPI fuera de 1..{MAX_BLOQUE} bytes')
        rx = self.request(0x05, tx)
        if len(rx) != len(tx):
            raise ErrorProtocolo('longitud de respuesta SPI inesperada')
        return rx


class SpiFlash:
    """Controlador de Flash SPI NOR estándar (Winbond W25QxxJV) sobre un puente SPI."""

    def __init__(self, xfer):
        self._xfer = xfer

    def wake(self):
        """Despertar la Flash por si estuviera en Deep Power-Down (0xAB)."""
        self._xfer(b'\xab')
        time.sleep(0.001)

    def read_jedec_id(self) -> tuple[int, int, int]:
        rx = self._xfer(b'\x9f\x00\x00\x00')
        return (rx[1], rx[2], rx[3])

    def identify(self) -> tuple[tuple[int, int, int], str, int]:
        self.wake()
        jedec = self.read_jedec_id()
        if jedec in ((0x00, 0x00, 0x00), (0xFF, 0xFF, 0xFF)):
            raise ErrorProtocolo(
                f'JEDEC ID inválido ({jedec[0]:02X} {jedec[1]:02X} {jedec[2]:02X}): '
                'la Flash externa no respondió; comprueba flash_bridge.fs y pines MSPI (93-96)'
            )
        if jedec not in KNOWN_CHIPS:
            raise ErrorProtocolo(
                f'Flash SPI desconocida: JEDEC {jedec[0]:02X} {jedec[1]:02X} {jedec[2]:02X} '
                '(se esperaba Winbond W25Q16JV: EF 40 15)'
            )
        name, capacity = KNOWN_CHIPS[jedec]
        return jedec, name, capacity

    def read_unique_id(self) -> bytes:
        return self._xfer(b'\x4b' + bytes(12))[5:13]

    def read_sr1(self) -> int:
        return self._xfer(b'\x05\x00')[1]

    def read_sr2(self) -> int:
        return self._xfer(b'\x35\x00')[1]

    def read_sr3(self) -> int:
        return self._xfer(b'\x15\x00')[1]

    def check_unprotected(self):
        sr1 = self.read_sr1()
        sr2 = self.read_sr2()
        bp = (sr1 >> 2) & 0x07
        cmp_bit = (sr2 >> 6) & 0x01
        if bp != 0 or cmp_bit != 0:
            raise ErrorProtocolo(
                f'Flash protegida contra escritura (SR1=0x{sr1:02X}, SR2=0x{sr2:02X}, '
                f'BP={bp}, CMP={cmp_bit}); no se borra ni escribe'
            )

    def wait_ready(self, timeout: float = 5.0, poll_interval: float = 0.005):
        deadline = time.monotonic() + timeout
        while True:
            sr1 = self.read_sr1()
            if (sr1 & 0x01) == 0:
                return
            if time.monotonic() >= deadline:
                raise ErrorProtocolo(f'timeout esperando fin de operación Flash (SR1=0x{sr1:02X})')
            if poll_interval > 0:
                time.sleep(poll_interval)

    def write_enable(self):
        self._xfer(b'\x06')
        sr1 = self.read_sr1()
        if (sr1 & 0x02) == 0:
            raise ErrorProtocolo(f'Write Enable (WEL) no se activó (SR1=0x{sr1:02X})')

    def read(self, addr: int, length: int, progress: bool = False) -> bytes:
        if addr < 0 or length < 1 or addr + length > 0x1000000:
            raise ValueError('rango de lectura fuera de 24 bits')
        out = bytearray()
        end = addr + length
        pos = addr
        chunks = 0
        while pos < end:
            n = min(MAX_READ_CHUNK, end - pos)
            cmd = b'\x03' + pos.to_bytes(3, 'big') + bytes(n)
            rx = self._xfer(cmd)
            out.extend(rx[4:])
            pos += n
            chunks += 1
            if progress and (chunks % 16 == 0 or pos == end):
                done = pos - addr
                print(f'\rLectura: {done}/{length} bytes ({done / length:.1%})', end='', flush=True)
        if progress:
            print()
        return bytes(out)

    def erase_block_64k(self, addr: int):
        if addr % BLOCK_SIZE != 0 or not 0 <= addr < 0x1000000:
            raise ValueError(f'dirección de bloque 64 KiB no alineada: 0x{addr:06X}')
        self.write_enable()
        self._xfer(b'\xd8' + addr.to_bytes(3, 'big'))
        self.wait_ready(timeout=5.0, poll_interval=0.01)

    def erase_region(self, length: int, progress: bool = False) -> int:
        """Borrar desde 0x000000 en bloques de 64 KiB cubriendo length bytes."""
        if length < 1:
            raise ValueError('longitud de borrado inválida')
        limit = ((length + BLOCK_SIZE - 1) // BLOCK_SIZE) * BLOCK_SIZE
        blocks = limit // BLOCK_SIZE
        for idx in range(blocks):
            addr = idx * BLOCK_SIZE
            self.erase_block_64k(addr)
            if progress:
                print(
                    f'\rBorrado 64 KiB: bloque {idx + 1}/{blocks} (0x{addr:06X})',
                    end='',
                    flush=True,
                )
        if progress:
            print()
        return limit

    def program_page(self, addr: int, data: bytes) -> bool:
        """Programar hasta 256 bytes dentro de una misma página; omite páginas 0xFF."""
        if not 1 <= len(data) <= PAGE_SIZE:
            raise ValueError('tamaño de página fuera de 1..256 bytes')
        if (addr & 0xFF) + len(data) > PAGE_SIZE:
            raise ValueError('escritura cruza frontera de página de 256 bytes')
        if all(b == 0xFF for b in data):
            return False
        self.write_enable()
        self._xfer(b'\x02' + addr.to_bytes(3, 'big') + data)
        self.wait_ready(timeout=1.0, poll_interval=0.0)
        return True

    def program(self, addr: int, data: bytes, progress: bool = False) -> tuple[int, int]:
        """Programar data desde addr en páginas de 256 bytes, omitiendo páginas 0xFF."""
        written = 0
        skipped = 0
        total = len(data)
        pos = 0
        pages = 0
        while pos < total:
            page_space = PAGE_SIZE - ((addr + pos) & 0xFF)
            chunk = data[pos:pos + min(page_space, total - pos)]
            if self.program_page(addr + pos, chunk):
                written += len(chunk)
            else:
                skipped += len(chunk)
            pos += len(chunk)
            pages += 1
            if progress and (pages % 64 == 0 or pos == total):
                print(
                    f'\rProgramación: {pos}/{total} bytes ({pos / total:.1%})',
                    end='',
                    flush=True,
                )
        if progress:
            print()
        return written, skipped


def resolve_output_path(name: str | None, overwrite: bool = False) -> Path:
    if name is None:
        name = datetime.now().strftime('flash_ext_%Y%m%d_%H%M%S.bin')
        path = ROMS / name if ROMS.is_dir() else Path(name)
    else:
        path = Path(name).expanduser()
        if not path.suffix:
            path = path.with_suffix('.bin')
    if path.exists() and not overwrite:
        raise ValueError(f'el archivo de salida ya existe: {path} (usa --sobrescribir si deseas reemplazarlo)')
    if not path.parent.is_dir():
        raise ValueError(f'directorio de salida inexistente: {path.parent}')
    return path


def size_arg(text: str) -> int:
    try:
        value = int(text, 0)
    except ValueError as exc:
        raise argparse.ArgumentTypeError('tamaño entero en bytes, decimal o 0xHEX') from exc
    if value < 1:
        raise argparse.ArgumentTypeError('el tamaño debe ser >= 1')
    return value


def verify_flash(flash: SpiFlash, expected: bytes, label: str = 'Verificación') -> bytes:
    print(f'{label}: leyendo {len(expected)} bytes...', flush=True)
    t0 = time.monotonic()
    actual = flash.read(0, len(expected), progress=True)
    elapsed = time.monotonic() - t0
    print(f'{label}: {elapsed:.3f} s; SHA256={hashlib.sha256(actual).hexdigest()}', flush=True)
    if actual != expected:
        diffs = 0
        for off, (got, want) in enumerate(zip(actual, expected)):
            if got != want:
                if diffs < 16:
                    print(f'  0x{off:06X}: leído {got:02X}, esperado {want:02X}')
                diffs += 1
        print('SHA256 esperado: ' + hashlib.sha256(expected).hexdigest())
        raise VerificationError(f'{diffs} bytes diferentes en la Flash externa')
    print(f'OK: {len(expected)} bytes coinciden exactamente.', flush=True)
    return actual


def cmd_info(flash: SpiFlash):
    jedec, name, capacity = flash.identify()
    uid = flash.read_unique_id()
    sr1 = flash.read_sr1()
    sr2 = flash.read_sr2()
    sr3 = flash.read_sr3()
    header = flash.read(0, 64)
    bp = (sr1 >> 2) & 0x07
    cmp_bit = (sr2 >> 6) & 0x01
    print(f'Chip:        {name}')
    print(f'JEDEC ID:    {jedec[0]:02X} {jedec[1]:02X} {jedec[2]:02X}')
    print(f'Capacidad:   {capacity} bytes ({capacity // 1024} KiB)')
    print(f'Unique ID:   {uid.hex(" ")}')
    print(f'Status Regs: SR1=0x{sr1:02X} (BUSY={sr1 & 1}, WEL={(sr1 >> 1) & 1}, BP={bp}), '
          f'SR2=0x{sr2:02X} (QE={(sr2 >> 1) & 1}, CMP={cmp_bit}), SR3=0x{sr3:02X}')
    print(f'Protección:  {"ACTIVA" if (bp or cmp_bit) else "desactivada (lista para escribir)"}')
    print(f'0x000000:    {header[:32].hex(" ")}')
    print(f'Análisis:    {detect_gowin_header(header)}')


def cmd_guardar(flash: SpiFlash, output: Path, length: int | None):
    jedec, name, capacity = flash.identify()
    print(f'Flash detectada: {name} ({jedec[0]:02X} {jedec[1]:02X} {jedec[2]:02X}), {capacity // 1024} KiB')
    n = capacity if length is None else length
    if n > capacity:
        raise ValueError(f'tamaño solicitado ({n}) supera la capacidad de la Flash ({capacity})')
    t0 = time.monotonic()
    data = flash.read(0, n, progress=True)
    output.write_bytes(data)
    elapsed = time.monotonic() - t0
    print(f'Guardado: {output} ({len(data)} bytes en {elapsed:.3f} s)')
    print(f'SHA256:   {hashlib.sha256(data).hexdigest()}')
    print(f'0x000000: {data[:32].hex(" ")}')
    print(f'Análisis: {detect_gowin_header(data[:64])}')


def cmd_comparar(flash: SpiFlash, image: bytes, path: Path):
    jedec, name, capacity = flash.identify()
    print(f'Flash detectada: {name} ({jedec[0]:02X} {jedec[1]:02X} {jedec[2]:02X}), {capacity // 1024} KiB')
    if len(image) > capacity:
        raise ValueError(f'imagen ({len(image)} B) supera capacidad de la Flash ({capacity} B)')
    print(f'Comparando {path.name} ({len(image)} bytes) contra Flash externa...', flush=True)
    actual = flash.read(0, len(image), progress=True)
    if actual == image:
        print(f'OK: coincidencia exacta MSB-first ({len(image)} bytes).')
        print(f'SHA256: {hashlib.sha256(actual).hexdigest()}')
        return 0
    if actual == reverse_bits(image):
        print('AVISO: la Flash coincide exactamente pero con bits invertidos por byte (--bitrev).')
        print(f'SHA256 Flash: {hashlib.sha256(actual).hexdigest()}')
        return 2
    diffs = 0
    for off, (got, want) in enumerate(zip(actual, image)):
        if got != want:
            if diffs < 16:
                print(f'  0x{off:06X}: Flash {got:02X}, archivo {want:02X}')
            diffs += 1
    print(f'Diferencias: {diffs} bytes distintos.')
    print(f'SHA256 Flash:   {hashlib.sha256(actual).hexdigest()}')
    print(f'SHA256 archivo: {hashlib.sha256(image).hexdigest()}')
    return 1


def cmd_grabar(flash: SpiFlash, ser, image: bytes, whole: bool, boot_after: bool):
    jedec, name, capacity = flash.identify()
    print(f'Flash detectada: {name} ({jedec[0]:02X} {jedec[1]:02X} {jedec[2]:02X}), {capacity // 1024} KiB')
    if len(image) > capacity:
        raise ValueError(f'imagen ({len(image)} B) supera capacidad de la Flash ({capacity} B)')
    flash.check_unprotected()
    erase_len = capacity if whole else len(image)
    t_total = time.monotonic()

    t0 = time.monotonic()
    limit = flash.erase_region(erase_len, progress=True)
    print(f'Borrado: {limit} bytes en {time.monotonic() - t0:.3f} s', flush=True)

    t0 = time.monotonic()
    written, skipped = flash.program(0, image, progress=True)
    elapsed = time.monotonic() - t0
    rate = written / 1024 / max(elapsed, 1e-9)
    print(
        f'Programación: {written} B escritos, {skipped} B omitidos (0xFF) en {elapsed:.3f} s ({rate:.1f} KiB/s útil)',
        flush=True,
    )

    expected = image.ljust(limit, b'\xff')
    verify_flash(flash, expected)
    print(f'Tiempo borrado/programación/verificación: {time.monotonic() - t_total:.3f} s', flush=True)

    if boot_after:
        print('Reiniciando FPGA desde la Flash externa (MSPI)...', flush=True)
        rc = execute(ser, 'boot')
        if rc != 0:
            raise ErrorProtocolo('MSPI no confirmó DONE=1 tras programar la Flash externa')


def cmd_borrar(flash: SpiFlash):
    jedec, name, capacity = flash.identify()
    print(f'Flash detectada: {name} ({jedec[0]:02X} {jedec[1]:02X} {jedec[2]:02X}), {capacity // 1024} KiB')
    flash.check_unprotected()
    t0 = time.monotonic()
    limit = flash.erase_region(capacity, progress=True)
    print(f'Borrado completo: {limit} bytes en {time.monotonic() - t0:.3f} s', flush=True)
    verify_flash(flash, b'\xff' * limit, label='Verificación de borrado')


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('-p', '--puerto', default='/dev/ttyACM0', help='puerto serie USB CDC (default: /dev/ttyACM0)')
    parser.add_argument('--sin-cargar-puente', action='store_true',
                        help='asumir que flash_bridge.fs ya está cargado en la SRAM de la FPGA')
    sub = parser.add_subparsers(dest='cmd', required=True)

    sub.add_parser('info', help='identificar la SPI Flash externa y mostrar su cabecera (solo lectura)')

    p_save = sub.add_parser('guardar', help='hacer copia de respaldo de la Flash externa a un .bin (solo lectura)')
    p_save.add_argument('archivo', nargs='?', default=None, help='archivo .bin de salida')
    p_save.add_argument('--tamano', type=size_arg, default=None, help='bytes a leer desde 0x000000 (default: toda la Flash)')
    p_save.add_argument('--sobrescribir', action='store_true', help='permitir sobrescribir el archivo de salida')

    p_cmp = sub.add_parser('comparar', help='comparar un archivo .fs/.bin contra la Flash externa (solo lectura)')
    p_cmp.add_argument('archivo', help='archivo .fs o .bin a comparar')
    p_cmp.add_argument('--bitrev', action='store_true', help='invertir bits por byte al cargar el archivo')

    p_write = sub.add_parser('grabar', help='borrar bloques necesarios, programar .fs/.bin, verificar y arrancar MSPI')
    p_write.add_argument('archivo', help='archivo .fs (Gowin) o .bin (respaldo crudo)')
    p_write.add_argument('--todo', action='store_true', help='borrar y verificar toda la capacidad de la Flash')
    p_write.add_argument('--bitrev', action='store_true', help='invertir bits por byte antes de escribir')
    p_write.add_argument('--sin-arranque', action='store_true', help='no ejecutar arranque MSPI automático al finalizar')

    p_erase = sub.add_parser('borrar', help='borrar toda la Flash externa y verificar que quede en 0xFF')
    p_erase.add_argument('--confirmar', action='store_true', required=True,
                         help='confirmación explícita para borrar toda la Flash externa')

    args = parser.parse_args(argv)
    start = time.monotonic()

    try:
        if PENDING_NOR.exists():
            raise ErrorProtocolo(
                'hay una operación NOR del cartucho pendiente (.operacion_nor_pendiente); '
                'no reconfigurar la FPGA antes de recuperarla'
            )

        image = None
        image_path = None
        output_path = None
        if args.cmd in ('grabar', 'comparar'):
            image_path = Path(args.archivo).expanduser()
            if not image_path.is_file():
                raise ValueError(f'archivo no encontrado: {image_path}')
            image = load_image(image_path, bitrev=args.bitrev)
        elif args.cmd == 'guardar':
            output_path = resolve_output_path(args.archivo, overwrite=args.sobrescribir)

        import serial
        bridge_fs = None if args.sin_cargar_puente else ensure_bridge_bitstream()

        with serial.Serial(args.puerto, 115200, timeout=1, write_timeout=3, exclusive=True) as ser:
            ser.reset_input_buffer()
            if bridge_fs is not None:
                upload(ser, bridge_fs)
            bridge = UsbSpiBridge(ser)
            flash = SpiFlash(bridge.xfer)

            rc = 0
            if args.cmd == 'info':
                cmd_info(flash)
            elif args.cmd == 'guardar':
                cmd_guardar(flash, output_path, args.tamano)
            elif args.cmd == 'comparar':
                rc = cmd_comparar(flash, image, image_path)
            elif args.cmd == 'grabar':
                cmd_grabar(flash, ser, image, whole=args.todo, boot_after=not args.sin_arranque)
            elif args.cmd == 'borrar':
                cmd_borrar(flash)

        print(f'Tiempo total: {time.monotonic() - start:.3f} s')
        return rc
    except VerificationError as exc:
        print(f'FALLO DE VERIFICACIÓN: {exc}\nPuedes repetir el comando; la FPGA siempre se recupera por USB SSPI.', file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print('\nOperación interrumpida.', file=sys.stderr)
        return 130
    except (ImportError, OSError, ValueError, ErrorProtocolo, subprocess.CalledProcessError) as exc:
        print(f'ERROR: {exc}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
