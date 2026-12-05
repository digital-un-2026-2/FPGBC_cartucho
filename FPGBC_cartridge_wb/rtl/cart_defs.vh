// Códigos compartidos del controlador unificado del cartucho.

`ifndef CART_DEFS_VH
`define CART_DEFS_VH

// Dueño de los pines del cartucho (wb_slave_fsm -> cart_pin_mux)
`define OWN_FLASH   2'd0    // lector Flash (cart_memory); también el reposo
`define OWN_ROMB    2'd1    // escritura de los registros ROMB del MBC5
`define OWN_FRAM    2'd2    // fram_controller

// Registros de banco de ROM del MBC5 (README del cartucho, líneas 106-110)
`define MBC5_ROMB0_ADDR 16'h2000   // bits 7..0 del banco
`define MBC5_ROMB1_ADDR 16'h3000   // bit 8 del banco

// Sentido del buffer de datos de la consola (SN74LVC8T245, pin 59).
// Igual que fram_fsm.v líneas 59-60 y cart_flash/test/SOC.v línea 42.
`define DIR_HACIA_CTRL  1'b1       // cartucho -> FPGA (lectura / reposo)
`define DIR_HACIA_CART  1'b0       // FPGA -> cartucho (escritura)

`endif
