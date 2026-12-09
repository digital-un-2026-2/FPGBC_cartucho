module SPI_CONTROL (
    input wire             selected,
    input wire             rise,
    input wire             fall,
    input wire   [2:0]     n_bits,
    output wire            CLR,
    output wire            SH_RX,
    output wire            LD_TX,
    output wire            SH_TX,
    output wire            rx_valid
);

    // Señales de control del SPI modo 0.
    assign CLR      = !selected;
    assign SH_RX    = selected && rise;
    assign LD_TX    = selected && fall && n_bits == 0;
    assign SH_TX    = selected && fall && n_bits != 0;
    assign rx_valid = SH_RX && n_bits == 3'd7;

endmodule
