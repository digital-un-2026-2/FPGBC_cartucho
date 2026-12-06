`timescale 1ns/1ps
// Testbench de fram_controller (validado, sin modificar).
//
// El procesador se modela como el FemtoRV (mem_rstrb / mem_wmask de un
// ciclo, mem_*busy en el siguiente), igual que lo excita wb_slave_fsm.
// Cartucho (MBC5 + FRAM 128 KB) y buffers de la consola en sim/models.
// Verifica: palabra / byte / media palabra, los 16 bancos (128 KB completos),
// RAMB solo cuando cambia el banco, RAMG on/off por operación, little-endian
// y las reglas de bus de cart_bus_checker.

`include "times.vh"

module fram_controller_TB;

`include "patrones.vh"

    localparam real    T_CLK      = 20.0;
    localparam integer MAX_CICLOS = 2000;

    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         rst       = 1'b1;
    reg  [16:0] mem_addr  = 17'd0;
    reg  [31:0] mem_wdata = 32'd0;
    reg  [3:0]  mem_wmask = 4'd0;
    reg         mem_rstrb = 1'b0;
    wire [31:0] mem_rdata;
    wire        mem_rbusy, mem_wbusy;

    wire [15:0] addr;
    wire [7:0]  d_fpga, d_cart;
    wire        wr_n, rd_n, cs_n, cmd_oe, data_dir;
    wire        c_wr_n, c_rd_n, c_cs_n;

    fram_controller dut (
        .clk (clk), .rst (rst),
        .mem_addr (mem_addr), .mem_wdata (mem_wdata), .mem_wmask (mem_wmask),
        .mem_rstrb (mem_rstrb), .mem_rdata (mem_rdata),
        .mem_rbusy (mem_rbusy), .mem_wbusy (mem_wbusy),
        .addr (addr), .d (d_fpga), .wr_n (wr_n), .rd_n (rd_n), .cs_n (cs_n),
        .cmd_oe (cmd_oe), .data_dir (data_dir)
    );

    console_buffers buffers (
        .cmd_oe (cmd_oe), .data_dir (data_dir),
        .wr_n (wr_n), .rd_n (rd_n), .cs_n (cs_n),
        .c_wr_n (c_wr_n), .c_rd_n (c_rd_n), .c_cs_n (c_cs_n),
        .d_fpga (d_fpga), .d_cart (d_cart)
    );

    cart_model cart (
        .addr (addr), .wr_n (c_wr_n), .rd_n (c_rd_n), .cs_n (c_cs_n), .d (d_cart)
    );

    reg checks_on = 1'b0;
    cart_bus_checker #(.T_CLK(T_CLK)) checker (
        .clk (clk), .en (checks_on), .addr (addr),
        .wr_n (c_wr_n), .rd_n (c_rd_n), .cs_n (c_cs_n), .data_dir (data_dir),
        .d_cart (d_cart), .fpga_d_oe (dut.d_oe), .cart_oe (cart.cart_oe)
    );

    integer errores = 0;

    task error;
        input [8*80:1] msg;
        begin
            errores = errores + 1;
            $display("[%0t] ERROR: %0s", $realtime, msg);
        end
    endtask

    task cpu_leer;
        input  [16:0] a;
        output [31:0] dato;
        integer k;
        reg     listo;
        begin
            @(posedge clk);
            mem_addr <= a; mem_rstrb <= 1'b1;
            @(posedge clk);
            mem_rstrb <= 1'b0;
            if (mem_rbusy !== 1'b1) error("mem_rbusy no se activa en el ciclo siguiente");
            listo = 1'b0;
            for (k = 0; k < MAX_CICLOS && !listo; k = k + 1) begin
                @(posedge clk);
                if (mem_rbusy === 1'b0) listo = 1'b1;
            end
            if (!listo) error("timeout esperando mem_rbusy = 0");
            dato = mem_rdata;
        end
    endtask

    task cpu_escribir;
        input [16:0] a;
        input [31:0] dato;
        input [3:0]  mascara;
        integer k;
        reg     listo;
        begin
            @(posedge clk);
            mem_addr <= a; mem_wdata <= dato; mem_wmask <= mascara;
            @(posedge clk);
            mem_wmask <= 4'd0;
            if (mem_wbusy !== 1'b1) error("mem_wbusy no se activa en el ciclo siguiente");
            listo = 1'b0;
            for (k = 0; k < MAX_CICLOS && !listo; k = k + 1) begin
                @(posedge clk);
                if (mem_wbusy === 1'b0) listo = 1'b1;
            end
            if (!listo) error("timeout esperando mem_wbusy = 0");
        end
    endtask

    integer c_ramb, c_on, c_off, c_w, c_r;
    task foto;
        begin
            c_ramb = cart.n_ramb; c_on = cart.n_ramg_on; c_off = cart.n_ramg_off;
            c_w = cart.n_fram_w; c_r = cart.n_fram_r;
        end
    endtask

    task verificar_bus;
        input [8*16:1] caso;
        input integer  esp_ramb, esp_w, esp_r;
        begin
            if (cart.n_ramb - c_ramb != esp_ramb) begin
                errores = errores + 1;
                $display("  %0s: RAMB escrito %0d veces, esperado %0d", caso, cart.n_ramb - c_ramb, esp_ramb);
            end
            if (cart.n_ramg_on - c_on != 1 || cart.n_ramg_off - c_off != 1) begin
                errores = errores + 1;
                $display("  %0s: RAMG on/off = %0d/%0d, esperado 1/1", caso,
                         cart.n_ramg_on - c_on, cart.n_ramg_off - c_off);
            end
            if (cart.ramg !== 8'h00) error("RAMG queda habilitada");
            if (cart.n_fram_w - c_w != esp_w || cart.n_fram_r - c_r != esp_r) begin
                errores = errores + 1;
                $display("  %0s: accesos FRAM esc/lec = %0d/%0d, esperados %0d/%0d", caso,
                         cart.n_fram_w - c_w, cart.n_fram_r - c_r, esp_w, esp_r);
            end
        end
    endtask

    task verificar_byte;
        input [16:0] a;
        input [7:0]  esperado;
        begin
            if (cart.fram[a] !== esperado) begin
                errores = errores + 1;
                $display("  FRAM[%05h] = %02h, esperado %02h", a, cart.fram[a], esperado);
            end
        end
    endtask

    task verificar_lectura;
        input [16:0] a;
        input [31:0] leido, esperado;
        begin
            if (leido !== esperado) begin
                errores = errores + 1;
                $display("  lectura %05h = %08h, esperado %08h", a, leido, esperado);
            end
        end
    endtask

    task reportar;
        input [8*24:1] caso;
        input integer  antes;
        begin
            if (errores + checker.errores == antes) $display("  %0s: OK", caso);
            else                                    $display("  %0s: FALLA", caso);
        end
    endtask

    initial begin
        #(50_000_000);
        $display("ERROR: watchdog");
        $fatal(1);
    end

    integer    e, b;
    reg [31:0] q;

    initial begin
        $timeformat(-9, 1, " ns", 0);
        $dumpfile("fram_controller_TB.vcd");
        $dumpvars(0, fram_controller_TB);

        repeat (4) @(posedge clk);
        rst <= 1'b0;
        repeat (4) @(posedge clk);
        if (wr_n !== 1'b1 || rd_n !== 1'b1 || cs_n !== 1'b1 || cmd_oe !== 1'b1 ||
            data_dir !== 1'b1 || mem_rbusy !== 1'b0 || mem_wbusy !== 1'b0)
            error("salidas de reposo incorrectas tras el reset");
        checks_on = 1'b1;

        e = errores + checker.errores; foto;
        cpu_escribir(17'h00010, 32'hDEADBEEF, 4'b1111);
        verificar_bus("E1 palabra", 1, 4, 0);
        verificar_byte(17'h00010, 8'hEF); verificar_byte(17'h00011, 8'hBE);
        verificar_byte(17'h00012, 8'hAD); verificar_byte(17'h00013, 8'hDE);
        reportar("E1 palabra banco 0", e);

        e = errores + checker.errores; foto;
        cpu_escribir(17'h0A005, 32'h5A5A5A5A, 4'b0010);
        verificar_bus("E2 byte", 1, 1, 0);
        verificar_byte(17'h0A004, fram_patron(17'h0A004));
        verificar_byte(17'h0A005, 8'h5A);
        verificar_byte(17'h0A006, fram_patron(17'h0A006));
        reportar("E2 byte banco 5", e);

        e = errores + checker.errores; foto;
        cpu_escribir(17'h1FFFE, 32'hBEEF0000, 4'b1100);
        verificar_bus("E3 media", 1, 2, 0);
        verificar_byte(17'h1FFFD, fram_patron(17'h1FFFD));
        verificar_byte(17'h1FFFE, 8'hEF); verificar_byte(17'h1FFFF, 8'hBE);
        reportar("E3 media banco 15", e);

        e = errores + checker.errores; foto;
        cpu_leer(17'h00010, q);
        verificar_bus("L1", 1, 0, 4);
        verificar_lectura(17'h00010, q, 32'hDEADBEEF);
        reportar("L1 cambio de banco", e);

        e = errores + checker.errores; foto;
        cpu_leer(17'h00100, q);
        verificar_bus("L2", 0, 0, 4);
        verificar_lectura(17'h00100, q, {fram_patron(17'h00103), fram_patron(17'h00102),
                                         fram_patron(17'h00101), fram_patron(17'h00100)});
        reportar("L2 mismo banco", e);

        e = errores + checker.errores;
        for (b = 0; b < 16; b = b + 1)
            cpu_escribir({b[3:0], 13'h1554}, {4'hA, b[3:0], 24'h123456}, 4'hF);
        for (b = 0; b < 16; b = b + 1) begin
            cpu_leer({b[3:0], 13'h1554}, q);
            verificar_lectura({b[3:0], 13'h1554}, q, {4'hA, b[3:0], 24'h123456});
        end
        reportar("B los 16 bancos (128 KB)", e);

        repeat (10) @(posedge clk);
        errores = errores + checker.errores;
        if (errores == 0) begin
            $display("RESULTADO fram_controller_TB: PASA");
            $finish;
        end else begin
            $display("RESULTADO fram_controller_TB: FALLA (%0d errores)", errores);
            $fatal(1);
        end
    end

endmodule
