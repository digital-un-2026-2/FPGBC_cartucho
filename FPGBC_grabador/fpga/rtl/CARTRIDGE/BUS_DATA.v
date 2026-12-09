module BUS_DATA (
    input wire             clk,
    input wire   [15:0]    address,
    input wire   [8:0]     bank,
    input wire             begin_read,
    input wire             begin_bank,
    input wire             begin_flash,
    input wire             next_bank,
    input wire             begin_poll,
    input wire             LD_SEQUENCE,
    input wire             INC_ADDRESS,
    input wire             RD_LOW,
    input wire             RD_HIGH,
    input wire             WR_LOW,
    input wire             WR_HIGH,
    input wire             DIR_WRITE,
    input wire             DIR_READ,
    input wire             DRIVE_ON,
    input wire             DRIVE_OFF,
    input wire   [15:0]    seq_address,
    input wire   [7:0]     seq_data,
    input wire   [15:0]    flash_address,
    input wire   [7:0]     flash_value,
    input wire   [8:0]     pending_bank,
    input wire   [15:0]    target_address,
    output reg   [15:0]    cart_addr,
    output reg             cart_rd_n,
    output reg             cart_wr_n,
    output reg             cart_data_dir,
    output reg             drive_data,
    output reg   [7:0]     write_data,
    output wire            cart_ctrl_oe
);

    // Registros físicos: una sola autoridad sobre los pines del cartucho.
    initial begin
        cart_addr = 0; cart_rd_n = 1; cart_wr_n = 1;
        cart_data_dir = 1; drive_data = 0; write_data = 0;
    end
    reg [2:0] startup = 0;
    always @(posedge clk) if (!startup[2]) startup <= startup + 1'b1;
    assign cart_ctrl_oe = startup[2];

    always @(posedge clk) begin
        if (begin_read) cart_addr <= address;
        else if (begin_bank) begin cart_addr <= 16'h2000; write_data <= bank[7:0]; end
        else if (begin_flash) begin cart_addr <= flash_address; write_data <= flash_value; end
        else if (next_bank) begin cart_addr <= 16'h3000; write_data <= {7'b0,pending_bank[8]}; end
        else if (LD_SEQUENCE) begin cart_addr <= seq_address; write_data <= seq_data; end
        else if (INC_ADDRESS) cart_addr <= cart_addr + 1'b1;
        else if (begin_poll) cart_addr <= target_address + 16'd31;

        if (RD_LOW)  cart_rd_n <= 0;
        if (RD_HIGH) cart_rd_n <= 1;
        if (WR_LOW)  cart_wr_n <= 0;
        if (WR_HIGH) cart_wr_n <= 1;
        if (DIR_WRITE) cart_data_dir <= 0;
        if (DIR_READ)  cart_data_dir <= 1;
        if (DRIVE_ON)  drive_data <= 1;
        if (DRIVE_OFF) drive_data <= 0;
    end

endmodule
