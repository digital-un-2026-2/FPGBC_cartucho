`timescale 1ns/1ps
// WB SLAVE FSM: esclavo Wishbone (classic) del cartucho (flanco +).
//
// Una sola transacción a la vez. Por cada transacción wb_ack dura
// exactamente un ciclo y wb_dat_o (wb_rdata_reg) ya es válido en ese ciclo.
//
//   Lectura Flash, banco 0         : FLASH_RD -> FLASH_LD -> ACK
//   Lectura Flash, banco 1..511    : si el banco cambió ROMB -> FLASH_RD ...
//   Lectura FRAM                   : FRAM_RREQ -> FRAM_WAIT -> FRAM_LD -> ACK
//   Escritura FRAM                 : FRAM_WREQ -> FRAM_WAIT -> ACK
//   Escritura Flash / sel = 0      : ACK directo (sin tocar el bus)
//
// FRAM_RREQ / FRAM_WREQ duran un ciclo: es el pulso mem_rstrb / mem_wmask que
// espera fram_controller (igual que el FemtoRV). La FSM principal de
// fram_fsm.v lo muestrea en el flanco negativo intermedio y sube mem_*busy
// antes del siguiente flanco positivo.
//
// Tres bloques: registro de estado, estado siguiente y salidas (Moore, con
// valores por defecto). 9 estados -> one-hot (convención de fram_fsm.v).

`include "cart_defs.vh"

module wb_slave_fsm (
    input  wire       clk,
    input  wire       rst,
    // Wishbone
    input  wire       wb_cyc,
    input  wire       wb_stb,
    input  wire       wb_we,
    output reg        wb_ack,
    // decodificador
    input  wire       is_fram,
    input  wire       wr_ignore,
    input  wire       rom_win,
    input  wire       banco_cambia,
    // estado de los bloques
    input  wire       romb_done,
    input  wire       flash_busy,
    input  wire       fram_rbusy,
    input  wire       fram_wbusy,
    // control
    output reg  [1:0] owner,
    output reg        romb_go,
    output reg        flash_rd,
    output reg        fram_rstrb,
    output reg        fram_wr_go,
    output reg        ld_flash,
    output reg        ld_fram
);

    localparam IDLE      = 9'b000000001;
    localparam ROMB      = 9'b000000010;
    localparam FLASH_RD  = 9'b000000100;
    localparam FLASH_LD  = 9'b000001000;
    localparam FRAM_RREQ = 9'b000010000;
    localparam FRAM_WREQ = 9'b000100000;
    localparam FRAM_WAIT = 9'b001000000;
    localparam FRAM_LD   = 9'b010000000;
    localparam ACK       = 9'b100000000;

    reg [8:0] state, next_state;
    reg       op_lectura;     // FRAM_WAIT: la operación en curso es lectura

    // 1) Registro de estado
    always @(posedge clk) begin
        if (rst) begin
            state      <= IDLE;
            op_lectura <= 1'b0;
        end else begin
            state <= next_state;
            if (state == FRAM_RREQ) op_lectura <= 1'b1;
            if (state == FRAM_WREQ) op_lectura <= 1'b0;
        end
    end

    // 2) Estado siguiente
    always @(*) begin
        next_state = state;
        case (state)
            IDLE:
                if (wb_cyc && wb_stb) begin
                    if (wr_ignore)                  next_state = ACK;
                    else if (is_fram)               next_state = wb_we ? FRAM_WREQ : FRAM_RREQ;
                    else if (rom_win && banco_cambia) next_state = ROMB;
                    else                            next_state = FLASH_RD;
                end
            ROMB:      if (romb_done)   next_state = FLASH_RD;
            FLASH_RD:  if (!flash_busy) next_state = FLASH_LD;
            FLASH_LD:                   next_state = ACK;
            FRAM_RREQ:                  next_state = FRAM_WAIT;
            FRAM_WREQ:                  next_state = FRAM_WAIT;
            FRAM_WAIT:
                if (!fram_rbusy && !fram_wbusy)
                    next_state = op_lectura ? FRAM_LD : ACK;
            FRAM_LD:                    next_state = ACK;
            ACK:                        next_state = IDLE;
            default:                    next_state = IDLE;
        endcase
    end

    // 3) Salidas (Moore, valores por defecto = reposo)
    always @(*) begin
        wb_ack     = 1'b0;
        owner      = `OWN_FLASH;
        romb_go    = 1'b0;
        flash_rd   = 1'b0;
        fram_rstrb = 1'b0;
        fram_wr_go = 1'b0;
        ld_flash   = 1'b0;
        ld_fram    = 1'b0;
        case (state)
            ROMB:      begin owner = `OWN_ROMB; romb_go = 1'b1; end
            FLASH_RD:  flash_rd = 1'b1;
            FLASH_LD:  begin flash_rd = 1'b1; ld_flash = 1'b1; end
            FRAM_RREQ: begin owner = `OWN_FRAM; fram_rstrb = 1'b1; end
            FRAM_WREQ: begin owner = `OWN_FRAM; fram_wr_go = 1'b1; end
            FRAM_WAIT: owner = `OWN_FRAM;
            FRAM_LD:   begin owner = `OWN_FRAM; ld_fram = 1'b1; end
            ACK:       wb_ack = 1'b1;
            default: ;
        endcase
    end

`ifdef BENCH
    reg [8*16:1] state_name;
    always @(*) begin
        case (state)
            IDLE:      state_name = "IDLE";
            ROMB:      state_name = "ROMB";
            FLASH_RD:  state_name = "FLASH_RD";
            FLASH_LD:  state_name = "FLASH_LD";
            FRAM_RREQ: state_name = "FRAM_RREQ";
            FRAM_WREQ: state_name = "FRAM_WREQ";
            FRAM_WAIT: state_name = "FRAM_WAIT";
            FRAM_LD:   state_name = "FRAM_LD";
            ACK:       state_name = "ACK";
            default:   state_name = "INVALIDO";
        endcase
    end
`endif

endmodule
