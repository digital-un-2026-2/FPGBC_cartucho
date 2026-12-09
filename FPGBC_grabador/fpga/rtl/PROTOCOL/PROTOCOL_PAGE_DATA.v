module PROTOCOL_PAGE_DATA (
    input wire             clk,
    input wire             selected,
    input wire   [7:0]     rx_data,
    input wire             INC_PAGE_POS,
    input wire             UPDATE_CRC,
    input wire             LD_PAGE_BANK_H,
    input wire             LD_PAGE_BANK_L,
    input wire             LD_PAGE_ADDR_H,
    input wire             LD_PAGE_ADDR_L,
    input wire             LD_CRC_H,
    input wire             SH_PAGE,
    input wire             ACCEPT_PAGE,
    output reg   [5:0]     page_pos,
    output reg   [15:0]    page_bank,
    output reg   [15:0]    page_address,
    output reg   [15:0]    page_crc,
    output reg   [7:0]     page_crc_hi,
    output reg             page_accepted,
    output reg   [255:0]   page_payload
);

    // Registros de recepción. El payload no se borra al terminar CS.
    initial begin page_pos = 0; page_bank = 0; page_address = 0; page_crc = 16'hFFFF;
        page_crc_hi = 0; page_accepted = 0; page_payload = 0; end
    wire [15:0] crc_next;
    CRC16 crc_unit (.crc(page_crc), .d(rx_data), .crc_next(crc_next));

    always @(posedge clk) begin
        if (!selected) begin page_pos <= 0; page_crc <= 16'hFFFF; page_accepted <= 0; end
        else begin
            if (INC_PAGE_POS) page_pos <= page_pos + 1'b1;
            if (UPDATE_CRC) page_crc <= crc_next;
            if (LD_PAGE_BANK_H) page_bank[15:8] <= rx_data;
            if (LD_PAGE_BANK_L) page_bank[7:0] <= rx_data;
            if (LD_PAGE_ADDR_H) page_address[15:8] <= rx_data;
            if (LD_PAGE_ADDR_L) page_address[7:0] <= rx_data;
            if (SH_PAGE) page_payload <= {page_payload[247:0],rx_data};
            if (LD_CRC_H) page_crc_hi <= rx_data;
            if (ACCEPT_PAGE) page_accepted <= 1;
        end
    end

endmodule
