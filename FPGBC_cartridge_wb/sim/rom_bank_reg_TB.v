`timescale 1ns/1ps
// Testbench de rom_bank_reg: cache del banco escrito en ROMB.

module rom_bank_reg_TB;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg        rst = 1'b1, bank_ld = 1'b0;
    reg  [8:0] banco = 9'd0;
    wire       banco_cambia;

    rom_bank_reg dut (
        .clk (clk), .rst (rst), .banco (banco), .bank_ld (bank_ld),
        .banco_cambia (banco_cambia)
    );

    integer errores = 0;
    task revisar;
        input esperado;
        input [8*32:1] caso;
        begin
            #1;
            if (banco_cambia !== esperado) begin
                errores = errores + 1;
                $display("ERROR %0s: banco_cambia = %b", caso, banco_cambia);
            end
        end
    endtask

    initial begin
        $dumpfile("rom_bank_reg_TB.vcd");
        $dumpvars(0, rom_bank_reg_TB);
        @(posedge clk); rst <= 1'b0;
        @(posedge clk); banco <= 9'd300; revisar(1'b1, "sin banco valido");
        @(posedge clk); bank_ld <= 1'b1;
        @(posedge clk); bank_ld <= 1'b0; revisar(1'b0, "mismo banco");
        banco <= 9'd44;
        @(posedge clk); revisar(1'b1, "otro banco (solo bit 8)");
        banco <= 9'd300;
        @(posedge clk); revisar(1'b0, "de vuelta al guardado");
        rst <= 1'b1;
        @(posedge clk); rst <= 1'b0; revisar(1'b1, "tras reset");
        if (errores == 0) $display("RESULTADO rom_bank_reg_TB: PASA");
        else              $display("RESULTADO rom_bank_reg_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
