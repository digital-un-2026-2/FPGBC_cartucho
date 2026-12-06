# FPGBC Cartridge Wishbone Controller
## Propósito del proyecto
El propósito de este repositorío se centra en diseñar un único controlador RTL que unifique el manejo de las memorias FRAM y FLASH/ROM del cartucho usando el estandar Whishbone y tomando como referencia los trabajos realizados por el grupo de la consola para la [FRAM](https://github.com/digital-un-2026-2/FPGBC_cartucho/tree/a2ad44e9fcd1bcc674f4aebbf3c0d4b30e50ffc0/fram_controller) y la [ROM](https://github.com/digital-un-2026-2/FPGBC_cartucho/tree/a2ad44e9fcd1bcc674f4aebbf3c0d4b30e50ffc0/cart_flash) así como lo trabajado en el siguiente [repositorío](https://github.com/JJmonsa/FPGBC_cartucho_litex.git).
## Carpetas revisadas
### Repositorio de la consola.
Inicialmente se reviso el repositorío de la consola, en donde se dieron los siguientes hallazgos:
- El controlador propuesto para la FRAM funciona perfectamente para la lectura y escritura de datos, sin embargo, falta adaptar este trabajo para que funcione bajo el protocolo Wishbone y no hayan problemas de integración con todo el sistema.
- El controlador propuesto para la ROM funciona en el caso específico de la calculadora, teniendo un problema ya que solo direcciona 14 bits, limitando la ROM a 16KB.

### Primera propuesta de integración.
Posteriormente, se reviso una primera propuesta como integración de estos controladores:
- Conecta los pines bidireccionales de entrada y salida del cartucho hacia Litex (Entrada, salida y habilitación), sin embargo existe conflicto con la asignación de algunos de los pines.
- Se unifican ambos controladores a traves del puente Wishbone, sin modificar el funcionamiento del controlador de la ROM, por lo que aún no se puede acceder a la capacidad completa de la misma.  

## Nueva propuesta
Se propone un único controlador con interfaz directa hacia el bus Wishbone y los pines físicos del cartucho, decidiendo si estos se conectan hacia la RAM o hacia la FLash. 

## Controlador unificado `cart_ctrl_wb`

### Interfaz Wishbone (classic, 32 bits, direcciones de byte)

| Señal | Dir. | Descripción |
|---|---|---|
| `wb_cyc_i`, `wb_stb_i` | in | Petición. Una transacción a la vez. |
| `wb_we_i`, `wb_sel_i[3:0]` | in | Escritura y máscara de bytes. |
| `wb_adr_i[23:0]` | in | Dirección de **byte**. `adr[23]` elige la memoria. |
| `wb_dat_i[31:0]` | in | Dato a escribir (little endian). |
| `wb_ack_o` | out | Un pulso de un ciclo por transacción. |
| `wb_dat_o[31:0]` | out | Dato leído, válido en el ciclo de `ack`. |

### Mapa de direcciones del esclavo

| `adr[23]` | Rango (`adr[22:0]`) | Memoria | Acceso |
|---|---|---|---|
| 0 | `0x000000 – 0x7FFFFF` | Flash S29GL064N, **8 MB completos** (512 bancos de 16 KB) | Solo lectura. Las escrituras se ignoran pero reciben `ack`. |
| 1 | `0x00000 – 0x1FFFF` | FRAM FM28V100, **128 KB completos** (16 bancos de 8 KB) | Lectura y escritura con `sel`. |

- **Flash:** el banco es `adr[22:14]` y el desplazamiento `adr[13:0]`.
  - Banco 0: se lee directamente en `0x0000–0x3FFF` del bus del cartucho.
  - Bancos 1–511: el controlador escribe ROMB0 (`0x2000`, bits 7:0) y ROMB1 (`0x3000`, bit 8) en el MBC5 y luego lee por la ventana `0x4000–0x7FFF`.
  - El banco escrito se recuerda (`rom_bank_reg`), así que ROMB solo se reescribe cuando el banco cambia.
- **FRAM:** `adr[16:0]` va al `fram_controller` validado, que maneja RAMG/RAMB y la ventana `0xA000–0xBFFF`.
- **`sel = 0000`:** una escritura con máscara vacía recibe `ack` sin tocar el bus.

### Arquitectura

`rtl/cart_ctrl_wb.v` es un top **estructural**: solo instancia submódulos.

| Módulo | Tipo | Función |
|---|---|---|
| `cart_bus_init` | secuencial | Mantiene el bus inactivo tras el reset (ver *arranque*). |
| `wb_req_decoder` | combinacional | Decodifica `adr`/`we`/`sel`: Flash o FRAM, banco, escritura ignorada. |
| `wb_slave_fsm` | FSM, 3 bloques, one-hot | Atiende la transacción, decide el dueño del bus y genera `ack`. |
| `wb_rdata_reg` | registro | Guarda el dato leído de la Flash o de la FRAM. |
| `rom_bank_reg` | registro | Banco actual del MBC5 y bandera de cambio. |
| `rom_bank_fsm` | FSM, 3 bloques, one-hot | Secuencia de escritura de ROMB0 y ROMB1. |
| `fram_timer` (reutilizado) | contador | Tiempos de la escritura de ROMB, con los mismos códigos `TSEL`. |
| `rom_bank_mux` | combinacional | Dirección y dato de ROMB0 o ROMB1. |
| `fram_dq_tri` (reutilizado) | triestado | Bus de datos durante la escritura de ROMB. |
| `cart_memory` (validado) | lector Flash | Lectura de 4 bytes a 32 bits. |
| `fram_controller` (validado) | controlador FRAM | Lectura y escritura de la FRAM. |
| `cart_pin_mux` | combinacional | Conecta los pines del cartucho al dueño actual (Flash, ROMB o FRAM). |

**Archivos validados sin modificar.** Son copias byte a byte (comprobadas con `cmp`) de `FPGBC_cartucho` en el commit `a2ad44e`:

- `rtl/cart_flash/*.v`
- `rtl/fram_controller/*.v` y `times.vh` (sin `fram_controller_tb.v`).

### Tiempos

Todos los tiempos salen de `rtl/fram_controller/times.vh` y `rtl/constantes_tiempo.vh`; el RTL no tiene números fijos.

| Parámetro | Valor | Origen |
|---|---|---|
| Reloj | 40 MHz | `times.vh:12` (`FRAM_CLK_MHZ`) |
| `T_TURN`, `T_SU`, `T_ACC` | 50 / 150 / 200 ns | `times.vh:15-17` |
| `T_WP`, `T_HD`, `T_PC` | 150 / 100 / 150 ns | `times.vh:18-20` |
| Espera de la Flash | 400 ns = 16 ciclos a 40 MHz | `constantes_tiempo.vh` (`FLASH_T_WAIT_NS`); mismo valor que `cart_flash/test/SOC.v:6` (`CART_WAIT_CYCLES = 16`) y `FPGBC_unal_target.py:193` (`flash_wait_cycles=16`) |

La escritura de ROMB0 y ROMB1 usa los tiempos de escritura de la FRAM: `T_SU`, `T_WP`, `T_HD` y `T_PC`.

### Arranque (`cart_bus_init`)

Mientras el OE del TXB0104 está en 0, los divisores resistivos del cartucho llevan `#WR`, `#RD` y `#CS` a 0. Al habilitarse el buffer, `#WR` sube, y ese flanco puede registrarse en el MBC5 como una escritura.

Para que no caiga en RAMG (`0x0000`), durante el reset y `FRAM_CYCLES(FRAM_T_PC_NS)` ciclos después el controlador mantiene:

- la dirección en `0xFFFF`, que no corresponde a ningún registro del MBC5;
- `#WR`, `#RD` y `#CS` inactivos.

La simulación comprueba que la única escritura espuria ocurre en `0xFFFF`.

## Pines

Los pines se tomaron de los lectores actuales, que ya funcionan en placa:

- `cart_flash/test/gw2ar_eq144.cst` (repo `FPGBC_cartucho`);
- el recurso `cartridge` de `FPGBC_unal_platform.py`.

Las dos fuentes coinciden.

| Señal | Pin | `gw2ar_eq144.cst` | `FPGBC_unal_platform.py` |
|---|---|---|---|
| `cart_clk` | 60 | línea 14 | línea 78 |
| `cart_wr_n` | 61 | línea 16 | línea 79 |
| `cart_rd_n` | 62 | línea 18 | línea 80 |
| `cart_cs_n` | 63 | línea 20 | línea 81 |
| `cart_ctrl_oe` (OE del TXB0104) | 48 | línea 22 | línea 82 (`cmd_oe`) |
| `cart_data_dir` (DIR del SN74LVC8T245) | 59 | línea 24 | línea 83 |
| `cart_addr[0..15]` | 64 65 66 67 68 69 70 71 72 76 78 79 80 82 83 84 | líneas 28–58 | línea 84 |
| `cart_data[0..7]` | 45 44 43 42 41 40 39 38 | líneas 63–77 | línea 85 |

**Polaridades usadas:**

| Señal | Valor | Significado | Evidencia |
|---|---|---|---|
| `cart_ctrl_oe` | 1 | buffer de control habilitado | `cart_flash/test/SOC.v:41` (`= resetn`) y `fram_fsm.v:130` |
| `cart_data_dir` | 1 | cartucho → FPGA (lectura) | `cart_flash/test/SOC.v:42` |
| `cart_data_dir` | 0 | FPGA → cartucho (escritura) | `fram_controller.v:25` y `fram_fsm.v:221-238` |

**NO VERIFICADO:** no hay datasheet en el repo para confirmar estas polaridades, y en el esquemático de la consola DIR y OE aparecen sin conectar. La única evidencia es que los lectores actuales funcionan en placa.

**Nota sobre el CSV de pines:** en el CSV las etiquetas de D están invertidas. El `.cst` es el correcto (`D0` = pin 45, `D7` = pin 38).

## Estructura

```
rtl/                 controlador (top estructural + submódulos + .vh)
  cart_flash/        lector Flash validado (copia sin cambios)
  fram_controller/   controlador FRAM validado (copia sin cambios)
sim/                 un *_TB.v por módulo, modelos y Makefile
  models/            cart_model (MBC5 + Flash + FRAM), console_buffers, cart_bus_checker
  data/              firmware_mbc5.gb (calculadora, banco 0)
litex/               wrapper LiteX (CartridgeWB)
test/                SoC de prueba en placa SIN LiteX (calculadora por Wishbone)
```

## Simulación

Se necesita Icarus Verilog; el Makefile usa el del entorno pixi de `FPGBC_digital_UN` si existe.

```
cd sim
make            # corre los 11 testbenches y muestra PASA/FALLA
make cart_ctrl_wb_TB
make rapido     # barridos reducidos (-DRAPIDO)
make wave TB=cart_ctrl_wb_TB
make synth      # síntesis yosys synth_gowin del controlador
```

Cada testbench usa `always #10 clk = ~clk`, `$dumpfile`/`$dumpvars` y se compila con `-DBENCH`.

Como el reloj de simulación es de 50 MHz, `cart_bus_checker` mide los tiempos en ciclos (ciclos × periodo). Los mínimos que exige son los mismos ciclos que el RTL usa a 40 MHz.

**Lo que cubre `cart_ctrl_wb_TB`:**

- **Flash:**
  - banco 0 directo;
  - banco 1 y la caché de ROMB;
  - bancos 2, 255, 256, 300 y 511;
  - **barrido de los 512 bancos**;
  - los 16 KB completos del banco 0;
  - escrituras a la Flash ignoradas, incluida una a `0x2000`, que no cambia ROMB.
- **FRAM:** escrituras de palabra, media palabra y byte; lecturas; los 16 bancos.
- **Mixtas:**
  - Flash y FRAM intercaladas;
  - transacciones consecutivas;
  - `sel = 0`.
- **Comprobaciones globales:**
  - un `ack` por transacción;
  - tiempos del bus (`cart_bus_checker`);
  - sin contención en el bus de datos;
  - una única escritura espuria al arrancar, en `0xFFFF`.

## Integración en LiteX

`litex/cart_ctrl_wb_litex.py` define `CartridgeWB`.

El esclavo es uno solo, pero LiteX exige que las regiones sin caché estén en la zona de I/O (≥ `0x80000000`). Por eso el wrapper lo presenta en dos ventanas:

| Ventana | Origen por defecto | Tamaño | Modo |
|---|---|---|---|
| `bus_flash` | `0x20000000` | 8 MB | `r`, cacheable |
| `bus_fram` | `0x90000000` | 128 KB | `rw`, sin caché |

```python
from cart_ctrl_wb_litex import CartridgeWB
cart_pads = platform.request("cartridge")
self.cartridge = CartridgeWB(platform, cart_pads)   # flash_wait_cycles opcional
self.cartridge.add_to_soc(self)
```

Las interfaces se llaman `bus_flash` y `bus_fram`, igual que en `CartridgeMemoryController`. Por eso los `add_slave` que ya tiene el target sirven sin cambios.

**Prueba en placa desde la BIOS de LiteX:**

```
mem_read  0x20000000 64           # Flash banco 0 (cabecera de la ROM)
mem_read  0x20004000 64           # Flash banco 1
mem_read  0x207FC000 64           # Flash banco 511 (último)
mem_write 0x90000000 0x12345678   # FRAM
mem_read  0x90000000 4
mem_read  0x9001E000 16           # FRAM banco 15
```

El banco `N` de la Flash está en `0x20000000 + N × 0x4000`.

**Build completo verificado:** el SoC LiteX completo pasó yosys, nextpnr y gowin_pack y generó el `.fs`, con `FemtoRV32.clk` a 100.8 MHz (PASA a 40 MHz).

| Recurso | Uso |
|---|---|
| LUT4 | 6094 / 20736 (29 %) |
| DFF | 2800 / 15552 (18 %) |
| BSRAM | 18 / 46 |

Ese build se hizo sobre una copia del target, sin modificar `repo_consola`.

## Prueba en placa sin LiteX (`test/`)

Es la calculadora del profesor (`cart_flash/test/SOC.v`), con el cartucho conectado por `femtorv_wb_bridge` y `cart_ctrl_wb` en lugar del lector directo. Usa los mismos pines (`SOC_wb.cst`).

| `mem_addr` | Contenido |
|---|---|
| `0x00000000 – 0x00000FFF` | programa (Flash banco 0) |
| `0x00001000 – 0x00002FFF` | BRAM |
| `0x01000000 – 0x017FFFFF` | Flash completa |
| `0x01800000 – 0x0181FFFF` | FRAM |

```
cd test
make sim_bridge    # puente FemtoRV -> Wishbone
make sim_calc      # calculadora completa: 2+3, 7*6, 9/3, sqrt(16) por UART
make build         # bitstream out/SOC_wb.fs
make load          # carga en SRAM (openFPGALoader)
```

Usa los núcleos de `repo_consola/FPGBC_digital_UN/test/env/min_soc/cores` (variable `CONSOLA`).

**Resultados verificados:**

- `sim_bridge` PASA.
- `sim_calc` PASA: la calculadora se ejecuta desde la Flash por Wishbone, con la RAM envenenada para que ningún dato inicial venga de la BRAM.
- `build` genera `out/SOC_wb.fs` con `CPU.clk` a 52.4 MHz (PASA a 40 MHz), 5750 LUT4 (27 %) y los 35 puertos colocados.

Si el entorno pixi está movido de carpeta, `nextpnr` necesita `LD_LIBRARY_PATH=<pixi>/lib` y `gowin_pack` debe llamarse con `python -m`. Los dos se pueden pasar al Makefile con `NEXTPNR=` y `PACK=`.

## NO VERIFICADO

- **Polaridad de OE (pin 48) y DIR (pin 59):** no hay datasheet ni conexión en el esquemático. Se usa la polaridad de los lectores que funcionan en placa.
- **Comportamiento real del MBC5 en la GW1NZ:**
  - que ROMB1 (`0x3000`) tome el bit 8 del banco;
  - que ROMB se registre en el flanco de subida de `#WR` con los tiempos de la FRAM;
  - que la selección de la FRAM siga la Hipótesis 1 (`RAMG = 0x0A`, `#CS = 0` y `A[15:13] = 101`).

  El modelo de simulación implementa ese comportamiento; la placa no lo ha confirmado.
- **Que la Flash ignore un pulso aislado de `#WE`:** escribir ROMB pone `#WR = 0` en direcciones `0x2000` y `0x3000` sin la secuencia de desbloqueo. Si el MBC5 propaga `#WR` a la Flash, esta debería ignorarlo.
- **DIR del buffer U4 del cartucho**, que controla el MBC5.
- **Tiempos reales en la placa:** capacitancias, retardos de los buffers y niveles de los divisores resistivos.
- **Que la escritura espuria de arranque en `0xFFFF` sea inocua en el MBC5 real.**
- **Bitstream de `test/` en placa:** se generó y pasa la simulación, pero no se ha cargado.
- **Bitstream del SoC LiteX en placa:** se generó, pero no se ha cargado.
