`timescale 1ns/1ps
// CART PIN MUX: decide quién maneja los pines del cartucho (combinacional).
//
//   OWN_FLASH (también reposo): lector cart_memory, solo lectura.
//       A15 = 0, A14 = rom_win (banco 0: 0x0000-0x3FFF; 1..511: 0x4000-0x7FFF),
//       A13..A0 = cart_memory. #WR = #CS = 1, #RD = !read_enable, DIR = cartucho->FPGA
//       (cart_flash/test/SOC.v líneas 42-46).
//   OWN_ROMB: rom_bank_fsm, escritura a 0x2000 / 0x3000 con #CS = 1.
//   OWN_FRAM: fram_controller, tal cual.
//
// Arranque (cart_bus_init): en rst el buffer de control (pin 48) está en
// alta impedancia, igual que la secuencia RESET de fram_fsm.v (líneas
// 149-152) y SOC.v línea 41. Durante todo init la dirección es 0xFFFF, que
// no selecciona Flash, FRAM ni registros MBC5: así el flanco de #WR que
// aparece al habilitar el buffer no escribe nada en el cartucho.

`include "cart_defs.vh"

module cart_pin_mux (
    input  wire        rst,
    input  wire        init,            // rst o arranque del bus
    input  wire [1:0]  owner,
    // lector Flash
    input  wire        rom_win,
    input  wire [15:0] flash_cart_addr,
    input  wire        flash_re,
    // escritura ROMB
    input  wire [15:0] romb_addr,
    input  wire        romb_wr_n,
    input  wire        romb_d_oe,
    input  wire        romb_dir,
    // FRAM
    input  wire [15:0] fram_addr,
    input  wire        fram_wr_n,
    input  wire        fram_rd_n,
    input  wire        fram_cs_n,
    input  wire        fram_cmd_oe,
    input  wire        fram_data_dir,
    // pines
    output reg  [15:0] cart_addr,
    output reg         cart_wr_n,
    output reg         cart_rd_n,
    output reg         cart_cs_n,
    output reg         cart_ctrl_oe,
    output reg         cart_data_dir,
    output reg         romb_d_oe_pin,   // habilita el tri-estado de ROMB
    output wire        cart_clk
);

    assign cart_clk = 1'b0;     // contacto 2 sin uso (SOC.v línea 43)

    always @(*) begin
        // OWN_FLASH / reposo
        cart_addr     = {1'b0, rom_win, flash_cart_addr[13:0]};
        cart_wr_n     = 1'b1;
        cart_rd_n     = rst || !flash_re;
        cart_cs_n     = 1'b1;
        cart_ctrl_oe  = !rst;
        cart_data_dir = `DIR_HACIA_CTRL;
        romb_d_oe_pin = 1'b0;
        case (owner)
            `OWN_ROMB: begin
                cart_addr     = romb_addr;
                cart_wr_n     = romb_wr_n;
                cart_rd_n     = 1'b1;
                cart_data_dir = romb_dir;
                romb_d_oe_pin = romb_d_oe;
            end
            `OWN_FRAM: begin
                cart_addr     = fram_addr;
                cart_wr_n     = fram_wr_n;
                cart_rd_n     = fram_rd_n;
                cart_cs_n     = fram_cs_n;
                cart_ctrl_oe  = fram_cmd_oe && !rst;
                cart_data_dir = fram_data_dir;
            end
            default: ;
        endcase
        if (init) begin                 // arranque: todo inactivo en 0xFFFF
            cart_addr     = 16'hFFFF;
            cart_wr_n     = 1'b1;
            cart_rd_n     = 1'b1;
            cart_cs_n     = 1'b1;
            cart_data_dir = `DIR_HACIA_CTRL;
            romb_d_oe_pin = 1'b0;
        end
    end

endmodule
