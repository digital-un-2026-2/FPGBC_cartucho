`timescale 1ns/1ps
// WB RDATA REG: palabra devuelta al bus Wishbone (síncrono, flanco +).
// Se carga un ciclo antes de wb_ack, así wb_dat_o es estable y válido
// durante todo el ciclo de ack. Ambas fuentes ya entregan little-endian
// (cart_memory.v líneas 71-78, fram_data_reg.v).

module wb_rdata_reg (
    input  wire        clk,
    input  wire        rst,
    input  wire        ld_flash,
    input  wire        ld_fram,
    input  wire [31:0] flash_rdata,
    input  wire [31:0] fram_rdata,
    output reg  [31:0] wb_dat_o
);

    always @(posedge clk) begin
        if (rst)           wb_dat_o <= 32'd0;
        else if (ld_flash) wb_dat_o <= flash_rdata;
        else if (ld_fram)  wb_dat_o <= fram_rdata;
    end

endmodule
