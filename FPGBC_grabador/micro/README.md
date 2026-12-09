# CH32V203 | Firmware USB y cargador SSPI

El microcontrolador es el enlace entre el computador y la FPGA. Recibe peticiones USB CDC, carga bitstreams Gowin en SRAM mediante SSPI y actúa como maestro SPI para el diseño configurado. El perfil de cartucho añade comandos acelerados para reducir el número de transacciones USB durante lectura y programación.

La Flash interna del CH32V203 almacena el firmware C; la SRAM de la FPGA almacena temporalmente el diseño Verilog. Son memorias diferentes: instalar el firmware del MCU no programa la Flash externa de configuración de la FPGA.

## 1. Compilación e instalación

### Perfiles

| Perfil | Funciones | Binario |
|---|---|---|
| `cartucho` (predeterminado) | USB CDC, configuración SSPI, SPI transparente y aceleración de cartuchos | `build/firmware.bin` |
| `generico` | USB CDC, SSPI y SPI transparente, sin acelerador | `build/firmware-generico.bin` |

El perfil se elige al compilar (`FPGBC_CART_ACCEL`); ambos permiten cargar diseños compatibles. Para usar la aplicación de cartuchos de este repositorio, instala el perfil `cartucho`.

### Requisitos

- Linux, Bash, GNU Make, Python 3 y pip.
- TinyUSB con soporte para `ch32v203c_r0_1v0` y las dependencias de esa placa.
- Toolchain RISC-V con `riscv32-unknown-elf-gcc` y `riscv32-unknown-elf-nm`.
- `chprog` y `lsusb` para instalar el firmware mediante el bootloader USB.
- pyserial para la comunicación desde el computador.

Desde la raíz del repositorio:

```bash
make dependencias
chmod +x micro/build.sh micro/cargar.sh micro/fpga
```

El script busca TinyUSB en `$HOME/tinyusb` y el toolchain en `$HOME/Digital2/toolchain/bin`. Si están en otro lugar:

```bash
export TINYUSB=/ruta/tinyusb
export RISCV_BIN=/ruta/toolchain/bin
make compilar-micro
```

Para instalar, con el cartucho inactivo, sigue este orden:

1. Activa BOOT0 en la placa y reinicia o reconecta el USB para entrar al bootloader.
2. Ejecuta `lsusb` y comprueba que aparezca `4348:55e0` o `1a86:55e0`.
3. Desde la raíz ejecuta `make firmware micro`. El objetivo compila e instala el perfil `cartucho`.
4. Retira BOOT0 y desconecta y vuelve a conectar USB. Comprueba el puerto con `ls /dev/ttyACM*` y consulta `make estado`.

El firmware permanece en la Flash interna del MCU. BOOT0 no se utiliza para cargar la FPGA ni para grabar cada cartucho. No se implementa entrada automática al bootloader.

### Comandos desde `micro/`

| Comando | Acción |
|---|---|
| `make` o `make compilar` | Compilar perfil cartucho. |
| `make compilar PERFIL=generico` | Compilar sin acelerador. |
| `make instalar` | Compilar e instalar (BOOT0 activo). |
| `make instalar PERFIL=generico` | Instalar perfil genérico. |
| `make clean` | Eliminar resultados de compilación locales. |

Los scripts también se pueden ejecutar por separado:

```bash
./build.sh cartucho
# Activar BOOT0 antes de ejecutar cargar.sh
./cargar.sh cartucho
```

`cargar.sh` no compila; utiliza el binario existente del perfil elegido. No uses instalación o reconfiguración si hay una operación NOR pendiente.

### Flujo de construcción

`build.sh` crea una copia temporal de `examples/device/cdc_msc` dentro de TinyUSB, al mismo nivel del ejemplo original, y reemplaza allí las fuentes de aplicación y los descriptores. Genera `profile.h`, ejecuta Make con `BOARD=ch32v203c_r0_1v0 PORT=1 CROSS_COMPILE=riscv32-unknown-elf- PROJECT=cdc_msc` y elimina la copia al finalizar. El ejemplo original no se modifica. Aunque se utiliza su estructura de construcción, solo se habilita CDC, no MSC.

El script exige un binario no vacío de hasta 64 KiB y revisa los símbolos del ELF para detectar componentes MSC. Conserva BIN, ELF, log de compilación y lista de símbolos en `build/`.

## 2. Uso como cargador de FPGA independiente

El cargador no depende de los módulos Verilog de cartuchos. Genera un archivo `.fs` para la FPGA `GW2AR-LV18EQ144PC8/I7` y ejecuta desde `micro/`:

```bash
./fpga cargar /ruta/mi_diseno.fs
./fpga estado
./fpga --puerto /dev/ttyACM1 cargar /ruta/mi_diseno.fs
```

Desde la raíz, el lanzador se encuentra en `./micro/fpga`. El comando `estado` reporta versión y estado de la sesión: 0 (reposo), 1 (carga) o 2 (diseño listo).

Para usar SPI transparente después de DONE, el diseño debe utilizar los pines SPI correspondientes y empaquetarse con `gowin_pack --sspi_as_gpio`. El maestro utiliza modo 0, MSB primero. Cuando sea seguro reconfigurar, `./fpga restaurar` solicita un arranque MSPI desde la Flash externa existente, sin escribirla. No garantiza que esta contenga un diseño válido.

Si una carga SRAM se interrumpe, recupera primero una condición segura y comienza una nueva sesión completa; no intentes continuar desde un offset incierto.

## 3. Conexiones físicas

| Señal | GPIO MCU | Pin MCU | Pin FPGA | Dirección |
|---|---|---:|---:|---|
| MODE0 | PA7 | 17 | 144 | MCU → FPGA |
| READY | PA3 | 13 | 22 | FPGA → MCU |
| DONE | PA4 | 14 | 21 | FPGA → MCU |
| RECONFIG_N | PA5 | 15 | 20 | MCU → FPGA, drenador abierto |
| SCLK | PA6 | 16 | 15 | MCU → FPGA |
| SI / MOSI | PB3 | 39 | 90 | MCU → FPGA |
| SO / MISO | PB4 | 40 | 88 | FPGA → MCU |
| CS_N | PB5 | 41 | 87 | MCU → FPGA |
| Reservado | PB15 | 28 | 92* | Entrada, no utilizado |

* PB15 se mantiene como entrada; la continuidad con el pin FPGA 92 no está confirmada. No se necesita para el cargador. MODE1/MODE2 y CLKHOLD_N no se controlan desde este firmware. Mantener niveles eléctricos y alimentación compatibles con el hardware de referencia; RECONFIG_N no se fuerza activamente a nivel alto.

```mermaid
flowchart LR
    H[PC: cliente Python] <-->|USB CDC| U[CH32V203]
    U -->|MODE0 y RECONFIG_N| G[FPGA]
    G -->|READY y DONE| U
    U -->|SCLK, CS_N, SI| G
    G -->|SO| U
```

Los pines SSPI son de configuración durante la carga y, si el bitstream lo habilita, GPIO de usuario después de DONE. El maestro SPI utiliza `cfg_byte` y `cfg_write` de `src/spi.inc`. El código genera los flancos mediante GPIO (bit banging), no DMA ni un periférico SPI dedicado. Las esperas y estados de salida protegen la transición entre configuración y diseño de usuario.

## 4. Organización del firmware

```text
micro/
├── README.md
├── Makefile
├── build.sh                 # Construcción del perfil seleccionado
├── cargar.sh                # Programación MCU vía bootloader
├── fpga                     # Entrada CLI al cargador
├── main.c                   # Inicialización y bucle principal
├── pc/
│   ├── fpga_config.py       # Lectura .fs, carga y control
│   ├── protocolo.py        # Tramas, CRC y transacciones USB
│   └── requirements.txt    # pyserial
├── usb/
│   ├── tusb_config.h        # Clases y FIFO USB
│   └── usb_descriptors.c    # Identidad e interfaces CDC
└── src/
    ├── profile.h            # Selección de perfil
    ├── firmware.h          # Constantes y declaraciones
    ├── usb_frames.inc       # CRC16 y respuestas CDC
    ├── spi.inc              # GPIO, sesión y transporte SPI
    ├── fpga_config.inc      # Operaciones de configuración SSPI
    ├── protocol.inc         # Parser y despacho de comandos
    └── cartucho/
        ├── cart_accel.h     # Constantes de la extensión
        ├── cart_accel.inc   # Lectura y programación aceleradas
        └── cart_commands.inc # Validación y respuestas de comandos 18/19
```

Los `.inc` son fuentes incluidas textualmente en `main.c`, en un orden que respeta sus dependencias. Constituyen una unidad de traducción de la aplicación; las fuentes de TinyUSB y soporte de placa se compilan según su propio sistema. No es necesario convertir los `.inc` en módulos `.c` separados.


## 5. Protocolo USB v7

La comunicación es petición/respuesta, una operación a la vez, con secuencia de ocho bits. El host utiliza pyserial y abre el puerto de forma exclusiva.

```text
 A5 | CMD | SEQ | LEN_L LEN_H | PAYLOAD (0–4100 B) | CRC_L CRC_H
 SOF   1B    1B       2B               N B                2B
```

CRC16-CCITT-FALSE, polinomio `0x1021`, inicial `0xFFFF`, sin incluir SOF; el CRC se transmite en little-endian. Vector de referencia ASCII `123456789`: `29B1`. Los tamaños y offsets de configuración FPGA de 32 bits son little-endian. Las cabeceras de cartucho usan big-endian.


| CMD | Respuesta | Payload de petición | Payload de respuesta |
|---|---|---|---|
| 05 | 85 | 1–4096 bytes SPI | N bytes SPI recibidos |
| 10 | 90 | Vacío | versión 7, estado (0 reposo, 1 carga, 2 listo) |
| 12 | 92 | Vacío | 0 DONE, 1 timeout |
| 14 | 94 | tamaño u32 + CRC32 u32 | offset u32 = 0 |
| 15 | 95 | offset u32 + 1–4096 bytes | offset siguiente u32 |
| 16 | 96 | Vacío | resultado u8 (0 correcto) + cantidad u32 |

NACK `15` como respuesta de error (distinto del comando DATA `15`): 1 CRC, 2 longitud/rango, 3 comando desconocido, 4 estado, 5 offset, 6 verificación, 7 timeout (extensión cartucho). En streaming solo se admiten DATA, END, BOOT y STATUS. El comando SPI genérico requiere `design_ready`, DONE alto y ausencia de streaming. No verifica firmas de aplicación ni interpreta los bytes SPI.

Ejemplo de cliente genérico una vez cargado un diseño que implemente su propio protocolo (desde la raíz del proyecto):

```python
import sys
import serial
sys.path.insert(0, 'micro/pc')
from protocolo import transaccion

with serial.Serial('/dev/ttyACM0', 115200, timeout=1,
                   write_timeout=3, exclusive=True) as ser:
    # Sustituir los bytes según el diseño de usuario.
    _, respuesta = transaccion(ser, 0x05, 0, b'\x01\x00', esperado=(0x85,))
    print(respuesta.hex(' '))
```

El ejemplo no es un comando de prueba de cartucho: muestra la interfaz de transporte reutilizable. Solo se debe enviar al diseño que conozca esos bytes.

## 6. Configuración SSPI

`fpga_config.py` convierte el texto binario de un `.fs` a bytes MSB primero, ignora comentarios `//` y líneas vacías, exige grupos completos de ocho bits y una longitud entre 1 byte y 2 MiB. Calcula el CRC32 con `zlib.crc32` y envía fragmentos confirmando el offset absoluto después de cada uno.

```mermaid
sequenceDiagram
    participant PC
    participant MCU
    participant FPGA
    PC->>MCU: STATUS 10
    MCU-->>PC: versión 7 y estado
    PC->>MCU: BEGIN 14, tamaño y CRC32
    MCU->>FPGA: MODE0 alto, RECONFIG_N, esperar READY
    MCU->>FPGA: IDCODE 11, preparación 15, abrir 3B
    MCU-->>PC: offset 0
    loop Cada fragmento de hasta 4096 bytes
        PC->>MCU: DATA 15, offset y bytes
        MCU->>FPGA: bytes SSPI, CS activo
        MCU-->>PC: siguiente offset
    end
    PC->>MCU: END 16
    MCU->>MCU: validar longitud y CRC32
    MCU->>FPGA: cerrar sesión, instrucción 3A
    FPGA-->>MCU: DONE
    MCU-->>PC: resultado y longitud
```

El IDCODE exigido es `0x0000081B`, correspondiente al dispositivo de referencia. No se garantiza compatibilidad con otros dispositivos solo porque utilicen una interfaz SSPI parecida. Se calcula CRC32 progresivamente (polinomio reflejado `0xEDB88320`); el MCU no almacena el bitstream completo. `DONE` y el CRC no sustituyen una validación del diseño de usuario. La secuencia eléctrica sigue Gowin TN652.

## 7. Extensión de cartuchos (opcional)

Con `FPGBC_CART_ACCEL=1` se añaden dos comandos. El núcleo sigue funcionando igual sin esta carpeta cuando se compila el perfil genérico.

| CMD | Respuesta | Petición | Respuesta útil |
|---|---|---|---|
| 18 | 98 | AH AL NH NL | misma cabecera + N bytes (hasta 4096) |
| 19 | 99 | vacío | `93` + estado de programación |
| 19 | 99 | BH BL AH AL + 32–4096 bytes, múltiplo de 32 | cabecera de 4 bytes + páginas completadas + resultado (0 correcto) |

`spi_cart_read` ejecuta la sesión SPI 54 completa, comprueba la firma C9, espera localmente el estado listo, confirma dirección y longitud y devuelve los datos. Reutiliza el búfer recibido de 4100 bytes. `spi_program_batch` consulta 5A, divide los lotes en páginas, omite las páginas FF y transmite cada página con CRC16 big-endian sobre banco, dirección y datos. Conserva CS bajo durante el polling de cada página y atiende los eventos USB entre páginas. El contador de páginas completadas incluye las omitidas. Timeout local: 100 ms de espera de lectura y 750 ms por lote de programación.

No hay doble búfer ni relectura de contenido por página. La comprobación final de la NOR corresponde al programa del computador, una vez terminados todos los comandos de modificación. El perfil genérico rechaza 18/19 con NACK de comando desconocido. La extensión no es necesaria para configurar FPGA ni para SPI transparente.

## 8. Resultados de construcción y referencias

Los binarios incluidos en `build/` tienen estos tamaños:

| Perfil | Binario | Tamaño |
|---|---|---:|
| cartucho | `firmware.bin` | 15 656 bytes |
| generico | `firmware-generico.bin` | 14 564 bytes |

Estos tamaños se obtienen de los archivos suministrados; no constituyen una nueva compilación ni una medida de RAM. El script conserva los registros y las listas de símbolos de cada perfil.

La implementación sigue la secuencia de configuración Gowin TN652 y utiliza TinyUSB (avisos MIT conservados en las fuentes). Los pines y la identificación de dispositivo corresponden al hardware de referencia; no se garantiza compatibilidad con cualquier FPGA. El firmware no instala imágenes comerciales ni modifica la Flash externa de arranque.

Volver al [README principal](../README.md) o consultar el [diseño digital](../fpga/README.md).
