`timescale 1ns/1ps
// ROM BANK FSM: escribe el banco de ROM en el MBC5 (flanco +).
//
// Dos ciclos de escritura de bus Game Boy, con #CS = 1 (como una Game Boy
// real: #CS solo baja en 0xA000-0xFDFF):
//     0x2000 <- banco[7:0]     (ROMB0)
//     0x3000 <- banco[8]       (ROMB1)
// Cada ciclo sigue la misma secuencia que ESCRIBIR_BUS de fram_fsm.v
// (TURN -> SU -> WP -> HD -> PC), ya probada en placa con RAMB / RAMG, y
// los tiempos los cuenta una instancia de fram_timer.v con los mismos
// códigos TSEL_* de times.vh.
//
// Tres bloques: registro de estado, estado siguiente y salidas (Moore, con
// valores por defecto). 12 estados -> one-hot (convención de fram_fsm.v).

`include "constantes_tiempo.vh"
`include "cart_defs.vh"

module rom_bank_fsm (
    input  wire       clk,
    input  wire       rst,
    input  wire       go,             // wb_slave_fsm: escribir ROMB
    input  wire       tmr_done,
    output reg        tmr_ld,
    output reg  [2:0] tmr_sel,
    output reg        reg_hi,         // 0: ROMB0 (0x2000), 1: ROMB1 (0x3000)
    output reg        wr_n,
    output reg        d_oe,
    output reg        data_dir,
    output reg        bank_ld,        // rom_bank_reg: guardar el banco escrito
    output reg        done
);

    localparam R_IDLE  = 12'b000000000001;
    localparam LO_TURN = 12'b000000000010;
    localparam LO_SU   = 12'b000000000100;
    localparam LO_WP   = 12'b000000001000;
    localparam LO_HD   = 12'b000000010000;
    localparam LO_PC   = 12'b000000100000;
    localparam HI_TURN = 12'b000001000000;
    localparam HI_SU   = 12'b000010000000;
    localparam HI_WP   = 12'b000100000000;
    localparam HI_HD   = 12'b001000000000;
    localparam HI_PC   = 12'b010000000000;
    localparam R_FIN   = 12'b100000000000;

    reg [11:0] state, next_state;

    // 1) Registro de estado
    always @(posedge clk) begin
        if (rst) state <= R_IDLE;
        else     state <= next_state;
    end

    // 2) Estado siguiente
    always @(*) begin
        next_state = state;
        case (state)
            R_IDLE:  if (go)       next_state = LO_TURN;
            LO_TURN: if (tmr_done) next_state = LO_SU;
            LO_SU:   if (tmr_done) next_state = LO_WP;
            LO_WP:   if (tmr_done) next_state = LO_HD;
            LO_HD:   if (tmr_done) next_state = LO_PC;
            LO_PC:   if (tmr_done) next_state = HI_TURN;
            HI_TURN: if (tmr_done) next_state = HI_SU;
            HI_SU:   if (tmr_done) next_state = HI_WP;
            HI_WP:   if (tmr_done) next_state = HI_HD;
            HI_HD:   if (tmr_done) next_state = HI_PC;
            HI_PC:   if (tmr_done) next_state = R_FIN;
            R_FIN:                 next_state = R_IDLE;
            default:               next_state = R_IDLE;
        endcase
    end

    // 3) Salidas (Moore, valores por defecto = bus en reposo)
    always @(*) begin
        tmr_ld   = 1'b0;
        tmr_sel  = `TSEL_NONE;
        reg_hi   = 1'b0;
        wr_n     = 1'b1;
        d_oe     = 1'b0;
        data_dir = `DIR_HACIA_CTRL;
        bank_ld  = 1'b0;
        done     = 1'b0;
        case (state)
            R_IDLE:  tmr_ld = 1'b1;
            LO_TURN: tmr_sel = `TSEL_TURN;
            LO_SU: begin
                d_oe = 1'b1; data_dir = `DIR_HACIA_CART; tmr_sel = `TSEL_SU;
            end
            LO_WP: begin
                wr_n = 1'b0; d_oe = 1'b1; data_dir = `DIR_HACIA_CART; tmr_sel = `TSEL_WP;
            end
            LO_HD: begin
                d_oe = 1'b1; data_dir = `DIR_HACIA_CART; tmr_sel = `TSEL_HD;
            end
            LO_PC:   tmr_sel = `TSEL_PC;
            HI_TURN: begin
                reg_hi = 1'b1; tmr_sel = `TSEL_TURN;
            end
            HI_SU: begin
                reg_hi = 1'b1; d_oe = 1'b1; data_dir = `DIR_HACIA_CART; tmr_sel = `TSEL_SU;
            end
            HI_WP: begin
                reg_hi = 1'b1; wr_n = 1'b0; d_oe = 1'b1; data_dir = `DIR_HACIA_CART;
                tmr_sel = `TSEL_WP;
            end
            HI_HD: begin
                reg_hi = 1'b1; d_oe = 1'b1; data_dir = `DIR_HACIA_CART; tmr_sel = `TSEL_HD;
            end
            HI_PC: begin
                reg_hi = 1'b1; tmr_sel = `TSEL_PC;
            end
            R_FIN: begin
                reg_hi = 1'b1; tmr_ld = 1'b1; bank_ld = 1'b1; done = 1'b1;
            end
            default: tmr_ld = 1'b1;
        endcase
    end

`ifdef BENCH
    reg [8*16:1] state_name;
    always @(*) begin
        case (state)
            R_IDLE:  state_name = "R_IDLE";
            LO_TURN: state_name = "LO_TURN";
            LO_SU:   state_name = "LO_SU";
            LO_WP:   state_name = "LO_WP";
            LO_HD:   state_name = "LO_HD";
            LO_PC:   state_name = "LO_PC";
            HI_TURN: state_name = "HI_TURN";
            HI_SU:   state_name = "HI_SU";
            HI_WP:   state_name = "HI_WP";
            HI_HD:   state_name = "HI_HD";
            HI_PC:   state_name = "HI_PC";
            R_FIN:   state_name = "R_FIN";
            default: state_name = "INVALIDO";
        endcase
    end
`endif

endmodule
