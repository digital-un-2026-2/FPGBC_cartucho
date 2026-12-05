// Constantes de tiempo del controlador unificado del cartucho.
//
// Una sola fuente de verdad: los tiempos del bus Game Boy vienen de
// fram_controller/times.vh (validado en placa por el equipo FRAM). Aquí solo
// se agregan los tiempos propios de la lectura de la Flash.
//
// Escrituras a los registros ROMB del MBC5 (0x2000 / 0x3000): usan el mismo
// ciclo de bus que las escrituras a RAMB / RAMG de fram_fsm.v (ESCRIBIR_BUS),
// es decir FRAM_T_TURN_NS, FRAM_T_SU_NS, FRAM_T_WP_NS, FRAM_T_HD_NS y
// FRAM_T_PC_NS a través de fram_timer.v.

`ifndef CONSTANTES_TIEMPO_VH
`define CONSTANTES_TIEMPO_VH

`include "times.vh"     // FRAM_CLK_MHZ, FRAM_T_*_NS, FRAM_CYCLES(), TSEL_*

// Lector Flash (cart_memory -> control_fsm): duración de cada estado de
// espera WAIT1 / WAIT2 / WAIT4. 400 ns = 16 ciclos a 40 MHz, el valor con el
// que se validó la calculadora en placa (cart_flash/test/SOC.v línea 6 y
// FPGBC_unal_target.py línea 193: flash_wait_cycles=16).
`define FLASH_T_WAIT_NS     400
`define FLASH_WAIT_CYCLES   `FRAM_CYCLES(`FLASH_T_WAIT_NS)

`endif
