`timescale 1ns/1ps
// Testbench de rom_bank_mux: dirección y dato de ROMB0 / ROMB1.

module rom_bank_mux_TB;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         reg_hi = 1'b0;
    reg  [8:0]  banco  = 9'd0;
    wire [15:0] addr;
    wire [7:0]  data;

    rom_bank_mux dut (.reg_hi (reg_hi), .banco (banco), .addr (addr), .data (data));

    integer errores = 0, b;
    initial begin
        $dumpfile("rom_bank_mux_TB.vcd");
        $dumpvars(0, rom_bank_mux_TB);
        for (b = 0; b < 512; b = b + 37) begin
            @(negedge clk);
            banco = b; reg_hi = 1'b0; #1;
            if (addr !== 16'h2000 || data !== b[7:0]) errores = errores + 1;
            reg_hi = 1'b1; #1;
            if (addr !== 16'h3000 || data !== {7'd0, b[8]}) errores = errores + 1;
        end
        if (errores == 0) $display("RESULTADO rom_bank_mux_TB: PASA");
        else              $display("RESULTADO rom_bank_mux_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
