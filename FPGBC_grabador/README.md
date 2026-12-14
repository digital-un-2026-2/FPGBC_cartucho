# FPGBC | Grabador USB de cartuchos Game Boy

Sistema de lectura, borrado y programación de cartuchos desde un computador Linux, utilizando el microcontrolador CH32V203C8T6 y la FPGA Gowin de la consola FPGBC. El proyecto reúne el diseño digital en Verilog, el firmware USB en C y la aplicación de control en Python.

El grabador se carga temporalmente en la SRAM de la FPGA. Es posible regresar al diseño de juego mediante el arranque MSPI, sin sobrescribir la memoria externa de configuración de la consola.

## 1. Arquitectura del sistema

```mermaid
flowchart LR
    PC[PC - Python] <-->|USB CDC| MCU[CH32V203]
    MCU -->|SSPI: configuración| FPGA[FPGA Gowin]
    MCU <-->|SPI: comandos y datos| FPGA
    FPGA <-->|Bus de cartucho| CART[MBC5 y NOR ROM]
```

| Componente | Responsabilidad |
|---|---|
| Computador | Validar imágenes, identificar la NOR, organizar borrados y escrituras y verificar los datos. |
| Microcontrolador | Recibir tramas USB, configurar la FPGA mediante SSPI y comunicar los comandos SPI. Acelerar lectura y programación por bloques. |
| FPGA | Interpretar el protocolo SPI, ejecutar ciclos físicos del bus y almacenar temporalmente los datos de lectura. |
| Cartucho | Seleccionar bancos mediante el mapper MBC5 y conservar los datos en la memoria NOR. |

### Hardware de referencia

| Elemento | Especificación |
|---|---|
| Microcontrolador | CH32V203C8T6 |
| FPGA | GW2AR-LV18EQ144PC8/I7, reloj de 40 MHz |
| Cartucho | EverSave MBC5 |
| Memoria admitida para escritura | S29GL064N x8 normal, bottom boot |
| Capacidad | 8 MiB (8 388 608 bytes), 512 bancos de 16 KiB |
| Sectores | 8 de 8 KiB y 127 de 64 KiB |
| Búfer de programación NOR | 32 bytes |

El programa opera sobre la NOR ROM. No modifica la FRAM de partidas ni la Flash externa de configuración de la FPGA. No es un grabador universal: el software exige la identificación y geometría compatibles antes de escribir. Grabar una imagen no garantiza que el juego sea compatible con el mapper físico.

## 2. Instalación desde cero

Descarga o extrae el repositorio y abre una terminal en `FPGBC_grabador/`. Se requiere Linux, Bash, GNU Make, Python 3 con pip, OSS CAD Suite y, para instalar el firmware, TinyUSB, toolchain RISC-V y `chprog`.

### Dependencias Python

```bash
python3 -m venv .venv
source .venv/bin/activate
make dependencias
chmod +x cartucho micro/fpga micro/build.sh micro/cargar.sh
```

Si tu distribución no incluye `venv`, instala su paquete correspondiente. Mantén el entorno virtual activo en las terminales donde utilices el grabador.

### Herramientas de FPGA y microcontrolador

Instala OSS CAD Suite con `yosys`, `nextpnr-himbaechel` y `gowin_pack`. Activa su entorno o indica dónde está instalado:

```bash
export OSS_CAD_ENV=/ruta/oss-cad-suite/environment
source "$OSS_CAD_ENV"
```

La ruta predeterminada del proyecto es `$HOME/gitPackages/digital-logic-design-tools/oss-cad-suite-2026-07-24/environment`.

Para compilar el microcontrolador se necesita TinyUSB con soporte `ch32v203c_r0_1v0`, sus dependencias de placa y las herramientas `riscv32-unknown-elf-gcc` y `riscv32-unknown-elf-nm`. Las rutas predeterminadas son `$HOME/tinyusb` y `$HOME/Digital2/toolchain/bin`; si son diferentes, configura:

```bash
export TINYUSB=/ruta/tinyusb
export RISCV_BIN=/ruta/toolchain/bin
```

Consulta [firmware del microcontrolador](micro/README.md) para los requisitos y el procedimiento de instalación detallado. El ZIP no contiene las herramientas externas.

### Primera puesta en marcha

1. Con la NOR inactiva, activa BOOT0 y reinicia o reconecta el CH32V203 para entrar al bootloader USB. Comprueba su presencia con `lsusb` (ID `4348:55e0` o `1a86:55e0`).
2. Compila e instala el firmware de cartuchos con `make firmware micro`. Retira BOOT0 y reconecta el USB.
3. Consulta el puerto con `ls /dev/ttyACM*`. El predeterminado es `/dev/ttyACM0`; si hay otro, añade `PUERTO=/dev/ttyACM1` a los comandos Make.
4. Ejecuta `make estado` para comprobar la comunicación USB y `make fpga` para construir y cargar el diseño digital en SRAM.
5. Con el equipo apagado, inserta el cartucho si aún no lo has hecho. Vuelve a conectar y realiza un respaldo con `make guardar SALIDA=respaldo.bin` antes de modificarlo.

No hace falta reinstalar el firmware del MCU en cada uso. Tampoco es obligatorio cargar la FPGA manualmente antes de grabar, guardar o borrar: la aplicación lo hace automáticamente.

## 3. Comandos de uso

Todos los siguientes comandos se ejecutan desde la raíz del repositorio.

| Comando | Función |
|---|---|
| `make` | Mostrar ayuda. |
| `make firmware micro` | Compilar e instalar el firmware en el CH32V203 (BOOT0 activo). |
| `make compilar-micro` | Compilar sin instalar. |
| `make fpga` | Construir si hace falta y cargar el grabador en SRAM. |
| `make compilar-fpga` | Construir únicamente el bitstream del grabador de cartuchos. |
| `make compilar-puente-flash` | Construir únicamente el puente SPI hacia la Flash externa de la FPGA. |
| `make estado` | Consultar protocolo USB y estado de configuración. |
| `make guardar SALIDA=copia.bin` | Leer los 8 MiB del cartucho. |
| `make guardar SALIDA=copia.hex TAMANO=0x10000` | Leer 64 KiB y exportar Intel HEX. |
| `make cartucho ROM=ejemplo.bin` | Borrar los sectores necesarios, grabar y verificar el ejemplo. |
| `make cartucho ROM=juego.gbc TODO=1` | Borrar toda la NOR, programar la imagen y verificar los 8 MiB. |
| `make borrar` | Borrar y verificar toda la NOR. |
| `make flash-info` | Identificar la Flash externa FPGA (`W25Q16JV`) y ver su cabecera (solo lectura). |
| `make flash-guardar SALIDA=respaldo_flash.bin` | Respaldar la Flash externa de configuración de la FPGA (solo lectura). |
| `make flash-comparar BITSTREAM=diseno.fs` | Comparar un `.fs`/`.bin` contra la Flash externa sin escribir (solo lectura). |
| `make flash-fpga BITSTREAM=diseno.fs` | Grabar un `.fs`/`.bin` en la Flash externa FPGA, verificar y arrancar MSPI. |
| `make restaurar` | Solicitar arranque MSPI desde la Flash externa de la FPGA. |
| `make clean` | Eliminar resultados de compilación de FPGA y MCU, no las ROM. |

`make firmware`, `make micro` y `make firmware micro` comparten una sola instalación. `make grabar` equivale a `make cartucho`; `make limpiar` equivale a `make borrar`, **no** a `make clean`.

### Lectura y programación

> **Advertencia:** grabar o borrar elimina los datos de los sectores afectados. El programa no crea un respaldo automáticamente. No retires el cartucho ni interrumpas la alimentación durante una operación NOR.

```bash
make guardar SALIDA=mi_respaldo.bin
make cartucho ROM=ejemplo.bin
make guardar SALIDA=mi_verificacion.bin TAMANO=65536
cmp roms/ejemplo.bin roms/mi_verificacion.bin
make restaurar
```

Los archivos de entrada pueden ser `.gb`, `.gbc`, `.bin` o `.hex`. Se buscan en la ruta indicada y luego en `roms/`. El nombre de la ROM es obligatorio. Las salidas con nombre simple se guardan en `roms/` sin sobrescribir archivos existentes. Ver [formatos e imágenes](roms/README.md).

También está disponible la interfaz directa:

```bash
./cartucho --help
./cartucho grabar ejemplo.bin
./cartucho --puerto /dev/ttyACM1 guardar copia.bin
./micro/fpga estado
```

### Secuencia de trabajo

```mermaid
flowchart TD
    A[Validar argumentos y archivos] --> B[Preparar bitstream]
    B --> C[Cargar FPGA en SRAM]
    C --> D[Identificar NOR]
    D --> E{Operación}
    E -->|Guardar| F[Leer y guardar archivo]
    E -->|Grabar| G[Borrar sectores de destino]
    E -->|Borrar| H[Borrar 135 sectores]
    G --> I[Programar lotes y páginas útiles]
    I --> J[Leer región completa y comparar]
    H --> J
    J --> K{Coincidencia exacta}
    K -->|Sí| L[Éxito y SHA256]
    K -->|No| M[Informar diferencias]
```

La grabación normal conserva los sectores posteriores al último sector afectado; el espacio sobrante dentro de ese último sector queda en `FF`. Con `TODO=1` se comprueba toda la NOR. El diseño permanece cargado hasta que se restaure MSPI, se reconfigure o se produzca un nuevo arranque apropiado; la desconexión USB por sí sola no implica que el firmware ejecute automáticamente `restaurar`.

### Programación de la Flash externa de la FPGA (`W25Q16JV`) por USB-C

Además de cargar bitstreams temporales en la **SRAM** (`make fpga` o `./micro/fpga cargar`), es posible grabar un bitstream de forma **permanente** en la SPI Flash externa de configuración (`W25Q16JV`, 2 MiB) sin necesidad de adaptador JTAG ni cambios en el firmware del CH32V203.

El mecanismo carga temporalmente un puente Verilog mínimo (`fpga/rtl/flash_bridge.v`, empaquetado con `--sspi_as_gpio --mspi_as_gpio`) en la SRAM de la FPGA y reenvía el comando USB SPI transparente (`CMD 0x05`) desde los pines SSPI (`15, 90, 88, 87`) hacia los pines MSPI (`93, 94, 95, 96`) conectados a la `W25Q16JV`:

```mermaid
flowchart LR
    PC[PC - pc/flash_ext.py] <-->|USB CDC CMD 0x05| MCU[CH32V203]
    MCU <-->|SSPI pines 15,87,88,90| FPGA[FPGA - flash_bridge en SRAM]
    FPGA <-->|MSPI pines 93,94,95,96| FLASH[W25Q16JV 2 MiB]
```

Flujo recomendado (comienza siempre por lectura y respaldo antes de escribir):

```bash
# 1. Verificar comunicación, JEDEC ID (EF 40 15) y cabecera actual (solo lectura)
make flash-info

# 2. Guardar copia de respaldo de la Flash externa (solo lectura)
make flash-guardar SALIDA=respaldo_flash.bin

# 3. (Opcional) Comparar un .fs local contra lo ya grabado en la Flash (solo lectura)
make flash-comparar BITSTREAM=/ruta/al/fpgbc_unal.fs

# 4. Grabar .fs (o restaurar un .bin de respaldo), verificar byte a byte y arrancar MSPI
make flash-fpga BITSTREAM=/ruta/al/fpgbc_unal.fs
```

También puedes usar el lanzador directo `./flash_fpga --help` (`info`, `guardar`, `comparar`, `grabar`, `borrar`). Si una escritura a la Flash externa se interrumpe, **la FPGA no queda bloqueada**: el CH32V203 entra a modo SSPI (`MODE0=1`) ignorando la Flash externa, por lo que basta con repetir `make flash-fpga` o restaurar tu `respaldo_flash.bin`.

## 4. Organización del repositorio

```text
FPGBC_grabador/
├── Makefile                 # Interfaz principal de construcción y uso
├── cartucho                 # Lanzador de la aplicación Python
├── README.md
├── fpga/
│   ├── Makefile             # Síntesis, P&R y empaquetado
│   ├── README.md
│   ├── constraints/        # Pines y restricciones de tiempo
│   └── rtl/
│       ├── cart_top.v
│       ├── SPI/             # Transporte de bytes
│       ├── PROTOCOL/        # Decodificación y control de comandos
│       └── CARTRIDGE/       # Control de operaciones y bus físico
├── micro/
│   ├── Makefile
│   ├── README.md
│   ├── main.c
│   ├── build.sh / cargar.sh
│   ├── fpga                 # Lanzador del cargador
│   ├── src/                 # Firmware USB, SPI y SSPI
│   ├── usb/                 # Configuración y descriptores TinyUSB
│   └── pc/                  # Cliente USB y cargador de FPGA
├── pc/                      # Aplicación de cartuchos
└── roms/                    # Imágenes y respaldos
```

El RTL final contiene 29 archivos Verilog, con un TOP estructural y separación de control y camino de datos. Consulta el [README de FPGA](fpga/README.md) para la jerarquía, las FSM, el mapa de pines y el protocolo SPI. El [README del MCU](micro/README.md) explica los perfiles, el protocolo USB y la configuración SSPI.

### Aplicación del computador

| Archivo | Responsabilidad |
|---|---|
| `pc/cartucho.py` | CLI, resolución de rutas, carga automática de FPGA, coordinación y comparación final. |
| `pc/cart_bus.py` | Transporte de comandos, selección de banco y lectura por bloques. |
| `pc/flash_id.py` | Identificación CFI/Autoselect y regreso a modo lectura. |
| `pc/flash_write.py` | Geometría, borrado, polling y programación por lotes. |
| `pc/flash_ext.py` | Programación y respaldo por USB de la SPI Flash externa de la FPGA (`W25Q16JV`). |
| `pc/imagen.py` | Interpretación y exportación de imágenes binarias e Intel HEX. |
| `micro/pc/protocolo.py` | Tramas USB y CRC16, compartidos con el cargador. |
| `micro/pc/fpga_config.py` | Conversión de `.fs` y carga de SRAM. |

## 5. Integridad y recuperación

La comunicación USB protege las tramas con CRC16; la carga FPGA confirma longitud, CRC32 y DONE. Las páginas SPI de 32 bytes tienen su propio CRC16. El polling NOR determina la finalización de la operación física, mientras que la lectura final compara todos los bytes de la región borrada o programada e informa SHA256. No se usa doble búfer alternado ni reintentos automáticos.

Ante una interrupción durante una modificación, `.operacion_nor_pendiente` indica que el estado del dispositivo puede ser incierto. No elimines manualmente la marca ni fuerces la reconfiguración. Espera a que termine la NOR (el timeout de borrado es de 120 s por sector; si persiste, inspecciona el hardware). Solo tras recuperar el dispositivo y cuando sea seguro apagar y volver a encender, puedes indicar explícitamente:

```bash
make cartucho ROM=ejemplo.bin RECUPERADO=1
```

`RECUPERADO=1` confirma una acción del usuario; no verifica automáticamente la seguridad eléctrica. Si falla únicamente la comparación final, el programa permite repetir la operación desde cero. No ejecutes varios clientes concurrentemente. La ausencia de la marca local tampoco garantiza que una operación iniciada desde otro equipo haya terminado.

## 6. Resultados incluidos

El registro `fpga/build/cart_top_pnr.log` del ZIP contiene los resultados del diseño modular: 1434 LUT4, 926 DFF, 218 ALU, 2 BSRAM y frecuencia máxima reportada tras enrutado de 138,39 MHz (PASS a 40 MHz). No implica que el bus de cartucho deba funcionar por encima de sus 40 MHz de diseño.

La comparación de los archivos incluidos en `roms/` confirma igualdad exacta entre `ejemplo.bin` y `verificacion_64k.bin`, entre `prueba_final.bin` y `verificacion_modular.bin`, y entre `respaldo_original.bin`, `segunda_lectura.bin` y `restaurado.bin`. Consulta los tamaños y el alcance de estas comprobaciones en [roms/README.md](roms/README.md). Estas coincidencias corresponden a los archivos suministrados, no a una nueva prueba física.

Los directorios `build/`, volcados y cachés se conservan en el ZIP de trabajo, pero están excluidos por `.gitignore` (excepto `roms/ejemplo.bin`). Puedes reconstruir los binarios desde las fuentes con las dependencias instaladas.

## 7. Referencias técnicas

- Gowin TN652: configuración mediante SSPI.
- S29GL-N, tabla 10.3: comandos de memoria NOR.
- TinyUSB: pila USB y soporte del CH32V203; avisos MIT conservados en las fuentes correspondientes.
- `HDR/Burnmaster-Firmware/CartReaderApp/GB.c`: referencia para el comportamiento del mapper y la identificación NOR.

El proyecto no requiere un firmware comercial para configurar la FPGA. Antes de distribuirlo públicamente, revisa las licencias de dependencias y fuentes de referencia y excluye los volcados de juegos que no tengas autorización para distribuir.
