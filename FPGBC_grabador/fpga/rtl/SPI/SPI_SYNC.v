module SPI_SYNC (
    input wire             clk,
    input wire             sclk,
    input wire             mosi,
    input wire             cs_n,
    output wire            rise,
    output wire            fall,
    output wire            mosi_sync,
    output wire            selected
);

    // Sincronización: SCLK no se utiliza como reloj de registros.
    reg [2:0] sclk_s = 0;
    reg [1:0] mosi_s = 0, cs_s = 2'b11;

    always @(posedge clk) begin
        sclk_s <= {sclk_s[1:0], sclk};
        mosi_s <= {mosi_s[0], mosi};
        cs_s   <= {cs_s[0], cs_n};
    end

    assign rise      = sclk_s[2:1] == 2'b01;
    assign fall      = sclk_s[2:1] == 2'b10;
    assign mosi_sync = mosi_s[1];
    assign selected  = ~cs_s[1];

endmodule
