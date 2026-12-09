module PROTOCOL_SHORT_DATA (
    input wire             clk,
    input wire   [7:0]     rx_data,
    input wire             ACCEPT_PAGE,
    input wire   [15:0]    page_address,
    input wire             LD_KIND,
    input wire             LD_MOD_ADDR_H,
    input wire             LD_MOD_ADDR_L,
    input wire             LD_FLASH_STEP,
    input wire             LD_BANK_H,
    input wire             LD_BANK,
    output reg   [7:0]     kind_full,
    output wire  [1:0]     modify_kind,
    output reg   [15:0]    modify_address,
    output reg   [3:0]     flash_step,
    output reg   [7:0]     bank_hi,
    output reg   [8:0]     bank
);

    // Argumentos de los comandos cortos y parámetros compartidos por 57/59.
    initial begin kind_full = 0; modify_address = 0; flash_step = 0; bank_hi = 0; bank = 0; end
    assign modify_kind = kind_full[1:0];
    always @(posedge clk) begin
        if (LD_KIND) kind_full <= rx_data;
        if (LD_MOD_ADDR_H) modify_address[15:8] <= rx_data;
        if (LD_MOD_ADDR_L) modify_address[7:0] <= rx_data;
        if (LD_FLASH_STEP) flash_step <= rx_data[3:0];
        if (LD_BANK_H) bank_hi <= rx_data;
        if (LD_BANK) bank <= {bank_hi[0],rx_data};
        if (ACCEPT_PAGE) begin kind_full <= 8'd3; modify_address <= page_address; end
    end

endmodule
