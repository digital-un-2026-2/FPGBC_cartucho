module SPI_SHIFT_REG (
    input wire             clk,
    input wire             CLR,
    input wire             SH_RX,
    input wire             LD_TX,
    input wire             SH_TX,
    input wire             mosi_sync,
    input wire   [7:0]     tx_data,
    input wire             selected,
    output wire  [7:0]     rx_data,
    output wire            miso
);

    reg [7:0] rx_sh = 0, sal_sh = 0;

    assign rx_data = {rx_sh[6:0], mosi_sync};
    assign miso    = selected ? sal_sh[7] : 1'b0;

    always @(posedge clk) begin
        if (CLR) begin
            rx_sh  <= 0;
            sal_sh <= 0;
        end else begin
            if (SH_RX) rx_sh <= rx_data;
            if (LD_TX)      sal_sh <= tx_data;
            else if (SH_TX) sal_sh <= {sal_sh[6:0], 1'b0};
        end
    end

endmodule
