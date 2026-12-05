`timescale 1ns/1ps

// SoC de prueba en placa SIN LiteX: la calculadora del profesor
// (cart_flash/test/SOC.v) con el cartucho detrás del controlador unificado
// cart_ctrl_wb por Wishbone. Mismos pines y periféricos que SOC.v.
//
// Mapa (mem_addr):
//   0x00000000 - 0x00000FFF  Flash banco 0 (programa de la calculadora)
//   0x00001000 - 0x00002FFF  BRAM (pila / datos; el binario usa SP = 0x2000)
//   0x00400000 / 41 / 44 / 46  UART, raíz, bin->BCD, BCD->bin
//   0x01000000 - 0x017FFFFF  Flash completa, 8 MB (los 512 bancos)
//   0x01800000 - 0x0181FFFF  FRAM, 128 KB
// Las dos ventanas del cartucho van al mismo esclavo: wb_adr = mem_addr[23:0].

module SOC_wb (
    input  wire        clk,
    input  wire        resetn,
    input  wire        RXD,
    output wire        TXD,
    output wire        link_oe,
    inout  wire [7:0]  cart_data,
    output wire [15:0] cart_addr,
    output wire        cart_clk,
    output wire        cart_wr_n,
    output wire        cart_rd_n,
    output wire        cart_cs_n,
    output wire        cart_ctrl_oe,
    output wire        cart_data_dir
);
    wire [31:0] mem_addr, mem_wdata;
    reg  [31:0] mem_rdata;
    wire [3:0]  mem_wmask;
    wire        mem_rstrb;
    wire        wr = |mem_wmask;

    wire cart_sel    = (mem_addr < 32'h00001000) || (mem_addr[31:24] == 8'h01);
    wire ram_sel     = mem_addr >= 32'h00001000 && mem_addr < 32'h00003000;
    wire uart_sel    = mem_addr[31:16] == 16'h0040;
    wire sqrt_sel    = mem_addr[31:16] == 16'h0041;
    wire bin2bcd_sel = mem_addr[31:16] == 16'h0044;
    wire bcd2bin_sel = mem_addr[31:16] == 16'h0046;
    wire [31:0] ram_addr = mem_addr - 32'h00001000;

    wire [31:0] cart_dout, ram_dout, uart_dout;
    wire [31:0] sqrt_dout, bin2bcd_dout, bcd2bin_dout;
    wire        cart_rbusy;

    assign link_oe = 1'b1;

    FemtoRV32 #(.RESET_ADDR(32'h00000000)) CPU (
        .clk (clk), .reset (resetn),
        .mem_addr (mem_addr), .mem_rdata (mem_rdata),
        .mem_rstrb (mem_rstrb), .mem_wdata (mem_wdata), .mem_wmask (mem_wmask),
        .mem_rbusy (cart_rbusy), .mem_wbusy (cart_rbusy),
        .interrupt_request (1'b0)
    );

    bram RAM (
        .clk (clk), .mem_addr (ram_addr), .mem_rdata (ram_dout),
        .mem_rstrb (ram_sel && mem_rstrb),
        .mem_wdata (mem_wdata), .mem_wmask ({4{ram_sel}} & mem_wmask)
    );

    // ---------------- Cartucho por Wishbone ----------------
    wire        wb_cyc, wb_stb, wb_we, wb_ack;
    wire [3:0]  wb_sel;
    wire [31:0] wb_adr, wb_dat_w, wb_dat_r;

    femtorv_wb_bridge bridge (
        .clk (clk), .rst (!resetn), .sel_i (cart_sel),
        .mem_addr (mem_addr), .mem_wdata (mem_wdata), .mem_wmask (mem_wmask),
        .mem_rstrb (mem_rstrb), .mem_rdata (cart_dout), .mem_busy (cart_rbusy),
        .wb_cyc (wb_cyc), .wb_stb (wb_stb), .wb_we (wb_we), .wb_sel (wb_sel),
        .wb_adr (wb_adr), .wb_dat_w (wb_dat_w), .wb_ack (wb_ack), .wb_dat_r (wb_dat_r)
    );

    cart_ctrl_wb cart (
        .clk (clk), .rst (!resetn),
        .wb_cyc_i (wb_cyc), .wb_stb_i (wb_stb), .wb_we_i (wb_we), .wb_sel_i (wb_sel),
        .wb_adr_i (wb_adr[23:0]), .wb_dat_i (wb_dat_w),
        .wb_ack_o (wb_ack), .wb_dat_o (wb_dat_r),
        .cart_addr (cart_addr), .cart_data (cart_data), .cart_clk (cart_clk),
        .cart_wr_n (cart_wr_n), .cart_rd_n (cart_rd_n), .cart_cs_n (cart_cs_n),
        .cart_ctrl_oe (cart_ctrl_oe), .cart_data_dir (cart_data_dir)
    );

    // ---------------- Periféricos (igual que SOC.v) ----------------
    peripheral_uart #(.clk_freq(40_000_000), .baud(57_600)) per_uart (
        .clk(clk), .rst(!resetn), .d_in(mem_wdata), .cs(uart_sel),
        .addr(mem_addr[4:0]), .rd(mem_rstrb), .wr(wr), .d_out(uart_dout),
        .uart_tx(TXD), .uart_rx(RXD), .ledout()
    );

    peripheral_sqrt per_sqrt (
        .clk(clk), .reset(!resetn), .d_in(mem_wdata[15:0]), .cs(sqrt_sel),
        .addr(mem_addr[4:0]), .rd(mem_rstrb), .wr(wr), .d_out(sqrt_dout)
    );

    peripheral_bin2bcd bin2bcd0 (
        .clk(clk), .reset(!resetn), .d_in(mem_wdata[15:0]), .cs(bin2bcd_sel),
        .addr(mem_addr[4:0]), .rd(mem_rstrb), .wr(wr), .d_out(bin2bcd_dout)
    );

    peripheral_bcd2bin bcd2bin0 (
        .clk(clk), .reset(!resetn), .d_in(mem_wdata[19:0]), .cs(bcd2bin_sel),
        .addr(mem_addr[4:0]), .rd(mem_rstrb), .wr(wr), .d_out(bcd2bin_dout)
    );

    always @* begin
        mem_rdata = 0;
        if (cart_sel) mem_rdata = cart_dout;
        else if (ram_sel) mem_rdata = ram_dout;
        else if (uart_sel) mem_rdata = uart_dout;
        else if (sqrt_sel) mem_rdata = sqrt_dout;
        else if (bin2bcd_sel) mem_rdata = bin2bcd_dout;
        else if (bcd2bin_sel) mem_rdata = bcd2bin_dout;
    end
endmodule
