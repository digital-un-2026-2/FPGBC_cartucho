`timescale 1ns/1ps
// Testbench de wb_slave_fsm con bloques simulados (respuestas de ocupado
// de Flash, ROMB y FRAM). Verifica la ruta de cada tipo de transacción, que
// los pulsos de petición y ack duren un ciclo, que la carga del dato
// ocurra justo antes del ack y el dueño de los pines en cada caso.

`include "cart_defs.vh"

module wb_slave_fsm_TB;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg  rst = 1'b1;
    reg  wb_cyc = 1'b0, wb_stb = 1'b0, wb_we = 1'b0;
    reg  is_fram = 1'b0, wr_ignore = 1'b0, rom_win = 1'b0, banco_cambia = 1'b0;
    wire wb_ack, romb_go, flash_rd, fram_rstrb, fram_wr_go, ld_flash, ld_fram;
    wire [1:0] owner;

    // ---------------- Bloques simulados ----------------
    integer fc = 0, rc = 0, mc = 0;
    always @(posedge clk) fc <= flash_rd ? fc + 1 : 0;
    always @(posedge clk) rc <= romb_go  ? rc + 1 : 0;
    wire flash_busy = flash_rd && (fc < 5);           // como cart_memory.rbusy
    wire romb_done  = romb_go && (rc == 4);
    reg  fram_rbusy = 1'b0, fram_wbusy = 1'b0;
    always @(posedge clk) begin
        if (fram_rstrb) begin fram_rbusy <= 1'b1; mc <= 0; end
        if (fram_wr_go) begin fram_wbusy <= 1'b1; mc <= 0; end
        if (fram_rbusy || fram_wbusy) begin
            mc <= mc + 1;
            if (mc == 5) begin fram_rbusy <= 1'b0; fram_wbusy <= 1'b0; end
        end
    end

    wb_slave_fsm dut (
        .clk (clk), .rst (rst), .wb_cyc (wb_cyc), .wb_stb (wb_stb), .wb_we (wb_we),
        .wb_ack (wb_ack), .is_fram (is_fram), .wr_ignore (wr_ignore),
        .rom_win (rom_win), .banco_cambia (banco_cambia), .romb_done (romb_done),
        .flash_busy (flash_busy), .fram_rbusy (fram_rbusy), .fram_wbusy (fram_wbusy),
        .owner (owner), .romb_go (romb_go), .flash_rd (flash_rd),
        .fram_rstrb (fram_rstrb), .fram_wr_go (fram_wr_go),
        .ld_flash (ld_flash), .ld_fram (ld_fram)
    );

    integer errores = 0;
    integer n_ack, n_romb, n_flash, n_rstrb, n_wrgo, n_ldfl, n_ldfr, ciclos;
    reg     ld_ant;

    task error;
        input [8*72:1] msg;
        begin
            errores = errores + 1;
            $display("[%0t] ERROR: %0s", $realtime, msg);
        end
    endtask

    task transaccion;
        input [8*20:1] caso;
        input we, fram, ign, win, cambia;
        input integer e_romb, e_rstrb, e_wrgo, e_ldfl, e_ldfr;
        integer k;
        begin
            n_ack = 0; n_romb = 0; n_flash = 0; n_rstrb = 0; n_wrgo = 0;
            n_ldfl = 0; n_ldfr = 0; ciclos = 0; ld_ant = 1'b0;
            @(posedge clk);
            wb_we <= we; is_fram <= fram; wr_ignore <= ign; rom_win <= win;
            banco_cambia <= cambia; wb_cyc <= 1'b1; wb_stb <= 1'b1;
            for (k = 0; k < 200 && n_ack == 0; k = k + 1) begin
                @(posedge clk); #1;
                ciclos = ciclos + 1;
                if (romb_go)    begin n_romb  = n_romb + 1;  if (owner !== `OWN_ROMB) error("ROMB sin ser dueno"); end
                if (flash_rd)   begin n_flash = n_flash + 1; if (owner !== `OWN_FLASH) error("Flash sin ser dueno"); end
                if (fram_rstrb) begin n_rstrb = n_rstrb + 1; if (owner !== `OWN_FRAM) error("FRAM sin ser dueno"); end
                if (fram_wr_go) begin n_wrgo  = n_wrgo + 1;  if (owner !== `OWN_FRAM) error("FRAM sin ser dueno"); end
                if (ld_flash) n_ldfl = n_ldfl + 1;
                if (ld_fram)  n_ldfr = n_ldfr + 1;
                if (wb_ack) begin
                    n_ack = n_ack + 1;
                    if ((e_ldfl || e_ldfr) && !ld_ant) error("el dato no se cargo justo antes de ack");
                end
                ld_ant = ld_flash | ld_fram;
            end
            wb_cyc <= 1'b0; wb_stb <= 1'b0;
            @(posedge clk); #1;
            if (wb_ack) error("ack de mas de un ciclo");
            if (n_ack != 1 || (n_romb != 0) != (e_romb != 0) || n_rstrb != e_rstrb ||
                n_wrgo != e_wrgo || n_ldfl != e_ldfl || n_ldfr != e_ldfr) begin
                errores = errores + 1;
                $display("  %0s: ack=%0d romb=%0d rstrb=%0d wrgo=%0d ldfl=%0d ldfr=%0d",
                         caso, n_ack, n_romb, n_rstrb, n_wrgo, n_ldfl, n_ldfr);
            end
            $display("  %0s: %0d ciclos hasta ack", caso, ciclos);
        end
    endtask

    initial begin
        $dumpfile("wb_slave_fsm_TB.vcd");
        $dumpvars(0, wb_slave_fsm_TB);
        repeat (3) @(posedge clk);
        rst <= 1'b0;
        repeat (2) @(posedge clk);
        //                         we fram ign win camb  romb rstrb wrgo ldfl ldfr
        transaccion("Flash banco 0",  0, 0,  0,  0,  0,    0,   0,    0,   1,   0);
        transaccion("Flash cambia",   0, 0,  0,  1,  1,    1,   0,    0,   1,   0);
        transaccion("Flash en cache", 0, 0,  0,  1,  0,    0,   0,    0,   1,   0);
        transaccion("FRAM lectura",   0, 1,  0,  0,  0,    0,   1,    0,   0,   1);
        transaccion("FRAM escritura", 1, 1,  0,  0,  0,    0,   0,    1,   0,   0);
        transaccion("Esc. ignorada",  1, 0,  1,  1,  1,    0,   0,    0,   0,   0);
        if (errores == 0) $display("RESULTADO wb_slave_fsm_TB: PASA");
        else              $display("RESULTADO wb_slave_fsm_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
