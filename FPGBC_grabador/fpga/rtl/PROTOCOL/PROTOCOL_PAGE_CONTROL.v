module PROTOCOL_PAGE_CONTROL (
    input wire             page_byte,
    input wire   [5:0]     page_pos,
    input wire   [15:0]    page_bank,
    input wire   [15:0]    page_address,
    input wire   [15:0]    page_crc,
    input wire   [7:0]     page_crc_hi,
    input wire             page_accepted,
    input wire   [7:0]     rx_data,
    input wire             busy,
    input wire             modify_pending,
    input wire   [2:0]     buffer_error,
    input wire             cart_ctrl_oe,
    input wire             bank_valid,
    input wire   [8:0]     selected_bank,
    output wire            INC_PAGE_POS,
    output wire            UPDATE_CRC,
    output wire            LD_PAGE_BANK_H,
    output wire            LD_PAGE_BANK_L,
    output wire            LD_PAGE_ADDR_H,
    output wire            LD_PAGE_ADDR_L,
    output wire            LD_CRC_H,
    output wire            SH_PAGE,
    output wire            ACCEPT_PAGE,
    output reg   [7:0]     page_response
);

    // Comando 59: 4 bytes de argumentos, 32 datos, CRC de 2 bytes y consultas.
    // El contador de posición define la fase, sin añadir otra FSM artificial.
    wire valid_page = !busy && !modify_pending && buffer_error == 0 && cart_ctrl_oe &&
        bank_valid && page_bank == {7'b0,selected_bank} &&
        ((selected_bank == 0 && page_address <= 16'h3FE0) ||
         (selected_bank != 0 && page_address >= 16'h4000 && page_address <= 16'h7FE0)) &&
        page_address[4:0] == 0 && page_crc == {page_crc_hi,rx_data};

    assign INC_PAGE_POS   = page_byte && page_pos < 39;
    assign UPDATE_CRC     = page_byte && page_pos < 36;
    assign LD_PAGE_BANK_H = page_byte && page_pos == 0;
    assign LD_PAGE_BANK_L = page_byte && page_pos == 1;
    assign LD_PAGE_ADDR_H = page_byte && page_pos == 2;
    assign LD_PAGE_ADDR_L = page_byte && page_pos == 3;
    assign SH_PAGE        = page_byte && page_pos >= 4 && page_pos < 36;
    assign LD_CRC_H       = page_byte && page_pos == 36;
    assign ACCEPT_PAGE    = page_byte && page_pos == 37 && valid_page;

    always @(*) begin
        page_response = 0;
        case (page_pos)
            37: page_response = valid_page ? 8'hA5 : 8'hE1;
            38,39: if (page_accepted) page_response = busy ? 8'h01 : buffer_error != 0 ?
                {5'b11100,buffer_error} : modify_pending ? 8'hE4 : 8'hA5;
            default: page_response = 0;
        endcase
    end

endmodule
