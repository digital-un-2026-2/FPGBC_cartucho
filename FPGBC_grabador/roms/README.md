# ROMs | Imágenes, respaldos y verificaciones

Este directorio contiene los archivos utilizados como entrada y salida del grabador. Las imágenes representan bytes de la NOR del cartucho desde la dirección física cero. El tamaño admitido es de 1 byte a 8 MiB (8 388 608 bytes). No se exige una cabecera de Game Boy válida: también se pueden programar patrones de prueba.

## 1. Formatos de archivo

| Extensión | Entrada para grabar | Salida al guardar |
|---|---|---|
| `.gb`, `.gbc`, `.bin` | Bytes crudos | Bytes crudos |
| `.hex` | Intel HEX o texto hexadecimal simple | Intel HEX |

El texto hexadecimal simple admite pares de dígitos, juntos o separados por espacios y saltos de línea, sin prefijos `0x` ni comentarios. Ejemplo: `AA BB CC DD EE`.

Intel HEX utiliza registros `:LLAAAATT[DATOS]CC`, con longitud, dirección, tipo y checksum. Se admiten datos (00), EOF (01), base de segmento (02), base lineal (04) y metadatos de inicio (03/05, ignorados al grabar). Los huecos se rellenan con FF; se rechazan direcciones fuera de 000000–7FFFFF, checksums incorrectos y solapamientos contradictorios. EOF es obligatorio. Al exportar se generan registros de hasta 32 bytes, base lineal cada 64 KiB y EOF. El texto puede ocupar más espacio en disco que la imagen binaria que representa.

Ejemplo Intel HEX de cinco bytes a partir de cero:

```text
:05000000AABBCCDDEEFF
:00000001FF
```

## 2. Imagen sintética de ejemplo

`ejemplo.bin` contiene 65 536 bytes (64 KiB) del patrón continuo `AA BB CC DD EE`, sin reiniciar el patrón entre bancos ni páginas. No contiene un juego ni firmware comercial.

```text
000000: AA BB CC DD EE AA BB CC DD EE AA BB CC DD EE AA
000010: BB CC DD EE AA BB CC DD EE AA BB CC DD EE AA BB
000020: CC DD EE AA BB CC DD EE AA BB CC DD EE AA BB CC
```

SHA256: `dba0e0fe04339c4f2ce8d63545daa93076d51f665d043881b3487ae7561338e4`.

## 3. Uso de imágenes

Ejecuta los comandos desde la raíz del repositorio. Antes de modificar un cartucho, guarda una copia y comprueba que se haya creado correctamente.

```bash
make guardar SALIDA=mi_respaldo.bin
make cartucho ROM=ejemplo.bin
make guardar SALIDA=mi_verificacion.bin TAMANO=0x10000
cmp roms/ejemplo.bin roms/mi_verificacion.bin
```

Otros ejemplos:

```bash
make cartucho ROM="mi juego.gbc"
make cartucho ROM=/ruta/imagen.hex TODO=1
make guardar SALIDA=mi_copia.hex TAMANO=65536
make guardar
```

La imagen de entrada se busca en la ruta indicada y después en `roms/`. Se puede omitir la extensión si hay una única coincidencia admitida. Las salidas con nombre simple se guardan en este directorio; sin nombre se genera `cartucho_YYYYMMDD_HHMMSS.bin`. Si se omite la extensión de salida se agrega `.bin`. No se sobrescriben archivos existentes.

La escritura borra sectores completos: los bytes restantes del último sector afectado quedan en FF. Con `TODO=1` se borra y verifica toda la NOR, aunque la imagen sea pequeña. Para borrar todo sin programar datos, utiliza `make borrar` únicamente si no necesitas conservar su contenido. Ninguna de estas operaciones modifica la FRAM de partidas.

## 4. Archivos de trabajo incluidos en el ZIP

| Archivo | Tamaño físico o contenido decodificado |
|---|---:|
| `ejemplo.bin` | 64 KiB |
| `prueba_lectura_64k.bin` | 64 KiB |
| `verificacion_64k.bin` | 64 KiB |
| `lectura_final.hex` | 64 KiB (Intel HEX decodificado) |
| `lectura_final.bin` | 8 MiB |
| `prueba_final.bin` | 8 MiB |
| `verificacion_modular.bin` | 8 MiB |
| `respaldo_original.bin` | 8 MiB |
| `segunda_lectura.bin` | 8 MiB |
| `restaurado.bin` | 8 MiB |

Las comparaciones directas de los archivos suministrados arrojan:

| Comparación | Resultado |
|---|---|
| `ejemplo.bin` y `verificacion_64k.bin` | 65 536 bytes iguales |
| `prueba_final.bin` y `verificacion_modular.bin` | 8 388 608 bytes iguales |
| `respaldo_original.bin`, `segunda_lectura.bin` y `restaurado.bin` | 8 388 608 bytes iguales entre los tres |
| `prueba_lectura_64k.bin` y primeros 64 KiB de `respaldo_original.bin` | 65 536 bytes iguales |
| `lectura_final.hex` decodificado y primeros 64 KiB de `lectura_final.bin` | 65 536 bytes iguales |

Para reproducir las comparaciones binarias desde la raíz, sin conectar hardware:

```bash
cmp roms/ejemplo.bin roms/verificacion_64k.bin
cmp roms/prueba_final.bin roms/verificacion_modular.bin
cmp roms/respaldo_original.bin roms/segunda_lectura.bin
cmp roms/respaldo_original.bin roms/restaurado.bin
cmp -n 65536 roms/prueba_lectura_64k.bin roms/respaldo_original.bin
sha256sum roms/*.bin
```

`cmp` no muestra salida cuando los archivos coinciden y devuelve código 0. Para verificar Intel HEX usando el lector del proyecto:

```bash
python3 - <<'PY'
import sys
from pathlib import Path
sys.path.insert(0, 'pc')
from imagen import load
hex_data = load(Path('roms/lectura_final.hex'))
bin_data = Path('roms/lectura_final.bin').read_bytes()
assert hex_data == bin_data[:len(hex_data)]
print(f'OK: {len(hex_data)} bytes iguales')
PY
```

Estas comparaciones confirman el contenido de los archivos existentes, no una nueva prueba en hardware ni su historial de adquisición. Los nombres de archivo permiten identificarlos, pero no certifican por sí solos su procedencia.

## 5. Conservación y distribución

Los volcados, ROM de usuario y partidas están excluidos por `.gitignore`. La excepción es `ejemplo.bin`, destinado a distribuirse con las fuentes. El ZIP de trabajo conserva todos los archivos que contenía originalmente. No publiques volcados de juegos sin autorización para distribuirlos; guarda los respaldos importantes también fuera del repositorio.

Volver al [README principal](../README.md) para instalación, comandos y recuperación de errores.
