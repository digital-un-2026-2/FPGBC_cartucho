`timescale 1ns/1ps
// Testbench de cart_memory (lector Flash validado, sin modificar).
//
// cart_memory solo maneja A13..A0 (banco 0): aquí se prueba tal como lo usa
// cart_ctrl_wb (cs = rd = nivel hasta que rbusy baja) contra el modelo del
// cartucho con la imagen real de la calculadora en el banco 0.
// Verifica: rbusy cubre la petición desde el primer ciclo, little-endian,
// adr[1:0] ignorados, nunca #WR, y el programa de la calculadora completo
// (0x0000-0x0FFF) más el final del banco.

`include "constantes_tiempo.vh"

`ifndef GB_HEX
`define GB_HEX "none"
`endif

module cart_memory_TB;

    localparam integer MAX_CICLOS = 5000;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         reset = 1'b1;
    reg         req   = 1'b0;
    reg  [13:0] addr  = 14'd0;
    wire [31:0] d_out;
    wire        rbusy, read_enable;
    wire [15:0] cart_addr;
    wire [7:0]  d_fpga, d_cart;
    wire        c_wr_n, c_rd_n, c_cs_n;

    cart_memory #(.WAIT_CYCLES(`FLASH_WAIT_CYCLES)) dut (
        .clk (clk), .reset (reset), .cs (req), .rd (req), .addr (addr),
        .d_out (d_out), .rbusy (rbusy),
        .cart_data (d_fpga), .cart_addr (cart_addr), .read_enable (read_enable)
    );

    // Conexión a pines como en cart_flash/test/SOC.v líneas 41-46
    console_buffers buffers (
        .cmd_oe (!reset), .data_dir (1'b1),
        .wr_n (1'b1), .rd_n (reset || !read_enable), .cs_n (1'b1),
        .c_wr_n (c_wr_n), .c_rd_n (c_rd_n), .c_cs_n (c_cs_n),
        .d_fpga (d_fpga), .d_cart (d_cart)
    );

    cart_model #(.GB_HEX(`GB_HEX)) cart (
        .addr (cart_addr), .wr_n (c_wr_n), .rd_n (c_rd_n), .cs_n (c_cs_n), .d (d_cart)
    );

    integer errores = 0, n_lect = 0;

    task error;
        input [8*80:1] msg;
        begin
            errores = errores + 1;
            $display("[%0t] ERROR: %0s", $realtime, msg);
        end
    endtask

    function [31:0] esperado;
        input [13:0] a;
        reg   [13:0] b;
        begin
            b = {a[13:2], 2'b00};
            esperado = {cart.gb[b + 3], cart.gb[b + 2], cart.gb[b + 1], cart.gb[b]};
        end
    endfunction

    task leer;
        input [13:0] a;
        integer k;
        reg listo;
        begin
            @(posedge clk);
            addr <= a; req <= 1'b1;
            #1;
            if (rbusy !== 1'b1) error("rbusy no cubre la peticion inicial");
            listo = 1'b0;
            for (k = 0; k < MAX_CICLOS && !listo; k = k + 1) begin
                @(posedge clk);
                if (rbusy === 1'b0) listo = 1'b1;
            end
            if (!listo) error("timeout esperando rbusy = 0");
            if (d_out !== esperado(a)) begin
                errores = errores + 1;
                $display("  Flash[%04h] = %08h, esperado %08h", a, d_out, esperado(a));
            end
            req <= 1'b0;
            @(posedge clk);
            n_lect = n_lect + 1;
        end
    endtask

    always @(negedge c_wr_n) if (!reset) error("#WR en bajo: el lector no debe escribir");

    initial begin
        #(200_000_000);
        $display("ERROR: watchdog");
        $fatal(1);
    end

    integer i;
    initial begin
        $timeformat(-9, 1, " ns", 0);
        $dumpfile("cart_memory_TB.vcd");
        $dumpvars(0, cart_memory_TB);

        repeat (4) @(posedge clk);
        reset <= 1'b0;
        repeat (2) @(posedge clk);

        // Primeras palabras de la calculadora: 37 21 00 00 -> 0x00002137
        leer(14'h0000);
        if (d_out !== 32'h00002137) error("little-endian: la primera palabra debe ser 0x00002137");
        leer(14'h0007);                 // adr[1:0] se ignoran -> palabra 0x0004
        leer(14'h3FFC);                 // última palabra del banco 0
        for (i = 0; i < 14'h1000; i = i + 4)
            leer(i[13:0]);              // programa completo de la calculadora

        repeat (5) @(posedge clk);
        $display("Lecturas: %0d", n_lect);
        if (errores == 0) begin
            $display("RESULTADO cart_memory_TB: PASA");
            $finish;
        end else begin
            $display("RESULTADO cart_memory_TB: FALLA (%0d errores)", errores);
            $fatal(1);
        end
    end

endmodule
