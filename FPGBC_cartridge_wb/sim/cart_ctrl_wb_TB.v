`timescale 1ns/1ps
// Testbench del controlador unificado cart_ctrl_wb.
//
// Maestro Wishbone classic (como el adaptador del FemtoRV en LiteX: cyc/stb
// hasta ack, sel = 1111 en lecturas). Buffers de la consola y cartucho MBC5
// (Flash 8 MB + FRAM 128 KB) modelados en sim/models.
//
// Verifica:
//   - ack de un solo ciclo por transacción, nunca sin petición, dat_r válido
//   - Flash: banco 0 directo, bancos 1..511 por ROMB (escrito ANTES de leer y
//     solo cuando cambia), los 512 bancos, la imagen GB completa del banco 0
//   - Flash solo lectura: escribir no toca el bus ni el MBC5
//   - FRAM: palabra / byte / media palabra en los 16 bancos (128 KB) y RAMG
//     deshabilitada al terminar
//   - little-endian, reglas del bus (cart_bus_checker) y choques
//
// Con -DRAPIDO se omiten los barridos largos (imagen completa del banco 0).

`include "constantes_tiempo.vh"

`ifndef GB_HEX
`define GB_HEX "none"
`endif

module cart_ctrl_wb_TB;

`include "patrones.vh"

    localparam real    T_CLK      = 20.0;      // always #10
    localparam integer MAX_CICLOS = 20000;     // por transacción

    // ---------------- Reloj y DUT ----------------
    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg         rst = 1'b1;
    reg         wb_cyc = 1'b0, wb_stb = 1'b0, wb_we = 1'b0;
    reg  [3:0]  wb_sel = 4'h0;
    reg  [23:0] wb_adr = 24'd0;
    reg  [31:0] wb_dat_w = 32'd0;
    wire        wb_ack;
    wire [31:0] wb_dat_r;

    wire [15:0] cart_addr;
    wire [7:0]  d_fpga, d_cart;
    wire        cart_clk, wr_n, rd_n, cs_n, ctrl_oe, data_dir;
    wire        c_wr_n, c_rd_n, c_cs_n;

    cart_ctrl_wb dut (
        .clk           (clk),
        .rst           (rst),
        .wb_cyc_i      (wb_cyc),
        .wb_stb_i      (wb_stb),
        .wb_we_i       (wb_we),
        .wb_sel_i      (wb_sel),
        .wb_adr_i      (wb_adr),
        .wb_dat_i      (wb_dat_w),
        .wb_ack_o      (wb_ack),
        .wb_dat_o      (wb_dat_r),
        .cart_addr     (cart_addr),
        .cart_data     (d_fpga),
        .cart_clk      (cart_clk),
        .cart_wr_n     (wr_n),
        .cart_rd_n     (rd_n),
        .cart_cs_n     (cs_n),
        .cart_ctrl_oe  (ctrl_oe),
        .cart_data_dir (data_dir)
    );

    console_buffers buffers (
        .cmd_oe (ctrl_oe), .data_dir (data_dir),
        .wr_n (wr_n), .rd_n (rd_n), .cs_n (cs_n),
        .c_wr_n (c_wr_n), .c_rd_n (c_rd_n), .c_cs_n (c_cs_n),
        .d_fpga (d_fpga), .d_cart (d_cart)
    );

    cart_model #(.GB_HEX(`GB_HEX)) cart (
        .addr (cart_addr), .wr_n (c_wr_n), .rd_n (c_rd_n), .cs_n (c_cs_n), .d (d_cart)
    );

    reg checks_on = 1'b0;
    cart_bus_checker #(.T_CLK(T_CLK)) checker (
        .clk       (clk),
        .en        (checks_on),
        .addr      (cart_addr),
        .wr_n      (c_wr_n),
        .rd_n      (c_rd_n),
        .cs_n      (c_cs_n),
        .data_dir  (data_dir),
        .d_cart    (d_cart),
        .fpga_d_oe (dut.u_fram.d_oe | dut.romb_d_oe_pin),
        .cart_oe   (cart.cart_oe)
    );

    // ---------------- Monitor Wishbone ----------------
    integer errores = 0, n_ack = 0, n_trans = 0;
    reg     ack_prev = 1'b0;

    task error;
        input [8*80:1] msg;
        begin
            errores = errores + 1;
            $display("[%0t] ERROR: %0s", $realtime, msg);
        end
    endtask

    always @(posedge clk) begin
        if (!rst) begin
            if (wb_ack) begin
                n_ack = n_ack + 1;
                if (ack_prev)            error("ack de mas de un ciclo");
                if (!(wb_cyc && wb_stb)) error("ack sin peticion");
            end
            ack_prev = wb_ack;
        end
    end

    // ---------------- Maestro Wishbone ----------------
    task wb_ciclo;                        // espera el ack de la petición puesta
        output [31:0] q;
        integer k;
        reg listo;
        begin
            listo = 1'b0;
            for (k = 0; k < MAX_CICLOS && !listo; k = k + 1) begin
                @(posedge clk);
                if (wb_ack === 1'b1) begin
                    listo = 1'b1;
                    q     = wb_dat_r;
                end
            end
            if (!listo) error("timeout esperando ack");
            n_trans = n_trans + 1;
        end
    endtask

    task wb_read;
        input  [23:0] a;
        output [31:0] q;
        begin
            @(posedge clk);
            wb_adr <= a; wb_we <= 1'b0; wb_sel <= 4'hF; wb_cyc <= 1'b1; wb_stb <= 1'b1;
            wb_ciclo(q);
            wb_cyc <= 1'b0; wb_stb <= 1'b0;
        end
    endtask

    task wb_write;
        input [23:0] a;
        input [31:0] dato;
        input [3:0]  sel;
        reg   [31:0] nada;
        begin
            @(posedge clk);
            wb_adr <= a; wb_we <= 1'b1; wb_sel <= sel; wb_dat_w <= dato;
            wb_cyc <= 1'b1; wb_stb <= 1'b1;
            wb_ciclo(nada);
            wb_cyc <= 1'b0; wb_stb <= 1'b0; wb_we <= 1'b0;
        end
    endtask

    // ---------------- Valores esperados ----------------
    function [7:0] fb;                     // byte físico de la Flash
        input [22:0] a;
        fb = cart.flash_byte(a);
    endfunction

    function [31:0] flash_word;            // little-endian, palabra alineada
        input [22:0] a;
        reg   [22:0] b;
        begin
            b = {a[22:2], 2'b00};
            flash_word = {fb(b + 3), fb(b + 2), fb(b + 1), fb(b)};
        end
    endfunction

    function [31:0] fram_word;
        input [16:0] a;
        reg   [16:0] b;
        begin
            b = {a[16:2], 2'b00};
            fram_word = {cart.fram[b + 3], cart.fram[b + 2], cart.fram[b + 1], cart.fram[b]};
        end
    endfunction

    // Contadores del MBC5 antes de cada caso
    integer c_romb0, c_romb1, c_ramb, c_on, c_off, c_fw, c_wr;
    task foto;
        begin
            c_romb0 = cart.n_romb0; c_romb1 = cart.n_romb1; c_ramb = cart.n_ramb;
            c_on = cart.n_ramg_on; c_off = cart.n_ramg_off; c_fw = cart.n_fram_w;
            c_wr = checker.n_wr;
        end
    endtask

    task esperar_romb;                     // escrituras a ROMB0/ROMB1 desde foto
        input [8*24:1] caso;
        input integer  n;
        begin
            if (cart.n_romb0 - c_romb0 != n || cart.n_romb1 - c_romb1 != n) begin
                errores = errores + 1;
                $display("  %0s: ROMB0/ROMB1 escritos %0d/%0d veces, esperado %0d",
                         caso, cart.n_romb0 - c_romb0, cart.n_romb1 - c_romb1, n);
            end
        end
    endtask

    task leer_flash;                       // lee y compara una palabra de Flash
        input [8*24:1] caso;
        input [22:0]   a;
        reg   [31:0]   q;
        begin
            wb_read({1'b0, a}, q);
            if (q !== flash_word(a)) begin
                errores = errores + 1;
                $display("  %0s: Flash[%06h] = %08h, esperado %08h (banco %0d)",
                         caso, a, q, flash_word(a), a[22:14]);
            end
            if (a[22:14] != 9'd0 && cart.romb !== a[22:14]) begin
                errores = errores + 1;
                $display("  %0s: ROMB del MBC5 = %0d, esperado %0d", caso, cart.romb, a[22:14]);
            end
        end
    endtask

    task leer_fram;
        input [8*24:1] caso;
        input [16:0]   a;
        input [31:0]   esperado;
        reg   [31:0]   q;
        begin
            wb_read({1'b1, 6'd0, a}, q);
            if (q !== esperado) begin
                errores = errores + 1;
                $display("  %0s: FRAM[%05h] = %08h, esperado %08h", caso, a, q, esperado);
            end
            if (cart.ramg !== 8'h00) begin
                errores = errores + 1;
                $display("  %0s: RAMG queda en %02h", caso, cart.ramg);
            end
        end
    endtask

    task revisar_byte;
        input [8*24:1] caso;
        input [16:0]   a;
        input [7:0]    esperado;
        begin
            if (cart.fram[a] !== esperado) begin
                errores = errores + 1;
                $display("  %0s: FRAM[%05h] = %02h, esperado %02h", caso, a, cart.fram[a], esperado);
            end
        end
    endtask

    task reportar;
        input [8*40:1] caso;
        input integer  err_antes;
        begin
            if (errores + checker.errores == err_antes) $display("  %0s: OK", caso);
            else                                         $display("  %0s: FALLA", caso);
        end
    endtask

    // ---------------- Watchdog ----------------
    initial begin
        #(400_000_000);
        $display("ERROR: watchdog");
        $fatal(1);
    end

    // ---------------- Secuencia ----------------
    integer    e, b, i, wr_x_arranque;
    reg [31:0] q, q2;
    reg [22:0] a;
    reg [16:0] fa;

    initial begin
        $timeformat(-9, 1, " ns", 0);
        $dumpfile("cart_ctrl_wb_TB.vcd");
        $dumpvars(0, cart_ctrl_wb_TB);

        repeat (5) @(posedge clk);
        rst <= 1'b0;
        repeat (5) @(posedge clk);

        if (wr_n !== 1'b1 || rd_n !== 1'b1 || cs_n !== 1'b1 || ctrl_oe !== 1'b1 ||
            data_dir !== 1'b1 || wb_ack !== 1'b0)
            error("salidas de reposo incorrectas tras el reset");
        checks_on = 1'b1;
        // Arranque: el único flanco de #WR con dato inválido (al habilitar el
        // buffer de control) debe caer en 0xFFFF, fuera de MBC5/Flash/FRAM.
        wr_x_arranque = cart.n_wr_x;
        if (wr_x_arranque > 1 || (wr_x_arranque == 1 && cart.ult_wr_x_addr !== 16'hFFFF))
            error("escritura espuria de arranque fuera de 0xFFFF");
        $display("Arranque: %0d escritura(s) espuria(s), direccion %04h", wr_x_arranque, cart.ult_wr_x_addr);
        $display("Reloj de simulacion %0.1f ns; espera Flash = %0d ciclos", T_CLK, `FLASH_WAIT_CYCLES);

        // ---- F1: banco 0, directo (sin ROMB) ----
        e = errores + checker.errores; foto;
        leer_flash("F1 banco 0", 23'h000000);
        leer_flash("F1 banco 0", 23'h000007);     // adr[1:0] se ignoran
        leer_flash("F1 banco 0", 23'h003FFC);
        esperar_romb("F1 banco 0", 0);
        if (checker.n_wr != c_wr) error("F1: hubo pulsos de #WR leyendo el banco 0");
        reportar("F1 banco 0 directo", e);

        // ---- F2: banco 1, ROMB se escribe una vez ----
        e = errores + checker.errores; foto;
        leer_flash("F2 banco 1", 23'h004000);
        esperar_romb("F2 banco 1 (1a)", 1);
        foto;
        leer_flash("F2 banco 1", 23'h007FFC);
        leer_flash("F2 banco 1", 23'h005550);
        esperar_romb("F2 banco 1 (cache)", 0);
        reportar("F2 banco 1 y cache de ROMB", e);

        // ---- F3: bancos con el bit 8 y extremos ----
        e = errores + checker.errores;
        foto; leer_flash("F3 banco 2",   {9'd2,   14'h0000}); esperar_romb("F3 banco 2", 1);
        foto; leer_flash("F3 banco 255", {9'd255, 14'h1234}); esperar_romb("F3 banco 255", 1);
        foto; leer_flash("F3 banco 256", {9'd256, 14'h0000}); esperar_romb("F3 banco 256", 1);
        foto; leer_flash("F3 banco 300", {9'd300, 14'h2468}); esperar_romb("F3 banco 300", 1);
        foto; leer_flash("F3 banco 511", 23'h7FFFFC);         esperar_romb("F3 banco 511", 1);
        reportar("F3 bancos 2/255/256/300/511", e);

        // ---- F4: el banco 0 no altera el cache de ROMB ----
        e = errores + checker.errores; foto;
        leer_flash("F4 banco 0", 23'h000100);
        leer_flash("F4 banco 511", 23'h7FC000);
        esperar_romb("F4 banco 0 / 511", 0);
        reportar("F4 banco 0 entre accesos a 511", e);

        // ---- F5: la Flash es solo lectura ----
        e = errores + checker.errores; foto;
        q2 = cart.romb;
        wb_write(24'h000100, 32'hDEADBEEF, 4'hF);
        wb_write(24'h002000, 32'h00000007, 4'hF);  // offset del registro ROMB0
        wb_write(24'h7FFFFC, 32'h12345678, 4'h3);
        if (checker.n_wr != c_wr) error("F5: escribir en Flash genero pulsos de #WR");
        if (cart.romb !== q2[8:0]) error("F5: escribir en Flash cambio ROMB del MBC5");
        leer_flash("F5 tras escritura", 23'h000100);
        reportar("F5 escritura a Flash ignorada", e);

        // ---- M1: escrituras FRAM (palabra, byte, media palabra) ----
        e = errores + checker.errores; foto;
        wb_write(24'h800010, 32'hDEADBEEF, 4'b1111);
        revisar_byte("M1 palabra", 17'h00010, 8'hEF);
        revisar_byte("M1 palabra", 17'h00011, 8'hBE);
        revisar_byte("M1 palabra", 17'h00012, 8'hAD);
        revisar_byte("M1 palabra", 17'h00013, 8'hDE);
        wb_write(24'h80A005, 32'h5A5A5A5A, 4'b0010);            // banco 5
        revisar_byte("M1 byte", 17'h0A004, fram_patron(17'h0A004));
        revisar_byte("M1 byte", 17'h0A005, 8'h5A);
        revisar_byte("M1 byte", 17'h0A006, fram_patron(17'h0A006));
        wb_write(24'h81FFFE, 32'hBEEF0000, 4'b1100);            // banco 15, final
        revisar_byte("M1 media", 17'h1FFFD, fram_patron(17'h1FFFD));
        revisar_byte("M1 media", 17'h1FFFE, 8'hEF);
        revisar_byte("M1 media", 17'h1FFFF, 8'hBE);
        if (cart.n_fram_w - c_fw != 7) error("M1: numero de escrituras a la FRAM");
        if (cart.ramg !== 8'h00) error("M1: RAMG queda habilitada");
        esperar_romb("M1 FRAM no toca ROMB", 0);
        reportar("M1 escrituras FRAM", e);

        // ---- M2: lecturas FRAM ----
        e = errores + checker.errores;
        leer_fram("M2 palabra", 17'h00010, 32'hDEADBEEF);
        leer_fram("M2 byte",    17'h0A004, fram_word(17'h0A004));
        leer_fram("M2 media",   17'h1FFFC, {8'hBE, 8'hEF, fram_patron(17'h1FFFD), fram_patron(17'h1FFFC)});
        leer_fram("M2 inicial", 17'h0F0F0, fram_word(17'h0F0F0));
        reportar("M2 lecturas FRAM", e);

        // ---- M3: los 16 bancos de la FRAM (128 KB) ----
        e = errores + checker.errores;
        for (b = 0; b < 16; b = b + 1)
            wb_write({7'h40, b[3:0], 13'h0ABC}, {8'hC0 + b[7:0], 8'h11, 8'h22, b[7:0]}, 4'hF);
        for (b = 0; b < 16; b = b + 1)
            leer_fram("M3 banco", {b[3:0], 13'h0ABC}, {8'hC0 + b[7:0], 8'h11, 8'h22, b[7:0]});
        reportar("M3 los 16 bancos de FRAM", e);

        // ---- X1: Flash y FRAM intercalados ----
        e = errores + checker.errores;
        foto; leer_flash("X1 banco 300", {9'd300, 14'h0010}); esperar_romb("X1 300", 1);
        leer_fram("X1 FRAM", 17'h00010, 32'hDEADBEEF);
        wb_write(24'h800020, 32'hCAFEBABE, 4'hF);
        foto; leer_flash("X1 banco 300 otra vez", {9'd300, 14'h0020}); esperar_romb("X1 cache", 0);
        leer_fram("X1 FRAM", 17'h00020, 32'hCAFEBABE);
        reportar("X1 Flash/FRAM intercalados", e);

        // ---- X2: back-to-back (stb no baja entre transacciones) ----
        e = errores + checker.errores;
        @(posedge clk);
        wb_adr <= 24'h000010; wb_we <= 1'b0; wb_sel <= 4'hF; wb_cyc <= 1'b1; wb_stb <= 1'b1;
        wb_ciclo(q);
        wb_adr <= 24'h800020;                     // nueva petición sin soltar stb
        wb_ciclo(q2);
        wb_cyc <= 1'b0; wb_stb <= 1'b0;
        if (q  !== flash_word(23'h000010)) error("X2: primera lectura");
        if (q2 !== 32'hCAFEBABE)           error("X2: segunda lectura");
        reportar("X2 back-to-back", e);

        // ---- X3: escritura FRAM con sel = 0 ----
        e = errores + checker.errores; foto;
        wb_write(24'h800030, 32'hFFFFFFFF, 4'b0000);
        if (checker.n_wr != c_wr) error("X3: sel = 0 genero actividad en el bus");
        reportar("X3 escritura con sel = 0", e);

        // ---- T1: un word por cada uno de los 512 bancos de la Flash ----
        e = errores + checker.errores;
        for (b = 0; b < 512; b = b + 1) begin
            a = {b[8:0], 14'h0000} | ((b * 52) & 14'h3FFC);
            leer_flash("T1 barrido", a);
        end
        reportar("T1 los 512 bancos de Flash (8 MB)", e);

`ifndef RAPIDO
        // ---- T2: imagen GB completa del banco 0 (calculadora) ----
        e = errores + checker.errores;
        for (i = 0; i < 16384; i = i + 4)
            leer_flash("T2 imagen", i[22:0]);
        reportar("T2 banco 0 completo (16 KB)", e);
`endif

        repeat (20) @(posedge clk);
        if (n_ack != n_trans) begin
            errores = errores + 1;
            $display("ack contados %0d, transacciones %0d", n_ack, n_trans);
        end
        if (cart.n_wr_x != wr_x_arranque) error("hubo escrituras con dato desconocido");
        if (cart.n_wr_otro != 0) error("hubo escrituras fuera de registros MBC5 / FRAM");

        errores = errores + checker.errores;
        $display("Transacciones Wishbone: %0d, ack: %0d", n_trans, n_ack);
        if (errores == 0) begin
            $display("RESULTADO cart_ctrl_wb_TB: PASA");
            $finish;
        end else begin
            $display("RESULTADO cart_ctrl_wb_TB: FALLA (%0d errores)", errores);
            $fatal(1);
        end
    end

endmodule
