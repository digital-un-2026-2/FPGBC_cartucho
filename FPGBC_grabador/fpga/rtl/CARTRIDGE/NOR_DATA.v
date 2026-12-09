module NOR_DATA (
    input wire             clk,
    input wire   [1:0]     modify_kind,
    input wire   [15:0]    modify_address,
    input wire   [255:0]   modify_page,
    input wire             begin_modify,
    input wire             next_sequence,
    input wire             shift_page,
    input wire             poll_success,
    output reg   [1:0]     active_kind,
    output reg   [5:0]     modify_step,
    output reg   [255:0]   active_page,
    output reg   [15:0]    target_address,
    output reg   [7:0]     last_data
);

    // Parámetros de la secuencia NOR. Se conservan mientras se ejecuta.
    initial begin active_kind = 0; modify_step = 0; active_page = 0;
        target_address = 0; last_data = 0; end
    always @(posedge clk) begin
        if (begin_modify) begin
            active_kind <= modify_kind;
            modify_step <= 0;
            active_page <= modify_page;
            target_address <= modify_address;
            last_data <= modify_page[7:0];
        end
        if (next_sequence) modify_step <= modify_step + 1'b1;
        if (shift_page) active_page <= {active_page[247:0],8'b0};
        if (poll_success) begin active_kind <= 2; modify_step <= 0; end
    end

endmodule
