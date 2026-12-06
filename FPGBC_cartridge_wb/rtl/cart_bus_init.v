`timescale 1ns/1ps
// CART BUS INIT: arranque seguro del bus del cartucho (síncrono, flanco +).
//
// Mientras el buffer de control (TXB0104, pin 48) está deshabilitado, los
// divisores resistivos del cartucho llevan #WR / #RD / #CS a 0. Al habilitar
// el buffer, #WR sube y el MBC5 captura lo que haya en el bus como una
// escritura a la dirección presente. Para que ese flanco no caiga en un
// registro del MBC5 (RAMG en 0x0000, ROMB, RAMB) ni en la Flash o la FRAM,
// cart_pin_mux pone la dirección 0xFFFF durante init (A15 = 1 -> sin CE de
// Flash; A15..A13 = 111 -> sin CE de FRAM; 0xFFFF no es registro MBC5).
//
// init = 1 durante rst y FRAM_CYCLES(FRAM_T_PC_NS) ciclos después, con el
// buffer ya habilitado y las líneas inactivas. El resto del controlador se
// mantiene en reset mientras init = 1.

`include "constantes_tiempo.vh"

module cart_bus_init (
    input  wire clk,
    input  wire rst,
    output wire init
);

    localparam integer N_INIT = `FRAM_CYCLES(`FRAM_T_PC_NS);

    reg [7:0] cuenta;

    always @(posedge clk) begin
        if (rst)                 cuenta <= 8'd0;
        else if (cuenta < N_INIT) cuenta <= cuenta + 8'd1;
    end

    assign init = rst || (cuenta < N_INIT);

endmodule
