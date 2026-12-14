# FPGA | Diseño digital del grabador

Implementación Verilog del controlador de cartuchos para la FPGA Gowin `GW2AR-LV18EQ144PC8/I7`. El diseño utiliza un reloj de 40 MHz y se carga temporalmente en SRAM a través del CH32V203. Controla el mapper MBC5 físico y la NOR del cartucho; no implementa el núcleo de Game Boy ni modifica la FRAM.

## 1. Construcción y carga

Desde la raíz del repositorio:

```bash
make compilar-fpga             # Construir sin hardware
make fpga                      # Construir y cargar en SRAM
make fpga PUERTO=/dev/ttyACM1   # Puerto USB alternativo
make estado
make restaurar                 # Arrancar desde Flash externa, con NOR inactiva
```

Se requiere GNU Make y OSS CAD Suite (`yosys`, `nextpnr-himbaechel`, `gowin_pack`); para cargar, Python 3, pyserial y el firmware USB v7 del [microcontrolador](../micro/README.md). El Makefile raíz puede activar OSS CAD Suite mediante `OSS_CAD_ENV`. Dentro de `fpga/`, con las herramientas activas, `make` solo construye el diseño y `make clean` elimina `build/`.

| Etapa | Herramienta | Resultado |
|---|---|---|
| Síntesis | Yosys, `synth_gowin -family gw2a` | `build/cart_top_synth.json` |
| Ubicación y enrutado | nextpnr-himbaechel, familia `GW2A-18C` | `build/cart_top_pnr.json` |
| Empaquetado | gowin_pack, `--sspi_as_gpio` | `build/cart_top.fs` |

La opción de empaquetado permite reutilizar los pines SSPI como GPIO después de configurar la FPGA. Los archivos `.log` contienen los resultados de síntesis y temporización. La aplicación de cartuchos prepara y carga el diseño automáticamente; no es obligatorio ejecutar `make fpga` antes de cada operación.

## 2. Arquitectura RTL

El TOP es estructural: conecta transporte, protocolo, controlador de cartucho y memoria de lectura. Los 29 archivos Verilog se organizan por responsabilidad. Los bloques de control generan señales de habilitación y carga para los registros del camino de datos.

```mermaid
flowchart LR
    PC[PC / scripts Python]
    MCU[Microcontrolador CH32V203]
    FPGA[FPGA - cart_top]
    CART[Cartucho GB/GBC]

    PC -->|USB CDC| MCU
    MCU -->|SPI de control| FPGA
    FPGA -->|Bus del cartucho| CART
```

```mermaid
flowchart TD
    TOP[cart_top]

    TOP --> SPI[SPI_TOP]
    TOP --> PROTO[PROTOCOL_TOP]
    TOP --> CARTBUS[CART_BUS_TOP]

    SPI --> SPI_SYNC[SPI_SYNC]
    SPI --> SPI_COUNTER[SPI_COUNTER]
    SPI --> SPI_SHIFT[SPI_SHIFT_REG]
    SPI --> SPI_CTRL[SPI_CONTROL]

    PROTO --> PROTO_SHORT[PROTOCOL_SHORT_*]
    PROTO --> PROTO_READ[PROTOCOL_READ_*]
    PROTO --> PROTO_PAGE[PROTOCOL_PAGE_*]
    PROTO --> CRC[CRC16]

    CARTBUS --> CART_CTRL[CART_CONTROL]
    CARTBUS --> BUS_CTRL[BUS_CONTROL]
    CARTBUS --> BUS_TIMER[BUS_TIMER]
    CARTBUS --> BUS_DATA[BUS_DATA]
    CARTBUS --> CART_READ[CART_READ_DATA]
    CARTBUS --> CART_STATUS[CART_STATUS]
    CARTBUS --> CART_BUF[CART_BUFFER]
    CARTBUS --> MBC5[MBC5_DATA]
    CARTBUS --> NOR[NOR_*]
```

*La jerarquía se muestra de forma general. `CART_BUFFER` pertenece a `rtl/CARTRIDGE/`, pero se instancia directamente en `cart_top`.*

Todos estos bloques forman parte de `cart_top.v`. Los pines SPI se sincronizan con `clk`; SCLK no se usa como reloj de registros.

### 2.1. Transporte SPI (`rtl/SPI/`)

| Archivo | Función |
|---|---|
| `SPI_TOP.v` | Interconecta sincronizador, control, contador y registros. |
| `SPI_SYNC.v` | Sincroniza SCLK, MOSI y CS_N y detecta los flancos del reloj SPI. |
| `SPI_CONTROL.v` | Genera CLR, SH_RX, LD_TX, SH_TX y rx_valid a partir de los flancos y el contador. |
| `SPI_COUNTER.v` | Cuenta los ocho bits de cada byte recibido. |
| `SPI_SHIFT_REG.v` | Ensambla el byte recibido y desplaza el byte de respuesta por MISO. |

El protocolo eléctrico es SPI modo 0, MSB primero: recibe en flanco ascendente y prepara la salida en flanco descendente. `rx_valid` indica la recepción del octavo bit; la respuesta registrada se transmite en el byte siguiente. CS_N alto reinicia el transporte de la trama, pero no cancela operaciones NOR ya aceptadas.

### 2.2. Protocolo de aplicación (`rtl/PROTOCOL/`)

```mermaid
flowchart LR
    A[Comando SPI desde el micro] --> B[SPI_TOP]
    B --> C[PROTOCOL_TOP]
    C --> D{Tipo de operacion}

    D -->|Lectura| E[CART_BUS_TOP]
    D -->|Identificacion| E
    D -->|Borrado| E
    D -->|Programacion| E

    E --> F[Control del bus del cartucho]
    F --> G[ROM / Flash del cartucho]

    G --> F
    F --> E
    E --> C
    C --> B
    B --> H[Respuesta SPI al micro]
```

| Archivo | Función |
|---|---|
| `PROTOCOL_TOP.v` | Conecta los controladores y caminos de datos y selecciona la respuesta. |
| `PROTOCOL_CONTROL.v` | Registra opcode, posición de byte y estado inicial; reconoce la firma C9 y selecciona el controlador. |
| `PROTOCOL_DATA.v` | Registra el byte de respuesta y las solicitudes de un ciclo hacia el bus. |
| `PROTOCOL_READ_CONTROL.v` | FSM del comando 54: valida la lectura, espera al bus y ordena la transmisión. |
| `PROTOCOL_READ_DATA.v` | Guarda dirección, cantidad, bytes restantes e índice del búfer. |
| `PROTOCOL_PAGE_CONTROL.v` | Valida argumentos, alineación, banco, estado y CRC del comando 59; controla la recepción y el polling. |
| `PROTOCOL_PAGE_DATA.v` | Registra argumentos, acumula CRC y almacena 32 bytes de la página. |
| `PROTOCOL_SHORT_CONTROL.v` | Control y respuesta de selección de banco, identificación, borrado, cierre y consultas. |
| `PROTOCOL_SHORT_DATA.v` | Registra argumentos de comandos cortos y parámetros compartidos de modificación. |
| `CRC16.v` | Actualización combinacional CRC16-CCITT-FALSE, polinomio 0x1021. |

### 2.3. Control de cartucho (`rtl/CARTRIDGE/`)

```mermaid
flowchart TD
    CARTBUS[CART_BUS_TOP]

    CARTBUS --> CTRL[CART_CONTROL]
    CARTBUS --> PHY[BUS_CONTROL + BUS_TIMER + BUS_DATA]
    CARTBUS --> READ[CART_READ_DATA]
    CARTBUS --> STATUS[CART_STATUS]
    CARTBUS --> BUFFER[CART_BUFFER]
    CARTBUS --> MAP[MBC5_DATA]
    CARTBUS --> NORSEQ[NOR_SEQUENCE]
    CARTBUS --> NORID[NOR_IDENTIFICATION]
    CARTBUS --> NORPOLL[NOR_POLLING]
    CARTBUS --> NORDATA[NOR_DATA]
```

| Archivo | Función |
|---|---|
| `CART_BUS_TOP.v` | Interconecta las dos FSM, registros de datos, temporizador y tablas NOR. |
| `CART_CONTROL.v` | FSM supervisora de ocho estados: decide la operación y solicita ciclos físicos. Valida rangos. |
| `BUS_CONTROL.v` | FSM física de 16 estados: fases RD/WR, cambio de dirección y polling. |
| `BUS_DATA.v` | Registra dirección, datos y señales físicas; habilita el control después de cuatro ciclos. |
| `BUS_TIMER.v` | Contador descendente de cinco bits, compartido por las fases eléctricas. |
| `MBC5_DATA.v` | Guarda banco pendiente, parte alta y banco confirmado. |
| `CART_READ_DATA.v` | Guarda dirección y longitud aceptadas y cuenta muestras de lectura. |
| `CART_STATUS.v` | Mantiene busy, ready, flash_done, modify_pending y mapper_locked. |
| `NOR_DATA.v` | Guarda tipo, dirección, paso de secuencia, página activa y último dato. |
| `NOR_SEQUENCE.v` | Traduce cada paso de borrado, programación o desbloqueo a dirección y dato. |
| `NOR_IDENTIFICATION.v` | Tabla de ciclos de identificación CFI, Autoselect y reset. |
| `NOR_POLLING.v` | Captura estado NOR, evalúa DQ7/DQ5/DQ1 y límite de iteraciones; enclava buffer_error. |
| `CART_BUFFER.v` | Memoria síncrona de 4096 × 8 bits, instanciada directamente en `cart_top`. |

La división entre `CART_CONTROL` y `BUS_CONTROL` permite distinguir qué operación se realiza de cómo se generan los pulsos físicos. Los registros de datos no implementan otra FSM de operación.

## 3. Máquinas de estados

### Control de operaciones: CART_CONTROL

La prioridad en reposo es modificación, identificación, selección de banco y lectura. El cierre del borrado (tipo 2) limpia la marca de operación pendiente cuando corresponde, sin iniciar una nueva secuencia física. El retorno a S_IDLE al terminar de emitir un borrado no significa que la NOR haya terminado internamente.

### Control eléctrico: BUS_CONTROL

A 40 MHz, cada ciclo dura 25 ns. Cargar 1 en `BUS_TIMER` representa dos ciclos (50 ns) y cargar 15 representa 16 ciclos (400 ns). Una lectura nominal tiene 50 ns de preparación, 400 ns con RD_N bajo y 50 ns de retención: 500 ns por byte, sin contar USB o SPI. Las fases de escritura y retorno coordinan DATA_DIR y la conducción de datos para evitar que ambos lados conduzcan simultáneamente.

### Lectura SPI: PROTOCOL_READ_CONTROL

Al desactivar CS_N, la FSM retorna a S_ARG. El controlador de páginas no necesita una FSM adicional: `page_pos` determina la recepción de argumentos, los 32 datos, CRC y consultas.

## 4. Protocolo SPI

Todos los valores de la tabla se expresan en hexadecimal. BH/BL: banco; AH/AL: dirección; NH/NL: cantidad; los argumentos multibyte se transmiten primero por el byte alto.

| Comando | Solicitud | Función |
|---|---|---|
| 42 | `42 BH BL 00` | Seleccionar banco MBC5. |
| 53 | `53 00 00 00 00` | Consultar banco confirmado. |
| 54 | `54 AH AL NH NL ...` | Leer entre 1 y 4096 bytes. |
| 49 | `49 STEP 00` | Ejecutar paso de identificación NOR (0–7). |
| 4A | `4A 00 00 00` | Consultar finalización y paso de identificación. |
| 57 | `57 KIND AH AL 00 00` | Tipo 0: borrar sector; tipo 2: cerrar borrado. |
| 58 | `58 00 00 00` | Firma 91 y estado del bus. |
| 59 | `59 BH BL AH AL [32 datos] CRC_H CRC_L 00 ...` | Programar página alineada y consultar estado. |
| 5A | `5A 00 00 00` | Firma 93 y capacidad de programación. |

El primer byte de respuesta es 00; C9 identifica los comandos reconocidos. 93 es la firma de capacidad de programación, no un comando USB. A5 significa aceptación o éxito según la fase, 01 ocupado, E1 rechazo de argumentos o fallo DQ5, E2 fallo DQ1, E3 timeout y E4 modificación pendiente. El CRC de página cubre cuatro bytes de argumentos y 32 datos, no el opcode; inicia en FFFF.

Para una lectura, el bloque `CART_BUFFER` se llena a partir de `sample_valid` y `sample_index`. Su puerto de lectura es síncrono, por lo que el protocolo debe anticipar el índice. No se inicializa la RAM: únicamente se envían posiciones válidas después de ready.

## 5. Direccionamiento y operaciones NOR

La memoria tiene 512 bancos de 16 KiB. El banco cero se accede por 0000–3FFF; los bancos 1–511 por 4000–7FFF. MBC5 recibe los ocho bits bajos del banco en 2000 y el noveno en 3000. El banco solo se confirma después de ambos ciclos. Las solicitudes no cruzan los límites de ventana.

Los primeros 64 KiB contienen ocho sectores de 8 KiB y el resto 127 sectores de 64 KiB. Las páginas de programación tienen 32 bytes, alineadas a 32. `NOR_IDENTIFICATION` traduce pasos 0 a 7 para preparar el mapper, reset, CFI, Autoselect y la variante D0/D1. El software verifica que la NOR sea x8 normal antes de escribir.

`NOR_SEQUENCE` define tres tipos: 0 (borrado por sector), 3 (programación con Write Buffer Program de 32 bytes) y 2 (desbloqueo del mapper tras programar). La tabla emite dirección, dato y `last`; este último indica que terminó la secuencia de comandos, no la operación interna de la memoria. No se utiliza Chip Erase.

En programación, `PROTOCOL_PAGE_DATA` recibe una página y `NOR_DATA` conserva su copia activa. `NOR_POLLING` comprueba el último byte usando DQ7 y evalúa fallos DQ5/DQ1 con relectura; el límite `POLL_LIMIT=180000` corresponde a iteraciones, no milisegundos. Tras el éxito se ejecuta el desbloqueo del mapper. El borrado se supervisa desde Python mediante polling y debe cerrarse explícitamente con el comando 57 tipo 2. No se usa doble búfer alternado.

## 6. Pines y restricciones

`constraints/cart.sdc` establece el periodo de 25 ns. `constraints/cart.cst` asigna las señales LVCMOS33.

| Señal | Pin FPGA |
|---|---|
| clk | 11 |
| spi_sclk / spi_mosi / spi_miso / spi_cs_n | 15 / 90 / 88 / 87 |
| cart_clk / cart_wr_n / cart_rd_n / cart_cs_n | 60 / 61 / 62 / 63 |
| cart_ctrl_oe / cart_data_dir | 48 / 59 |
| A0–A15 | 64, 65, 66, 67, 68, 69, 70, 71, 72, 76, 78, 79, 80, 82, 83, 84 |
| D0–D7 | 45, 44, 43, 42, 41, 40, 39, 38 |

El TOP fija `cart_clk=0` y `cart_cs_n=1` para acceder a la ROM. `cart_data` queda en alta impedancia salvo cuando `drive_data=1`. DATA_DIR=1 selecciona lectura; DATA_DIR=0 escritura. RD_N y WR_N son activos en bajo.

## 7. Resultados de implementación

Datos del registro incluido `build/cart_top_pnr.log` (último resultado de frecuencia tras enrutado):

| Recurso | Utilizado | Disponible |
|---|---:|---:|
| LUT4 | 1434 | 20736 |
| DFF | 926 | 15552 |
| ALU | 218 | 15552 |
| BSRAM | 2 | 46 |
| Frecuencia máxima reportada | 138,39 MHz | Objetivo: 40 MHz (PASS) |

La frecuencia máxima interna no autoriza cambiar el reloj físico: las esperas del bus están calculadas para 40 MHz. Los datos corresponden al reporte suministrado; no a una síntesis nueva. El ZIP no contiene un banco de pruebas RTL independiente. Para las verificaciones de datos incluidas, ver [roms/README.md](../roms/README.md).

No reconfigures la FPGA mientras la NOR esté ocupada. Consulta la recuperación en el [README principal](../README.md). Referencias del diseño: Gowin TN652, S29GL-N (tabla 10.3) y `HDR/Burnmaster-Firmware/CartReaderApp/GB.c`.

## 8. Puente SPI hacia la Flash externa (`flash_bridge`)

Además de `cart_top.fs`, el `fpga/Makefile` ofrece el objetivo `make -C fpga flash-bridge` (o `make compilar-puente-flash` desde la raíz), que compila `rtl/flash_bridge.v` con `constraints/flash_bridge.cst` y empaqueta con `gowin_pack --sspi_as_gpio --mspi_as_gpio` en `build/flash_bridge.fs`.

| Señal | Pin FPGA | Función |
|---|---|---|
| `spi_sclk` / `spi_mosi` / `spi_miso` / `spi_cs_n` | 15 / 90 / 88 / 87 | Enlace SSPI desde el CH32V203 |
| `flash_clk` / `flash_cs_n` / `flash_mosi` / `flash_miso` | 93 / 94 / 95 / 96 | Bus MSPI hacia la SPI Flash externa (`W25Q16JV`) |

El puente ocupa 1 LUT4, 0 DFF y 8 IOB, y mantiene `flash_clk = 0` mientras `spi_cs_n = 1` para evitar flancos espurios durante la transición tras `DONE`.
