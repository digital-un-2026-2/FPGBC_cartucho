`timescale 1ns/1ps
// ROM BANK REG: recuerda el último banco escrito en ROMB del MBC5
// (síncrono, flanco +) e indica si hay que volver a escribirlo.
// Mismo esquema que fram_bank_selector.v, con 9 bits (512 bancos de 16 KB).

module rom_bank_reg (
    input  wire       clk,
    input  wire       rst,
    input  wire [8:0] banco,
    input  wire       bank_ld,        // rom_bank_fsm: ROMB ya quedó escrito
    output wire       banco_cambia
);

    reg [8:0] banco_actual;
    reg       banco_valido;

    always @(posedge clk) begin
        if (rst) begin
            banco_actual <= 9'd0;
            banco_valido <= 1'b0;
        end else if (bank_ld) begin
            banco_actual <= banco;
            banco_valido <= 1'b1;
        end
    end

    assign banco_cambia = !banco_valido || (banco != banco_actual);

endmodule
