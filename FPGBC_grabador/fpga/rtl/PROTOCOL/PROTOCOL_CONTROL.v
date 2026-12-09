module PROTOCOL_CONTROL (
    input wire             clk,
    input wire             selected,
    input wire             rx_valid,
    input wire   [7:0]     rx_data,
    input wire             busy,
    input wire             bank_valid,
    output reg   [3:0]     pos,
    output reg   [7:0]     op,
    output reg   [7:0]     snapshot,
    output wire            read_byte,
    output wire            page_byte,
    output wire            short_byte,
    output wire            first_byte,
    output wire  [7:0]     signature
);

    // Recepción de cabecera y selección del controlador de comando.
    initial begin pos = 0; op = 0; snapshot = 0; end
    assign first_byte = selected && rx_valid && pos == 0;
    assign read_byte  = selected && rx_valid && pos != 0 && op == 8'h54;
    assign page_byte  = selected && rx_valid && pos != 0 && op == 8'h59;
    assign short_byte = selected && rx_valid && pos != 0 && op != 8'h54 && op != 8'h59;
    assign signature = (rx_data == 8'h54 || rx_data == 8'h42 || rx_data == 8'h53 ||
        rx_data == 8'h49 || rx_data == 8'h4A || rx_data == 8'h57 || rx_data == 8'h58 ||
        rx_data == 8'h59 || rx_data == 8'h5A) ? 8'hC9 : 8'h00;

    always @(posedge clk) begin
        if (!selected) begin pos <= 0; op <= 0; snapshot <= 0; end
        else if (rx_valid) begin
            if (pos != 15) pos <= pos + 1'b1;
            if (pos == 0) begin
                op <= rx_data;
                snapshot <= busy ? 8'h01 : bank_valid ? 8'hA5 : 8'h00;
            end
        end
    end

endmodule
