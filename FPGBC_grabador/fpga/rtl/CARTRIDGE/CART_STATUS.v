module CART_STATUS (
    input wire             clk,
    input wire             clear_result,
    input wire             close_erase,
    input wire             begin_modify,
    input wire             begin_flash,
    input wire             begin_bank,
    input wire             begin_read,
    input wire             finish_read,
    input wire             begin_poll,
    input wire             finish_sequence,
    input wire             finish_flash,
    input wire             finish_bank,
    input wire             poll_fail,
    input wire   [1:0]     active_kind,
    output reg             busy,
    output reg             ready,
    output reg             flash_done,
    output reg             modify_pending,
    output reg             mapper_locked
);

    // Estado de las operaciones, independiente de la temporización física.
    initial begin busy = 0; ready = 0; flash_done = 0; modify_pending = 0; mapper_locked = 0; end
    always @(posedge clk) begin
        if (clear_result || begin_flash || begin_bank || begin_read) ready <= 0;
        if (clear_result || begin_flash || begin_bank) flash_done <= 0;
        if (close_erase) modify_pending <= 0;
        if (begin_modify || begin_flash || begin_bank || begin_read) busy <= 1;
        if (finish_read) ready <= 1;
        if (begin_poll) begin modify_pending <= 1; mapper_locked <= 1; end
        if (finish_sequence) begin modify_pending <= active_kind != 2; mapper_locked <= 0; end
        if (finish_flash) flash_done <= 1;
        if (finish_read || finish_sequence || finish_flash || finish_bank || poll_fail) busy <= 0;
    end

endmodule
