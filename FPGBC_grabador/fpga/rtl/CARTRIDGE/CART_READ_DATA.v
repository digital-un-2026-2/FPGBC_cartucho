module CART_READ_DATA (
    input wire             clk,
    input wire   [15:0]    address,
    input wire   [12:0]    count,
    input wire             begin_read,
    input wire             next_read,
    output reg   [15:0]    saved_address,
    output reg   [12:0]    saved_count,
    output reg   [11:0]    sample_index,
    output wire            read_last
);

    // Dirección y longitud aceptadas; contador del búfer de lectura.
    initial begin saved_address = 0; saved_count = 0; sample_index = 0; end
    always @(posedge clk) begin
        if (begin_read) begin
            saved_address <= address; saved_count <= count; sample_index <= 0;
        end else if (next_read) sample_index <= sample_index + 1'b1;
    end
    assign read_last = {1'b0,sample_index} + 13'd1 == saved_count;

endmodule
