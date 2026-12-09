module PROTOCOL_DATA (
    input wire             clk,
    input wire             selected,
    input wire             rx_valid,
    input wire             first_byte,
    input wire             read_byte,
    input wire             page_byte,
    input wire   [7:0]     signature,
    input wire             read_start,
    input wire   [7:0]     read_response,
    input wire             ACCEPT_PAGE,
    input wire   [7:0]     page_response,
    input wire             LD_BANK,
    input wire             LD_FLASH_STEP,
    input wire             short_modify,
    input wire   [7:0]     short_response,
    output reg   [7:0]     tx_data,
    output reg             start,
    output reg             start_bank,
    output reg             start_flash,
    output reg             start_modify
);

    // Respuesta registrada y solicitudes de exactamente un ciclo de clk.
    initial begin tx_data = 0; start = 0; start_bank = 0; start_flash = 0; start_modify = 0; end
    always @(posedge clk) begin
        start        <= read_start;
        start_bank   <= LD_BANK;
        start_flash  <= LD_FLASH_STEP;
        start_modify <= short_modify || ACCEPT_PAGE;
        if (!selected) tx_data <= 0;
        else if (rx_valid) begin
            if (first_byte) tx_data <= signature;
            else if (read_byte) tx_data <= read_response;
            else if (page_byte) tx_data <= page_response;
            else tx_data <= short_response;
        end
    end

endmodule
