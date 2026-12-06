`timescale 1ns/1ps
// Testbench de femtorv_wb_bridge: petición de un ciclo como el FemtoRV,
// esclavo que responde con ack tras una espera. Verifica busy en el ciclo
// siguiente, cyc/stb sostenidos hasta ack, sel / we, y el dato leído.

module femtorv_wb_bridge_TB;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         rst = 1'b1, sel_i = 1'b0, mem_rstrb = 1'b0;
    reg  [31:0] mem_addr = 32'd0, mem_wdata = 32'd0;
    reg  [3:0]  mem_wmask = 4'd0;
    wire [31:0] mem_rdata;
    wire        mem_busy;
    wire        wb_cyc, wb_stb, wb_we;
    wire [3:0]  wb_sel;
    wire [31:0] wb_adr, wb_dat_w;
    reg         wb_ack = 1'b0;
    reg  [31:0] wb_dat_r = 32'd0;

    femtorv_wb_bridge dut (
        .clk (clk), .rst (rst), .sel_i (sel_i),
        .mem_addr (mem_addr), .mem_wdata (mem_wdata), .mem_wmask (mem_wmask),
        .mem_rstrb (mem_rstrb), .mem_rdata (mem_rdata), .mem_busy (mem_busy),
        .wb_cyc (wb_cyc), .wb_stb (wb_stb), .wb_we (wb_we), .wb_sel (wb_sel),
        .wb_adr (wb_adr), .wb_dat_w (wb_dat_w), .wb_ack (wb_ack), .wb_dat_r (wb_dat_r)
    );

    // Esclavo: ack de un ciclo 5 ciclos después de ver cyc & stb
    integer espera = 0;
    always @(posedge clk) begin
        wb_ack <= 1'b0;
        if (wb_cyc && wb_stb && !wb_ack) begin
            espera <= espera + 1;
            if (espera == 5) begin
                wb_ack <= 1'b1; espera <= 0;
                wb_dat_r <= wb_adr ^ 32'hA5A5A5A5;
            end
        end
    end

    integer errores = 0;
    task error;
        input [8*64:1] msg;
        begin
            errores = errores + 1;
            $display("[%0t] ERROR: %0s", $realtime, msg);
        end
    endtask

    task acceso;
        input [31:0] a;
        input [31:0] wd;
        input [3:0]  wm;
        integer k;
        begin
            @(posedge clk);
            sel_i <= 1'b1; mem_addr <= a; mem_wdata <= wd; mem_wmask <= wm;
            mem_rstrb <= (wm == 4'd0);
            @(posedge clk);
            mem_rstrb <= 1'b0; mem_wmask <= 4'd0;
            #1;
            if (mem_busy !== 1'b1) error("busy no sube en el ciclo siguiente");
            if (!wb_cyc || !wb_stb) error("cyc/stb no se activan");
            if (wb_adr !== a) error("adr");
            if (wb_we !== (wm != 4'd0)) error("we");
            if (wb_sel !== ((wm != 4'd0) ? wm : 4'hF)) error("sel");
            for (k = 0; k < 50 && mem_busy; k = k + 1) @(posedge clk) #1;
            if (wm == 4'd0 && mem_rdata !== (a ^ 32'hA5A5A5A5)) error("dato leido");
            @(posedge clk) #1;
            if (wb_cyc || mem_busy) error("cyc / busy no bajan tras ack");
            if (wm == 4'd0 && mem_rdata !== (a ^ 32'hA5A5A5A5)) error("dato no se mantiene");
            sel_i <= 1'b0;
        end
    endtask

    initial begin
        $dumpfile("femtorv_wb_bridge_TB.vcd");
        $dumpvars(0, femtorv_wb_bridge_TB);
        repeat (3) @(posedge clk);
        rst <= 1'b0;
        acceso(32'h0000_0010, 32'd0, 4'b0000);
        acceso(32'h0180_0004, 32'hCAFEBABE, 4'b1100);
        acceso(32'h0140_0000, 32'd0, 4'b0000);
        // Una petición fuera del esclavo no genera ciclo
        @(posedge clk); sel_i <= 1'b0; mem_rstrb <= 1'b1;
        @(posedge clk); mem_rstrb <= 1'b0; #1;
        if (wb_cyc || mem_busy) error("peticion sin sel_i genero ciclo");
        if (errores == 0) $display("RESULTADO femtorv_wb_bridge_TB: PASA");
        else              $display("RESULTADO femtorv_wb_bridge_TB: FALLA (%0d errores)", errores);
        $finish;
    end

endmodule
