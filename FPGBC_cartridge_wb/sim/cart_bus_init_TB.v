`timescale 1ns/1ps
// Testbench de cart_bus_init: init cubre rst y FRAM_CYCLES(FRAM_T_PC_NS)
// ciclos más.

`include "times.vh"

module cart_bus_init_TB;

    localparam integer N = `FRAM_CYCLES(`FRAM_T_PC_NS);

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg  rst = 1'b1;
    wire init;

    cart_bus_init dut (.clk (clk), .rst (rst), .init (init));

    integer errores = 0, ciclos = 0;
    initial begin
        $dumpfile("cart_bus_init_TB.vcd");
        $dumpvars(0, cart_bus_init_TB);
        repeat (3) @(posedge clk);
        if (init !== 1'b1) errores = errores + 1;
        rst <= 1'b0;
        @(posedge clk);
        while (init === 1'b1 && ciclos < 100) begin
            ciclos = ciclos + 1;
            @(posedge clk);
        end
        if (ciclos != N) begin
            errores = errores + 1;
            $display("ERROR: init duro %0d ciclos tras rst, esperado %0d", ciclos, N);
        end
        repeat (5) @(posedge clk);
        if (init !== 1'b0) errores = errores + 1;
        rst <= 1'b1;
        @(posedge clk); #1;
        if (init !== 1'b1) errores = errores + 1;
        if (errores == 0) $display("RESULTADO cart_bus_init_TB: PASA");
        else              $display("RESULTADO cart_bus_init_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
