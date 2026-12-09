module NOR_POLLING #(parameter [17:0] POLL_LIMIT = 18'd180000) (
    input wire             clk,
    input wire   [7:0]     cart_data_in,
    input wire             begin_poll,
    input wire             poll_retry,
    input wire             poll_fail,
    input wire             CAPTURE_STATUS,
    input wire   [7:0]     last_data,
    output wire            poll_match,
    output wire            poll_timeout,
    output reg   [2:0]     poll_fault,
    output reg   [2:0]     buffer_error
);

    // Polling de programación: captura, contador y evaluación DQ7/DQ5/DQ1.
    reg [7:0] poll_data = 0;
    reg [17:0] poll_count = 0;
    initial begin poll_fault = 0; buffer_error = 0; end

    assign poll_match = poll_data[7] == last_data[7];
    assign poll_timeout = poll_count == POLL_LIMIT;

    always @(posedge clk) begin
        if (CAPTURE_STATUS) poll_data <= cart_data_in;
        if (begin_poll) begin poll_count <= 0; poll_fault <= 0; end
        else if (poll_retry) begin
            if (poll_data[5])      poll_fault <= 1;
            else if (poll_data[1]) poll_fault <= 2;
            poll_count <= poll_count + 1'b1;
        end
        if (poll_fail) buffer_error <= poll_fault != 0 ? poll_fault : 3'd3;
    end

endmodule
