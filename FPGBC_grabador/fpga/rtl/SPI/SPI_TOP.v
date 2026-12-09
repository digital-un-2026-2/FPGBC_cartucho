module SPI_TOP (
    input wire             clk,
    input wire             sclk,
    input wire             mosi,
    input wire             cs_n,
    input wire   [7:0]     tx_data,
    output wire            miso,
    output wire            selected,
    output wire            rx_valid,
    output wire  [7:0]     rx_data
);

    wire rise;
    wire fall;
    wire mosi_sync;
    wire CLR;
    wire SH_RX;
    wire LD_TX;
    wire SH_TX;
    wire [2:0] n_bits;

    SPI_SYNC sync (
        .clk       (clk),
        .sclk      (sclk),
        .mosi      (mosi),
        .cs_n      (cs_n),
        .rise      (rise),
        .fall      (fall),
        .mosi_sync (mosi_sync),
        .selected  (selected)
    );
    SPI_CONTROL control (
        .selected (selected),
        .rise     (rise),
        .fall     (fall),
        .n_bits   (n_bits),
        .CLR      (CLR),
        .SH_RX    (SH_RX),
        .LD_TX    (LD_TX),
        .SH_TX    (SH_TX),
        .rx_valid (rx_valid)
    );
    SPI_COUNTER counter (
        .clk    (clk),
        .CLR    (CLR),
        .SH_RX  (SH_RX),
        .n_bits (n_bits)
    );
    SPI_SHIFT_REG shift_reg (
        .clk       (clk),
        .CLR       (CLR),
        .SH_RX     (SH_RX),
        .LD_TX     (LD_TX),
        .SH_TX     (SH_TX),
        .mosi_sync (mosi_sync),
        .tx_data   (tx_data),
        .selected  (selected),
        .rx_data   (rx_data),
        .miso      (miso)
    );

endmodule
