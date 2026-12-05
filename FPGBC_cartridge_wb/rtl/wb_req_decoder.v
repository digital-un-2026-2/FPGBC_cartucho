`timescale 1ns/1ps
// WB REQ DECODER: decodifica la petición Wishbone (combinacional).
//
// wb_adr es dirección de BYTE dentro de la ventana de 16 MB del cartucho:
//   adr[23] = 0 -> Flash, 8 MB: banco = adr[22:14] (0..511), offset = adr[13:0]
//   adr[23] = 1 -> FRAM, 128 KB: adr[16:0] (adr[22:17] se ignoran: alias)
// Los bits adr[1:0] los ignoran los lectores: siempre se accede a la palabra
// alineada y wb_sel indica los carriles de escritura.

module wb_req_decoder (
    input  wire [23:0] wb_adr,
    input  wire        wb_we,
    input  wire [3:0]  wb_sel,
    input  wire        fram_wr_go,     // wb_slave_fsm: pedir escritura a la FRAM
    output wire        is_fram,
    output wire        wr_ignore,      // escritura que se reconoce sin tocar el bus
    output wire [8:0]  rom_bank,
    output wire        rom_win,        // 1 = banco 1..511, leer por 0x4000-0x7FFF
    output wire [13:0] flash_addr,
    output wire [16:0] fram_addr,
    output wire [3:0]  fram_wmask
);

    assign is_fram    = wb_adr[23];
    assign rom_bank   = wb_adr[22:14];
    assign rom_win    = |wb_adr[22:14];
    assign flash_addr = wb_adr[13:0];
    assign fram_addr  = wb_adr[16:0];

    // La Flash es solo lectura: toda escritura a ella se ignora.
    // Una escritura a la FRAM sin carriles (sel = 0) tampoco hace nada.
    assign wr_ignore  = wb_we && (!wb_adr[23] || (wb_sel == 4'b0000));

    // mem_wmask del fram_controller: dura lo que dura fram_wr_go (un ciclo)
    assign fram_wmask = fram_wr_go ? wb_sel : 4'b0000;

endmodule
