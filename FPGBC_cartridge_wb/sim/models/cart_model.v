`timescale 1ns/1ps
// Modelo del cartucho MBC5 visto desde su conector (solo simulación).
//
//   MBC5 : RAMG (0x0000-0x1FFF), ROMB0 (0x2000-0x2FFF), ROMB1 (0x3000-0x3FFF),
//          RAMB (0x4000-0x5FFF). Captura en el flanco de subida de #WR.
//          ROMB arranca en 1, como un MBC5 real.
//   Flash: 8 MB. ROM_CE = !A15. 0x0000-0x3FFF -> banco 0;
//          0x4000-0x7FFF -> banco ROMB (incluido el 0, como en un MBC5).
//          Los primeros GB_BYTES salen de la imagen GB_HEX (si se da); el
//          resto es flash_patron().
//   FRAM : 128 KB. RAM_CE según la Hipótesis 1 de fram_controller/README:
//          RAMG == 0x0A && #CS == 0 && A[15:13] == 101. Índice {RAMB, A12..A0}.
//
// Tiempo de acceso: el dato solo es válido T_ACC ns después de que #RD y la
// dirección se estabilizan; antes el modelo entrega 8'hxx para delatar una
// captura prematura.

module cart_model #(
    parameter real    T_ACC    = 100.0,
    parameter         GB_HEX   = "none",
    parameter integer GB_BYTES = 16384
) (
    input  wire [15:0] addr,
    input  wire        wr_n,
    input  wire        rd_n,
    input  wire        cs_n,
    inout  wire [7:0]  d
);

`include "patrones.vh"

    reg [7:0] ramg = 8'h00;
    reg [8:0] romb = 9'd1;
    reg [3:0] ramb = 4'd0;

    reg [7:0] gb   [0:GB_BYTES-1];
    reg [7:0] fram [0:131071];

    integer k;
    initial begin
        for (k = 0; k < GB_BYTES; k = k + 1) gb[k] = flash_patron(k);
        if (GB_HEX != "none") $readmemh(GB_HEX, gb);
        for (k = 0; k < 131072; k = k + 1) fram[k] = fram_patron(k);
    end

    // Byte de la Flash en la dirección física de 23 bits
    function [7:0] flash_byte;
        input [22:0] a;
        flash_byte = (a < GB_BYTES) ? gb[a] : flash_patron(a);
    endfunction

    // ---------------- Lectura ----------------
    wire [22:0] rom_full = addr[14] ? {romb, addr[13:0]} : {9'd0, addr[13:0]};
    wire        rom_oe   = !rd_n && !addr[15];
    wire        ram_sel  = (ramg == 8'h0A) && !cs_n && (addr[15:13] == 3'b101);
    wire        ram_oe   = ram_sel && !rd_n;
    wire [16:0] fram_idx = {ramb, addr[12:0]};

    // La clave retrasada solo iguala a la actual si nada cambió en T_ACC
    wire [23:0] rom_key = {rom_oe, rom_full};
    wire [17:0] ram_key = {ram_oe, fram_idx};
    wire [23:0] rom_key_d;
    wire [17:0] ram_key_d;
    assign #(T_ACC) rom_key_d = rom_key;
    assign #(T_ACC) ram_key_d = ram_key;

    wire [7:0] rom_q = flash_byte(rom_full);
    wire [7:0] ram_q = fram[fram_idx];

    assign d = rom_oe ? ((rom_key_d === rom_key) ? rom_q : 8'hxx) : 8'bz;
    assign d = ram_oe ? ((ram_key_d === ram_key) ? ram_q : 8'hxx) : 8'bz;

    wire cart_oe = rom_oe || ram_oe;      // el cartucho maneja el bus de datos

    // ---------------- Escritura ----------------
    integer n_ramg_on = 0, n_ramg_off = 0, n_romb0 = 0, n_romb1 = 0;
    integer n_ramb = 0, n_fram_w = 0, n_wr_x = 0, n_wr_otro = 0;
    integer n_rom_rd = 0, n_fram_r = 0;
    reg [15:0] ult_wr_x_addr = 16'h0000;   // dirección de la última escritura inválida

    always @(posedge wr_n) begin
        if (^d === 1'bx) begin
            n_wr_x        = n_wr_x + 1;        // dato inválido: no se captura
            ult_wr_x_addr = addr;
        end else begin
            casez (addr[15:12])
                4'b000?: begin
                    ramg <= d;
                    if (d == 8'h0A) n_ramg_on  = n_ramg_on + 1;
                    else            n_ramg_off = n_ramg_off + 1;
                end
                4'b0010: begin romb[7:0] <= d;    n_romb0 = n_romb0 + 1; end
                4'b0011: begin romb[8]   <= d[0]; n_romb1 = n_romb1 + 1; end
                4'b010?: begin ramb      <= d[3:0]; n_ramb = n_ramb + 1; end
                default:
                    if (ram_sel) begin
                        fram[fram_idx] <= d;
                        n_fram_w = n_fram_w + 1;
                    end else begin
                        n_wr_otro = n_wr_otro + 1;
                    end
            endcase
        end
    end

    always @(posedge rd_n) begin
        if (!addr[15])   n_rom_rd = n_rom_rd + 1;
        else if (ram_sel) n_fram_r = n_fram_r + 1;
    end

endmodule
