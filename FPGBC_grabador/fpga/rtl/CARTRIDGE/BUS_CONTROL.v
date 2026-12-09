module BUS_CONTROL (
    input wire             clk,
    input wire             timer_zero,
    input wire             begin_read,
    input wire             begin_bank,
    input wire             begin_flash,
    input wire             begin_modify,
    input wire             next_read,
    input wire             finish_read,
    input wire             next_sequence,
    input wire             next_bank,
    input wire             finish_write,
    input wire             begin_poll,
    input wire             poll_success,
    input wire             poll_fail,
    input wire             poll_retry,
    output wire            idle,
    output wire            read_end,
    output wire            write_end,
    output wire            return_end,
    output wire            status_eval,
    output wire            LD_TIMER,
    output wire            DEC_TIMER,
    output wire            LD_SEQUENCE,
    output wire            INC_ADDRESS,
    output wire            RD_LOW,
    output wire            RD_HIGH,
    output wire            WR_LOW,
    output wire            WR_HIGH,
    output wire            DIR_WRITE,
    output wire            DIR_READ,
    output wire            DRIVE_ON,
    output wire            DRIVE_OFF,
    output wire            CAPTURE_STATUS,
    output wire            sample_valid,
    output wire  [4:0]     timer_value
);

    // FSM de ciclos eléctricos. Las decisiones de operación son entradas.
    localparam S_IDLE = 4'd0, S_R_SETUP = 4'd1, S_R_ACCESS = 4'd2, S_R_HOLD = 4'd3,
               S_TURN = 4'd4, S_W_SETUP = 4'd5, S_W_ACCESS = 4'd6, S_W_HOLD = 4'd7,
               S_RELEASE = 4'd8, S_RETURN = 4'd9, S_FIRST = 4'd10, S_NEXT = 4'd11,
               S_STATUS_SETUP = 4'd12, S_STATUS_ACCESS = 4'd13,
               S_STATUS_HOLD = 4'd14, S_STATUS_EVAL = 4'd15;
    reg [3:0] STATE = S_IDLE;
    reg [3:0] NEXT_STATE;

    // Registro de estado.
    always @(posedge clk) STATE <= NEXT_STATE;

    // Máquina de estados: solo fases físicas y eventos del supervisor.
    always @(*) begin
        NEXT_STATE = STATE;
        case (STATE)
            S_IDLE: begin
                if (begin_modify) NEXT_STATE = S_FIRST;
                else if (begin_flash || begin_bank) NEXT_STATE = S_TURN;
                else if (begin_read) NEXT_STATE = S_R_SETUP;
            end
            S_R_SETUP:      if (timer_zero) NEXT_STATE = S_R_ACCESS;
            S_R_ACCESS:     if (timer_zero) NEXT_STATE = S_R_HOLD;
            S_R_HOLD:       if (finish_read) NEXT_STATE = S_IDLE;
                            else if (next_read) NEXT_STATE = S_R_SETUP;
            S_FIRST:        NEXT_STATE = S_TURN;
            S_NEXT:         NEXT_STATE = S_W_SETUP;
            S_TURN:         if (timer_zero) NEXT_STATE = S_W_SETUP;
            S_W_SETUP:      if (timer_zero) NEXT_STATE = S_W_ACCESS;
            S_W_ACCESS:     if (timer_zero) NEXT_STATE = S_W_HOLD;
            S_W_HOLD:       if (next_sequence) NEXT_STATE = S_NEXT;
                            else if (next_bank) NEXT_STATE = S_W_SETUP;
                            else if (finish_write) NEXT_STATE = S_RELEASE;
            S_RELEASE:      if (timer_zero) NEXT_STATE = S_RETURN;
            S_RETURN:       if (return_end) NEXT_STATE = begin_poll ? S_STATUS_SETUP : S_IDLE;
            S_STATUS_SETUP: if (timer_zero) NEXT_STATE = S_STATUS_ACCESS;
            S_STATUS_ACCESS:if (timer_zero) NEXT_STATE = S_STATUS_HOLD;
            S_STATUS_HOLD:  if (timer_zero) NEXT_STATE = S_STATUS_EVAL;
            S_STATUS_EVAL:  if (poll_success) NEXT_STATE = S_FIRST;
                            else if (poll_fail) NEXT_STATE = S_IDLE;
                            else if (poll_retry) NEXT_STATE = S_STATUS_SETUP;
            default: NEXT_STATE = S_IDLE;
        endcase
    end

    // Eventos hacia el controlador de operaciones.
    assign idle        = STATE == S_IDLE;
    assign read_end    = STATE == S_R_HOLD && timer_zero;
    assign write_end   = STATE == S_W_HOLD && timer_zero;
    assign return_end  = STATE == S_RETURN && timer_zero;
    assign status_eval = STATE == S_STATUS_EVAL;

    // Lógica de salidas: pulsos de carga, captura y control eléctrico.
    // BUS_DATA registra las señales en el mismo flanco que el diseño original.
    assign LD_SEQUENCE = STATE == S_FIRST || STATE == S_NEXT;
    assign INC_ADDRESS = next_read;
    assign RD_LOW  = (STATE == S_R_SETUP || STATE == S_STATUS_SETUP) && timer_zero;
    assign RD_HIGH = (STATE == S_R_ACCESS || STATE == S_STATUS_ACCESS) && timer_zero;
    assign WR_LOW  = STATE == S_W_SETUP && timer_zero;
    assign WR_HIGH = STATE == S_W_ACCESS && timer_zero;
    assign DIR_WRITE = begin_modify || begin_flash || begin_bank || poll_success;
    assign DIR_READ  = STATE == S_RELEASE && timer_zero;
    assign DRIVE_ON  = STATE == S_TURN && timer_zero;
    assign DRIVE_OFF = finish_write;
    assign CAPTURE_STATUS = STATE == S_STATUS_ACCESS && timer_zero;
    assign sample_valid = STATE == S_R_ACCESS && timer_zero;

    // Cargar 1: dos ciclos; cargar 15: dieciséis ciclos, a 40 MHz.
    wire short_wait = begin_read || next_read || RD_HIGH || begin_poll || poll_retry;
    wire long_wait = begin_bank || begin_flash || LD_SEQUENCE || RD_LOW || DRIVE_ON ||
                     WR_LOW || WR_HIGH || next_bank || finish_write || DIR_READ;
    assign LD_TIMER = short_wait || long_wait;
    assign timer_value = short_wait ? 5'd1 : 5'd15;
    assign DEC_TIMER = !timer_zero && (STATE == S_R_SETUP || STATE == S_R_ACCESS ||
        STATE == S_R_HOLD || STATE == S_TURN || STATE == S_W_SETUP || STATE == S_W_ACCESS ||
        STATE == S_W_HOLD || STATE == S_RELEASE || STATE == S_RETURN ||
        STATE == S_STATUS_SETUP || STATE == S_STATUS_ACCESS || STATE == S_STATUS_HOLD);

endmodule
