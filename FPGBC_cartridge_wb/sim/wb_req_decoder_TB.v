`timescale 1ns/1ps
// Testbench de wb_req_decoder (combinacional): mapa Flash / FRAM, banco,
// ventana, escrituras ignoradas y máscara de escritura de la FRAM.

module wb_req_decoder_TB;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg  [23:0] wb_adr = 24'd0;
    reg         wb_we = 1'b0, fram_wr_go = 1'b0;
    reg  [3:0]  wb_sel = 4'hF;
    wire        is_fram, wr_ignore, rom_win;
    wire [8:0]  rom_bank;
    wire [13:0] flash_addr;
    wire [16:0] fram_addr;
    wire [3:0]  fram_wmask;

    wb_req_decoder dut (
        .wb_adr (wb_adr), .wb_we (wb_we), .wb_sel (wb_sel), .fram_wr_go (fram_wr_go),
        .is_fram (is_fram), .wr_ignore (wr_ignore), .rom_bank (rom_bank),
        .rom_win (rom_win), .flash_addr (flash_addr), .fram_addr (fram_addr),
        .fram_wmask (fram_wmask)
    );

    integer errores = 0;

    task probar;
        input [23:0] a;
        input        we;
        input [3:0]  sel;
        input        go;
        input        e_fram, e_ign, e_win;
        input [8:0]  e_bank;
        input [3:0]  e_mask;
        begin
            @(negedge clk);
            wb_adr = a; wb_we = we; wb_sel = sel; fram_wr_go = go;
            #1;
            if (is_fram !== e_fram || wr_ignore !== e_ign || rom_win !== e_win ||
                rom_bank !== e_bank || flash_addr !== a[13:0] || fram_addr !== a[16:0] ||
                fram_wmask !== e_mask) begin
                errores = errores + 1;
                $display("ERROR adr=%06h we=%b sel=%b: fram=%b ign=%b win=%b bank=%0d mask=%b",
                         a, we, sel, is_fram, wr_ignore, rom_win, rom_bank, fram_wmask);
            end
        end
    endtask

    initial begin
        $dumpfile("wb_req_decoder_TB.vcd");
        $dumpvars(0, wb_req_decoder_TB);
        //     adr        we  sel   go  fram ign win bank  mask
        probar(24'h000000, 0, 4'hF, 0,  0,   0,  0,  9'd0,   4'h0);  // banco 0
        probar(24'h003FFC, 0, 4'hF, 0,  0,   0,  0,  9'd0,   4'h0);
        probar(24'h004000, 0, 4'hF, 0,  0,   0,  1,  9'd1,   4'h0);  // banco 1
        probar(24'h400000, 0, 4'hF, 0,  0,   0,  1,  9'd256, 4'h0);  // bit 8
        probar(24'h7FFFFC, 0, 4'hF, 0,  0,   0,  1,  9'd511, 4'h0);  // último
        probar(24'h000100, 1, 4'hF, 0,  0,   1,  0,  9'd0,   4'h0);  // esc. Flash
        probar(24'h7FFFFC, 1, 4'h3, 0,  0,   1,  1,  9'd511, 4'h0);
        probar(24'h800000, 0, 4'hF, 0,  1,   0,  0,  9'd0,   4'h0);  // FRAM
        probar(24'h81FFFC, 1, 4'hC, 1,  1,   0,  1,  9'd7,   4'hC);  // FRAM esc.
        probar(24'h81FFFC, 1, 4'hC, 0,  1,   0,  1,  9'd7,   4'h0);  // sin go
        probar(24'h800030, 1, 4'h0, 1,  1,   1,  0,  9'd0,   4'h0);  // sel = 0
        if (errores == 0) $display("RESULTADO wb_req_decoder_TB: PASA");
        else              $display("RESULTADO wb_req_decoder_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
