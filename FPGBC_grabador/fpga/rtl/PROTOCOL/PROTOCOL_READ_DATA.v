module PROTOCOL_READ_DATA (
    input wire             clk,
    input wire             selected,
    input wire   [7:0]     rx_data,
    input wire   [12:0]    saved_count,
    input wire             LD_ADDR_H,
    input wire             LD_ADDR_L,
    input wire             LD_COUNT_H,
    input wire             LD_COUNT,
    input wire             LD_REMAINING,
    input wire             CLR_INDEX,
    input wire             ADVANCE_READ,
    output reg   [15:0]    address,
    output reg   [12:0]    count,
    output reg   [11:0]    read_index,
    output wire  [15:0]    requested_count,
    output reg   [12:0]    remaining
);

    reg [7:0] count_hi = 0;
    initial begin address = 0; count = 0; read_index = 0; remaining = 0; end
    assign requested_count = {count_hi,rx_data};

    always @(posedge clk) begin
        if (LD_ADDR_H) address[15:8] <= rx_data;
        if (LD_ADDR_L) address[7:0] <= rx_data;
        if (LD_COUNT_H) count_hi <= rx_data;
        if (LD_COUNT) count <= requested_count[12:0];
        if (!selected) begin read_index <= 0; remaining <= 0; end
        else begin
            if (LD_REMAINING) remaining <= saved_count;
            if (CLR_INDEX) read_index <= 0;
            if (ADVANCE_READ) begin
                read_index <= read_index + 1'b1;
                remaining <= remaining - 1'b1;
            end
        end
    end

endmodule
