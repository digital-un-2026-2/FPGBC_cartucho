`timescale 1ns/1ps
// Testbench de rom_bank_fsm (con fram_timer y rom_bank_mux, como en
// cart_ctrl_wb). Verifica el orden 0x2000 -> 0x3000, los datos, la duración
// en ciclos de cada fase (times.vh), el dato manejado durante todo #WR en
// bajo y que done / bank_ld duren un ciclo.

`include "constantes_tiempo.vh"

module rom_bank_fsm_TB;

    localparam integer N_TURN = `FRAM_CYCLES(`FRAM_T_TURN_NS);
    localparam integer N_SU   = `FRAM_CYCLES(`FRAM_T_SU_NS);
    localparam integer N_WP   = `FRAM_CYCLES(`FRAM_T_WP_NS);
    localparam integer N_HD   = `FRAM_CYCLES(`FRAM_T_HD_NS);
    localparam integer N_PC   = `FRAM_CYCLES(`FRAM_T_PC_NS);
    localparam integer N_TOT  = 2 * (N_TURN + N_SU + N_WP + N_HD + N_PC);

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         rst = 1'b1, go = 1'b0;
    reg  [8:0]  banco = 9'd0;
    wire        tmr_ld, tmr_done, reg_hi, wr_n, d_oe, data_dir, bank_ld, done;
    wire [2:0]  tmr_sel;
    wire [15:0] addr;
    wire [7:0]  data;

    rom_bank_fsm dut (
        .clk (clk), .rst (rst), .go (go), .tmr_done (tmr_done),
        .tmr_ld (tmr_ld), .tmr_sel (tmr_sel), .reg_hi (reg_hi), .wr_n (wr_n),
        .d_oe (d_oe), .data_dir (data_dir), .bank_ld (bank_ld), .done (done)
    );
    fram_timer timer (.clk (clk), .blk_rst (rst), .tmr_ld (tmr_ld),
                      .tmr_sel (tmr_sel), .tmr_done (tmr_done));
    rom_bank_mux mux (.reg_hi (reg_hi), .banco (banco), .addr (addr), .data (data));

    integer errores = 0;
    integer ciclos, n_done, n_bank_ld, n_wr_bajo, n_doe, pulsos;
    reg [15:0] dir_pulso [0:1];
    reg [7:0]  dato_pulso [0:1];
    reg        wr_ant;

    task error;
        input [8*72:1] msg;
        begin
            errores = errores + 1;
            $display("[%0t] ERROR: %0s", $realtime, msg);
        end
    endtask

    task escribir_banco;
        input [8:0] b;
        integer k;
        begin
            banco = b;
            ciclos = 0; n_done = 0; n_bank_ld = 0; n_wr_bajo = 0; n_doe = 0; pulsos = 0;
            wr_ant = 1'b1;
            @(posedge clk); go <= 1'b1;
            @(posedge clk);
            for (k = 0; k < 1000 && n_done == 0; k = k + 1) begin
                #1;
                if (!wr_n) begin
                    n_wr_bajo = n_wr_bajo + 1;
                    if (!d_oe || data_dir !== 1'b0) error("#WR en bajo sin manejar el dato");
                end
                if (d_oe) n_doe = n_doe + 1;
                if (wr_n && !wr_ant && pulsos < 2) begin
                    dir_pulso[pulsos] = addr; dato_pulso[pulsos] = data; pulsos = pulsos + 1;
                end
                wr_ant = wr_n;
                if (done) begin n_done = n_done + 1; go <= 1'b0; end
                if (bank_ld) begin
                    n_bank_ld = n_bank_ld + 1;
                    if (!done) error("bank_ld sin done");
                end
                if (!done) ciclos = ciclos + 1;
                @(posedge clk);
            end
            #1;
            if (done || bank_ld) error("done / bank_ld de mas de un ciclo");
            if (ciclos != N_TOT) begin
                errores = errores + 1;
                $display("  banco %0d: duracion %0d ciclos, esperado %0d", b, ciclos, N_TOT);
            end
            if (n_wr_bajo != 2 * N_WP) error("ancho total de #WR distinto de 2*N_WP");
            if (n_doe != 2 * (N_SU + N_WP + N_HD)) error("dato manejado fuera de SU+WP+HD");
            if (pulsos != 2 || dir_pulso[0] !== 16'h2000 || dir_pulso[1] !== 16'h3000 ||
                dato_pulso[0] !== b[7:0] || dato_pulso[1] !== {7'd0, b[8]}) begin
                errores = errores + 1;
                $display("  banco %0d: pulsos %0d, %h<-%h, %h<-%h", b, pulsos,
                         dir_pulso[0], dato_pulso[0], dir_pulso[1], dato_pulso[1]);
            end
        end
    endtask

    initial begin
        $dumpfile("rom_bank_fsm_TB.vcd");
        $dumpvars(0, rom_bank_fsm_TB);
        $display("Ciclos: TURN=%0d SU=%0d WP=%0d HD=%0d PC=%0d total=%0d",
                 N_TURN, N_SU, N_WP, N_HD, N_PC, N_TOT);
        repeat (3) @(posedge clk);
        rst <= 1'b0;
        repeat (2) @(posedge clk);
        #1;
        if (wr_n !== 1'b1 || d_oe !== 1'b0 || data_dir !== 1'b1 || done !== 1'b0)
            error("reposo incorrecto");
        escribir_banco(9'd1);
        escribir_banco(9'd300);
        escribir_banco(9'd511);
        if (errores == 0) $display("RESULTADO rom_bank_fsm_TB: PASA");
        else              $display("RESULTADO rom_bank_fsm_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
