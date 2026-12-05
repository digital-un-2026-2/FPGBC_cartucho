`timescale 1ns/1ps
// ROM BANK MUX: dirección y dato de la escritura a ROMB (combinacional).
//   reg_hi = 0: 0x2000 <- banco[7:0]
//   reg_hi = 1: 0x3000 <- {0000000, banco[8]}

`include "cart_defs.vh"

module rom_bank_mux (
    input  wire        reg_hi,
    input  wire [8:0]  banco,
    output wire [15:0] addr,
    output wire [7:0]  data
);

    assign addr = reg_hi ? `MBC5_ROMB1_ADDR : `MBC5_ROMB0_ADDR;
    assign data = reg_hi ? {7'b0000000, banco[8]} : banco[7:0];

endmodule
