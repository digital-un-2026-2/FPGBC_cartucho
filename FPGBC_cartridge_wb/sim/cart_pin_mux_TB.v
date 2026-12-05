`timescale 1ns/1ps
// Testbench de cart_pin_mux: reset, arranque, Flash (A14 = ventana),
// ROMB y FRAM.

`include "cart_defs.vh"

module cart_pin_mux_TB;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         rst = 1'b1, init = 1'b1;
    reg  [1:0]  owner = `OWN_FLASH;
    reg         rom_win = 1'b0, flash_re = 1'b0;
    reg  [15:0] flash_cart_addr = 16'h1234;
    reg  [15:0] romb_addr = 16'h2000;
    reg         romb_wr_n = 1'b0, romb_d_oe = 1'b1, romb_dir = 1'b0;
    reg  [15:0] fram_addr = 16'hA5A4;
    reg         fram_wr_n = 1'b1, fram_rd_n = 1'b0, fram_cs_n = 1'b0;
    reg         fram_cmd_oe = 1'b1, fram_data_dir = 1'b1;
    wire [15:0] cart_addr;
    wire        cart_wr_n, cart_rd_n, cart_cs_n, cart_ctrl_oe, cart_data_dir;
    wire        romb_d_oe_pin, cart_clk;

    cart_pin_mux dut (
        .rst (rst), .init (init), .owner (owner),
        .rom_win (rom_win), .flash_cart_addr (flash_cart_addr), .flash_re (flash_re),
        .romb_addr (romb_addr), .romb_wr_n (romb_wr_n), .romb_d_oe (romb_d_oe),
        .romb_dir (romb_dir),
        .fram_addr (fram_addr), .fram_wr_n (fram_wr_n), .fram_rd_n (fram_rd_n),
        .fram_cs_n (fram_cs_n), .fram_cmd_oe (fram_cmd_oe), .fram_data_dir (fram_data_dir),
        .cart_addr (cart_addr), .cart_wr_n (cart_wr_n), .cart_rd_n (cart_rd_n),
        .cart_cs_n (cart_cs_n), .cart_ctrl_oe (cart_ctrl_oe), .cart_data_dir (cart_data_dir),
        .romb_d_oe_pin (romb_d_oe_pin), .cart_clk (cart_clk)
    );

    integer errores = 0;
    task revisar;
        input [8*16:1] caso;
        input [15:0]   e_addr;
        input          e_wr, e_rd, e_cs, e_oe, e_dir, e_doe;
        begin
            #1;
            if (cart_addr !== e_addr || cart_wr_n !== e_wr || cart_rd_n !== e_rd ||
                cart_cs_n !== e_cs || cart_ctrl_oe !== e_oe || cart_data_dir !== e_dir ||
                romb_d_oe_pin !== e_doe || cart_clk !== 1'b0) begin
                errores = errores + 1;
                $display("ERROR %0s: addr=%h wr=%b rd=%b cs=%b oe=%b dir=%b doe=%b", caso,
                         cart_addr, cart_wr_n, cart_rd_n, cart_cs_n, cart_ctrl_oe,
                         cart_data_dir, romb_d_oe_pin);
            end
        end
    endtask

    initial begin
        $dumpfile("cart_pin_mux_TB.vcd");
        $dumpvars(0, cart_pin_mux_TB);
        //                      addr     wr rd cs oe dir doe
        @(negedge clk); revisar("reset",   16'hFFFF, 1, 1, 1, 0, 1, 0);
        rst = 1'b0;
        @(negedge clk); revisar("arranque",16'hFFFF, 1, 1, 1, 1, 1, 0);
        owner = `OWN_ROMB;                 // init domina sobre el dueño
        @(negedge clk); revisar("arr+ROMB",16'hFFFF, 1, 1, 1, 1, 1, 0);
        init = 1'b0; owner = `OWN_FLASH;
        @(negedge clk); revisar("flash b0",16'h1234, 1, 1, 1, 1, 1, 0);
        rom_win = 1'b1; flash_re = 1'b1;
        @(negedge clk); revisar("flash b1",16'h5234, 1, 0, 1, 1, 1, 0);
        owner = `OWN_ROMB;
        @(negedge clk); revisar("ROMB",    16'h2000, 0, 1, 1, 1, 0, 1);
        owner = `OWN_FRAM;
        @(negedge clk); revisar("FRAM",    16'hA5A4, 1, 0, 0, 1, 1, 0);
        fram_cmd_oe = 1'b0;
        @(negedge clk); revisar("FRAM rst",16'hA5A4, 1, 0, 0, 0, 1, 0);
        if (errores == 0) $display("RESULTADO cart_pin_mux_TB: PASA");
        else              $display("RESULTADO cart_pin_mux_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
