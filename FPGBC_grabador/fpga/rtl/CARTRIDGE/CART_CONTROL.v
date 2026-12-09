module CART_CONTROL (
    input wire             clk,
    input wire             start,
    input wire             start_bank,
    input wire             start_flash,
    input wire   [3:0]     flash_step,
    input wire             start_modify,
    input wire   [1:0]     modify_kind,
    input wire   [15:0]    modify_address,
    input wire   [15:0]    address,
    input wire   [12:0]    count,
    input wire             cart_ctrl_oe,
    input wire   [2:0]     buffer_error,
    input wire             modify_pending,
    input wire             mapper_locked,
    input wire             bank_valid,
    input wire   [8:0]     selected_bank,
    input wire             idle,
    input wire             read_end,
    input wire             write_end,
    input wire             return_end,
    input wire             status_eval,
    input wire             high_part,
    input wire   [5:0]     modify_step,
    input wire             seq_last,
    input wire             read_last,
    input wire             poll_match,
    input wire             poll_timeout,
    input wire   [2:0]     poll_fault,
    output wire            begin_read,
    output wire            begin_bank,
    output wire            begin_flash,
    output wire            begin_modify,
    output wire            close_erase,
    output wire            clear_result,
    output wire            next_read,
    output wire            finish_read,
    output wire            next_sequence,
    output wire            next_bank,
    output wire            finish_write,
    output wire            begin_poll,
    output wire            finish_sequence,
    output wire            finish_flash,
    output wire            finish_bank,
    output wire            poll_success,
    output wire            poll_fail,
    output wire            poll_retry,
    output wire            shift_page
);

    // Control de operaciones: decide qué ciclo solicitar al bus físico.
    // No genera pulsos RD/WR ni temporiza. Los eventos vienen de BUS_CONTROL.
    wire [16:0] end_addr = {1'b0,address} + {4'b0,count};
    wire erase_valid = (selected_bank == 0 && (modify_address == 0 || modify_address == 16'h2000)) ||
                       (selected_bank > 0 && selected_bank < 4 && (modify_address == 16'h4000 || modify_address == 16'h6000)) ||
                       (selected_bank >= 4 && selected_bank[1:0] == 0 && modify_address == 16'h4000);
    wire page_valid = modify_address[4:0] == 0 &&
                      ((selected_bank == 0 && modify_address <= 16'h3FE0) ||
                       (selected_bank != 0 && modify_address >= 16'h4000 && modify_address <= 16'h7FE0));

    // FSM de alto nivel: una operación puede solicitar múltiples ciclos físicos.
    localparam S_IDLE = 4'd0, S_READ = 4'd1, S_BANK = 4'd2, S_IDENTIFY = 4'd3,
               S_ERASE = 4'd4, S_PROGRAM = 4'd5, S_POLL = 4'd6, S_UNLOCK = 4'd7;
    reg [3:0] STATE = S_IDLE;
    reg [3:0] NEXT_STATE;

    always @(posedge clk) STATE <= NEXT_STATE;

    // Máquina de estados de operaciones. El borrado se cierra desde el host.
    always @(*) begin
        NEXT_STATE = STATE;
        case (STATE)
            S_IDLE: begin
                if (begin_modify) NEXT_STATE = modify_kind == 0 ? S_ERASE : S_PROGRAM;
                else if (begin_flash) NEXT_STATE = S_IDENTIFY;
                else if (begin_bank) NEXT_STATE = S_BANK;
                else if (begin_read) NEXT_STATE = S_READ;
            end
            S_READ:     if (finish_read) NEXT_STATE = S_IDLE;
            S_BANK:     if (finish_bank) NEXT_STATE = S_IDLE;
            S_IDENTIFY: if (finish_flash) NEXT_STATE = S_IDLE;
            S_ERASE:    if (finish_sequence) NEXT_STATE = S_IDLE;
            S_PROGRAM:  if (begin_poll) NEXT_STATE = S_POLL;
            S_POLL:     if (poll_success) NEXT_STATE = S_UNLOCK;
                        else if (poll_fail) NEXT_STATE = S_IDLE;
            S_UNLOCK:   if (finish_sequence) NEXT_STATE = S_IDLE;
            default: NEXT_STATE = S_IDLE;
        endcase
    end

    // Lógica de salidas.
    // Prioridad original: modificación, identificación, banco, lectura.
    assign clear_result = idle && start_modify && cart_ctrl_oe && buffer_error == 0;
    assign close_erase = clear_result && modify_kind == 2 && modify_pending && !mapper_locked;
    assign begin_modify = clear_result && !modify_pending && bank_valid &&
                          ((modify_kind == 0 && erase_valid) || (modify_kind == 3 && page_valid));
    assign begin_flash = idle && !clear_result && start_flash && cart_ctrl_oe && !modify_pending && flash_step <= 7;
    assign begin_bank = idle && !clear_result && !begin_flash && start_bank && cart_ctrl_oe && !modify_pending;
    assign begin_read = idle && !clear_result && !begin_flash && !begin_bank && start && cart_ctrl_oe &&
                        buffer_error == 0 && count != 0 && count <= 4096 &&
                        ((address < 16'h4000 && end_addr <= 17'h04000) ||
                         (bank_valid && address >= 16'h4000 && end_addr <= 17'h08000));

    // Fin de una lectura o escritura física.
    assign next_read = read_end && !read_last;
    assign finish_read = read_end && read_last;
    assign next_sequence = write_end && (STATE == S_ERASE || STATE == S_PROGRAM || STATE == S_UNLOCK) && !seq_last;
    assign shift_page = next_sequence && STATE == S_PROGRAM && modify_step >= 5 && modify_step <= 36;
    assign next_bank = write_end && STATE == S_BANK && !high_part;
    assign finish_write = write_end && !next_sequence && !next_bank;

    // Tras retornar a lectura: polling de página o cierre de operación.
    assign begin_poll = return_end && STATE == S_PROGRAM;
    assign finish_sequence = return_end && (STATE == S_ERASE || STATE == S_UNLOCK);
    assign finish_flash = return_end && STATE == S_IDENTIFY;
    assign finish_bank = return_end && STATE == S_BANK;

    // DQ7 tiene prioridad sobre un fallo detectado en la lectura anterior.
    assign poll_success = status_eval && poll_match;
    assign poll_fail = status_eval && !poll_match && (poll_fault != 0 || poll_timeout);
    assign poll_retry = status_eval && !poll_match && !poll_fail;

endmodule
