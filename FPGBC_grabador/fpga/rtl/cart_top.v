// TOP estructural del grabador FPGBC.
module cart_top (
    input wire             clk,
    input wire             spi_sclk,
    input wire             spi_mosi,
    input wire             spi_cs_n,
    output wire            spi_miso,
    inout wire   [7:0]     cart_data,
    output wire  [15:0]    cart_addr,
    output wire            cart_clk,
    output wire            cart_wr_n,
    output wire            cart_rd_n,
    output wire            cart_cs_n,
    output wire            cart_ctrl_oe,
    output wire            cart_data_dir
);

    // Polaridades del SOC original. La FPGA conduce el bus únicamente en escritura.
    assign cart_clk = 1'b0;
    assign cart_cs_n = 1'b1;
    assign cart_data = drive_data ? write_data : 8'bz;

    wire selected;
    wire rx_valid;
    wire [7:0] rx_data;
    wire [7:0] tx_data;
    wire start;
    wire start_bank;
    wire start_flash;
    wire start_modify;
    wire [15:0] address;
    wire [12:0] count;
    wire [8:0] bank;
    wire [3:0] flash_step;
    wire [1:0] modify_kind;
    wire [15:0] modify_address;
    wire [255:0] page_payload;
    wire [11:0] read_index;
    wire busy;
    wire ready;
    wire bank_valid;
    wire [8:0] selected_bank;
    wire [2:0] buffer_error;
    wire modify_pending;
    wire mapper_locked;
    wire flash_done;
    wire [15:0] saved_address;
    wire [12:0] saved_count;
    wire drive_data;
    wire [7:0] write_data;
    wire sample_valid;
    wire [11:0] sample_index;
    wire [7:0] read_data;

    SPI_TOP transport (
        .clk      (clk),
        .sclk     (spi_sclk),
        .mosi     (spi_mosi),
        .cs_n     (spi_cs_n),
        .tx_data  (tx_data),
        .miso     (spi_miso),
        .selected (selected),
        .rx_valid (rx_valid),
        .rx_data  (rx_data)
    );

    PROTOCOL_TOP protocol (
        .clk            (clk),
        .selected       (selected),
        .rx_valid       (rx_valid),
        .rx_data        (rx_data),
        .read_data      (read_data),
        .busy           (busy),
        .ready          (ready),
        .bank_valid     (bank_valid),
        .selected_bank  (selected_bank),
        .buffer_error   (buffer_error),
        .cart_ctrl_oe   (cart_ctrl_oe),
        .modify_pending (modify_pending),
        .mapper_locked  (mapper_locked),
        .flash_done     (flash_done),
        .saved_address  (saved_address),
        .saved_count    (saved_count),
        .tx_data        (tx_data),
        .start          (start),
        .start_bank     (start_bank),
        .start_flash    (start_flash),
        .start_modify   (start_modify),
        .address        (address),
        .count          (count),
        .bank           (bank),
        .flash_step     (flash_step),
        .modify_kind    (modify_kind),
        .modify_address (modify_address),
        .page_payload   (page_payload),
        .read_index     (read_index)
    );

    CART_BUS_TOP bus (
        .clk            (clk),
        .start          (start),
        .start_bank     (start_bank),
        .start_flash    (start_flash),
        .cart_data_in   (cart_data),
        .modify_page    (page_payload),
        .flash_step     (flash_step),
        .start_modify   (start_modify),
        .modify_kind    (modify_kind),
        .modify_address (modify_address),
        .address        (address),
        .count          (count),
        .bank           (bank),
        .buffer_error   (buffer_error),
        .modify_pending (modify_pending),
        .mapper_locked  (mapper_locked),
        .flash_done     (flash_done),
        .cart_addr      (cart_addr),
        .cart_rd_n      (cart_rd_n),
        .cart_wr_n      (cart_wr_n),
        .cart_data_dir  (cart_data_dir),
        .drive_data     (drive_data),
        .write_data     (write_data),
        .cart_ctrl_oe   (cart_ctrl_oe),
        .busy           (busy),
        .ready          (ready),
        .bank_valid     (bank_valid),
        .selected_bank  (selected_bank),
        .saved_address  (saved_address),
        .saved_count    (saved_count),
        .sample_valid   (sample_valid),
        .sample_index   (sample_index)
    );

    CART_BUFFER reader (
        .clk          (clk),
        .sample_valid (sample_valid),
        .sample_index (sample_index),
        .read_index   (read_index),
        .cart_data    (cart_data),
        .read_data    (read_data)
    );

endmodule
