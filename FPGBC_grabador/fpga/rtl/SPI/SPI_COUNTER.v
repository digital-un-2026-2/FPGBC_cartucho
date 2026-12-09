module SPI_COUNTER (
    input wire             clk,
    input wire             CLR,
    input wire             SH_RX,
    output reg   [2:0]     n_bits
);

    initial n_bits = 0;

    always @(posedge clk) begin
        if (CLR)        n_bits <= 0;
        else if (SH_RX) n_bits <= n_bits + 1'b1;
    end

endmodule
