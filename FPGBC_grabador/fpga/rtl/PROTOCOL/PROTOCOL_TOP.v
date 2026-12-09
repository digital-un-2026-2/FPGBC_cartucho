module PROTOCOL_TOP (
    input wire             clk,
    input wire             selected,
    input wire             rx_valid,
    input wire   [7:0]     rx_data,
    input wire   [7:0]     read_data,
    input wire             busy,
    input wire             ready,
    input wire             bank_valid,
    input wire   [8:0]     selected_bank,
    input wire   [2:0]     buffer_error,
    input wire             cart_ctrl_oe,
    input wire             modify_pending,
    input wire             mapper_locked,
    input wire             flash_done,
    input wire   [15:0]    saved_address,
    input wire   [12:0]    saved_count,
    output wire  [7:0]     tx_data,
    output wire            start,
    output wire            start_bank,
    output wire            start_flash,
    output wire            start_modify,
    output wire  [15:0]    address,
    output wire  [12:0]    count,
    output wire  [8:0]     bank,
    output wire  [3:0]     flash_step,
    output wire  [1:0]     modify_kind,
    output wire  [15:0]    modify_address,
    output wire  [255:0]   page_payload,
    output wire  [11:0]    read_index
);

    wire [3:0] pos;
    wire [7:0] op;
    wire [7:0] snapshot;
    wire read_byte;
    wire page_byte;
    wire short_byte;
    wire first_byte;
    wire [7:0] signature;
    wire LD_ADDR_H;
    wire LD_ADDR_L;
    wire LD_COUNT_H;
    wire LD_COUNT;
    wire LD_REMAINING;
    wire CLR_INDEX;
    wire ADVANCE_READ;
    wire read_start;
    wire [7:0] read_response;
    wire [15:0] requested_count;
    wire [12:0] remaining;
    wire INC_PAGE_POS;
    wire UPDATE_CRC;
    wire LD_PAGE_BANK_H;
    wire LD_PAGE_BANK_L;
    wire LD_PAGE_ADDR_H;
    wire LD_PAGE_ADDR_L;
    wire LD_CRC_H;
    wire SH_PAGE;
    wire ACCEPT_PAGE;
    wire [7:0] page_response;
    wire [5:0] page_pos;
    wire [15:0] page_bank;
    wire [15:0] page_address;
    wire [15:0] page_crc;
    wire [7:0] page_crc_hi;
    wire page_accepted;
    wire LD_KIND;
    wire LD_MOD_ADDR_H;
    wire LD_MOD_ADDR_L;
    wire LD_FLASH_STEP;
    wire LD_BANK_H;
    wire LD_BANK;
    wire short_modify;
    wire [7:0] short_response;
    wire [7:0] kind_full;
    wire [7:0] bank_hi;

    PROTOCOL_CONTROL control (
        .clk        (clk),
        .selected   (selected),
        .rx_valid   (rx_valid),
        .rx_data    (rx_data),
        .busy       (busy),
        .bank_valid (bank_valid),
        .pos        (pos),
        .op         (op),
        .snapshot   (snapshot),
        .read_byte  (read_byte),
        .page_byte  (page_byte),
        .short_byte (short_byte),
        .first_byte (first_byte),
        .signature  (signature)
    );

    PROTOCOL_READ_CONTROL read_control (
        .clk             (clk),
        .selected        (selected),
        .read_byte       (read_byte),
        .pos             (pos),
        .rx_data         (rx_data),
        .address         (address),
        .requested_count (requested_count),
        .remaining       (remaining),
        .read_data       (read_data),
        .busy            (busy),
        .ready           (ready),
        .buffer_error    (buffer_error),
        .cart_ctrl_oe    (cart_ctrl_oe),
        .bank_valid      (bank_valid),
        .saved_address   (saved_address),
        .saved_count     (saved_count),
        .LD_ADDR_H       (LD_ADDR_H),
        .LD_ADDR_L       (LD_ADDR_L),
        .LD_COUNT_H      (LD_COUNT_H),
        .LD_COUNT        (LD_COUNT),
        .LD_REMAINING    (LD_REMAINING),
        .CLR_INDEX       (CLR_INDEX),
        .ADVANCE_READ    (ADVANCE_READ),
        .read_start      (read_start),
        .read_response   (read_response)
    );

    PROTOCOL_READ_DATA read_datapath (
        .clk             (clk),
        .selected        (selected),
        .rx_data         (rx_data),
        .saved_count     (saved_count),
        .LD_ADDR_H       (LD_ADDR_H),
        .LD_ADDR_L       (LD_ADDR_L),
        .LD_COUNT_H      (LD_COUNT_H),
        .LD_COUNT        (LD_COUNT),
        .LD_REMAINING    (LD_REMAINING),
        .CLR_INDEX       (CLR_INDEX),
        .ADVANCE_READ    (ADVANCE_READ),
        .address         (address),
        .count           (count),
        .read_index      (read_index),
        .requested_count (requested_count),
        .remaining       (remaining)
    );

    PROTOCOL_PAGE_CONTROL page_control (
        .page_byte      (page_byte),
        .page_pos       (page_pos),
        .page_bank      (page_bank),
        .page_address   (page_address),
        .page_crc       (page_crc),
        .page_crc_hi    (page_crc_hi),
        .page_accepted  (page_accepted),
        .rx_data        (rx_data),
        .busy           (busy),
        .modify_pending (modify_pending),
        .buffer_error   (buffer_error),
        .cart_ctrl_oe   (cart_ctrl_oe),
        .bank_valid     (bank_valid),
        .selected_bank  (selected_bank),
        .INC_PAGE_POS   (INC_PAGE_POS),
        .UPDATE_CRC     (UPDATE_CRC),
        .LD_PAGE_BANK_H (LD_PAGE_BANK_H),
        .LD_PAGE_BANK_L (LD_PAGE_BANK_L),
        .LD_PAGE_ADDR_H (LD_PAGE_ADDR_H),
        .LD_PAGE_ADDR_L (LD_PAGE_ADDR_L),
        .LD_CRC_H       (LD_CRC_H),
        .SH_PAGE        (SH_PAGE),
        .ACCEPT_PAGE    (ACCEPT_PAGE),
        .page_response  (page_response)
    );

    PROTOCOL_PAGE_DATA page_datapath (
        .clk            (clk),
        .selected       (selected),
        .rx_data        (rx_data),
        .INC_PAGE_POS   (INC_PAGE_POS),
        .UPDATE_CRC     (UPDATE_CRC),
        .LD_PAGE_BANK_H (LD_PAGE_BANK_H),
        .LD_PAGE_BANK_L (LD_PAGE_BANK_L),
        .LD_PAGE_ADDR_H (LD_PAGE_ADDR_H),
        .LD_PAGE_ADDR_L (LD_PAGE_ADDR_L),
        .LD_CRC_H       (LD_CRC_H),
        .SH_PAGE        (SH_PAGE),
        .ACCEPT_PAGE    (ACCEPT_PAGE),
        .page_pos       (page_pos),
        .page_bank      (page_bank),
        .page_address   (page_address),
        .page_crc       (page_crc),
        .page_crc_hi    (page_crc_hi),
        .page_accepted  (page_accepted),
        .page_payload   (page_payload)
    );

    PROTOCOL_SHORT_CONTROL short_control (
        .short_byte     (short_byte),
        .pos            (pos),
        .op             (op),
        .snapshot       (snapshot),
        .rx_data        (rx_data),
        .bank_hi        (bank_hi),
        .kind_full      (kind_full),
        .modify_address (modify_address),
        .flash_step     (flash_step),
        .busy           (busy),
        .bank_valid     (bank_valid),
        .selected_bank  (selected_bank),
        .buffer_error   (buffer_error),
        .cart_ctrl_oe   (cart_ctrl_oe),
        .modify_pending (modify_pending),
        .mapper_locked  (mapper_locked),
        .flash_done     (flash_done),
        .LD_KIND        (LD_KIND),
        .LD_MOD_ADDR_H  (LD_MOD_ADDR_H),
        .LD_MOD_ADDR_L  (LD_MOD_ADDR_L),
        .LD_FLASH_STEP  (LD_FLASH_STEP),
        .LD_BANK_H      (LD_BANK_H),
        .LD_BANK        (LD_BANK),
        .short_modify   (short_modify),
        .short_response (short_response)
    );

    PROTOCOL_SHORT_DATA short_datapath (
        .clk            (clk),
        .rx_data        (rx_data),
        .ACCEPT_PAGE    (ACCEPT_PAGE),
        .page_address   (page_address),
        .LD_KIND        (LD_KIND),
        .LD_MOD_ADDR_H  (LD_MOD_ADDR_H),
        .LD_MOD_ADDR_L  (LD_MOD_ADDR_L),
        .LD_FLASH_STEP  (LD_FLASH_STEP),
        .LD_BANK_H      (LD_BANK_H),
        .LD_BANK        (LD_BANK),
        .kind_full      (kind_full),
        .modify_kind    (modify_kind),
        .modify_address (modify_address),
        .flash_step     (flash_step),
        .bank_hi        (bank_hi),
        .bank           (bank)
    );

    PROTOCOL_DATA response (
        .clk            (clk),
        .selected       (selected),
        .rx_valid       (rx_valid),
        .first_byte     (first_byte),
        .read_byte      (read_byte),
        .page_byte      (page_byte),
        .signature      (signature),
        .read_start     (read_start),
        .read_response  (read_response),
        .ACCEPT_PAGE    (ACCEPT_PAGE),
        .page_response  (page_response),
        .LD_BANK        (LD_BANK),
        .LD_FLASH_STEP  (LD_FLASH_STEP),
        .short_modify   (short_modify),
        .short_response (short_response),
        .tx_data        (tx_data),
        .start          (start),
        .start_bank     (start_bank),
        .start_flash    (start_flash),
        .start_modify   (start_modify)
    );

endmodule
