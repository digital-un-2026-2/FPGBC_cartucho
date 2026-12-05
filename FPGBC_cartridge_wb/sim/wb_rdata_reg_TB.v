`timescale 1ns/1ps
// Testbench de wb_rdata_reg: carga desde Flash o FRAM y mantiene el valor.

module wb_rdata_reg_TB;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         rst = 1'b1, ld_flash = 1'b0, ld_fram = 1'b0;
    reg  [31:0] flash_rdata = 32'h11111111, fram_rdata = 32'h22222222;
    wire [31:0] wb_dat_o;

    wb_rdata_reg dut (
        .clk (clk), .rst (rst), .ld_flash (ld_flash), .ld_fram (ld_fram),
        .flash_rdata (flash_rdata), .fram_rdata (fram_rdata), .wb_dat_o (wb_dat_o)
    );

    integer errores = 0;
    task revisar;
        input [31:0] esperado;
        begin
            #1;
            if (wb_dat_o !== esperado) begin
                errores = errores + 1;
                $display("ERROR: wb_dat_o = %08h, esperado %08h", wb_dat_o, esperado);
            end
        end
    endtask

    initial begin
        $dumpfile("wb_rdata_reg_TB.vcd");
        $dumpvars(0, wb_rdata_reg_TB);
        @(posedge clk); revisar(32'h0);
        rst <= 1'b0;
        @(posedge clk); ld_flash <= 1'b1;
        @(posedge clk); ld_flash <= 1'b0; revisar(32'h11111111);
        flash_rdata <= 32'hDEADBEEF;
        @(posedge clk); revisar(32'h11111111);            // mantiene
        ld_fram <= 1'b1;
        @(posedge clk); ld_fram <= 1'b0; revisar(32'h22222222);
        rst <= 1'b1;
        @(posedge clk); revisar(32'h0);
        if (errores == 0) $display("RESULTADO wb_rdata_reg_TB: PASA");
        else              $display("RESULTADO wb_rdata_reg_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
