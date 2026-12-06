`timescale 1ns/1ps
// Verificador del bus del cartucho (solo simulación).
//
// Revisa, del lado del cartucho, las reglas del ciclo de bus que usan
// fram_fsm.v y rom_bank_fsm.v. Los mínimos se expresan en ciclos de
// times.vh (FRAM_CYCLES) multiplicados por el periodo real de la simulación
// T_CLK: así la regla es la misma a 40 MHz (placa) o 50 MHz (always #10).

`include "times.vh"

module cart_bus_checker #(
    parameter real T_CLK = 20.0
) (
    input  wire        clk,
    input  wire        en,          // 1 = verificar (fuera de reset)
    input  wire [15:0] addr,
    input  wire        wr_n,        // ya del lado del cartucho
    input  wire        rd_n,
    input  wire        cs_n,
    input  wire        data_dir,
    input  wire [7:0]  d_cart,
    input  wire        fpga_d_oe,   // la FPGA maneja su lado del bus
    input  wire        cart_oe      // el cartucho maneja su lado del bus
);

    localparam real EPS  = 0.001;
    localparam real T_SU  = `FRAM_CYCLES(`FRAM_T_SU_NS)  * T_CLK;
    localparam real T_WP  = `FRAM_CYCLES(`FRAM_T_WP_NS)  * T_CLK;
    localparam real T_ACC = `FRAM_CYCLES(`FRAM_T_ACC_NS) * T_CLK;

    integer errores = 0;
    integer n_wr = 0;              // pulsos de #WR vistos

    real t_addr = 0.0, t_wr_fall = 0.0, t_rd_fall = 0.0, t_cs_fall = 0.0;

    task error;
        input [8*72:1] msg;
        begin
            errores = errores + 1;
            $display("[%0t] BUS ERROR: %0s", $realtime, msg);
        end
    endtask

    // Los cambios se confirman 10 ps después: así se ignoran los glitches de
    // ancho cero que produce un always @(*) con valores por defecto (solo
    // existen en simulación).
    localparam real T_FILTRO = 0.01;
    reg [15:0] addr_ok = 16'hxxxx;
    reg [7:0]  d_ok    = 8'hxx;

    always @(addr) begin
        #(T_FILTRO);
        if (addr !== addr_ok) begin
            if (en && (!wr_n || !rd_n)) error("ADDR cambia con #WR o #RD activos");
            t_addr  = $realtime - T_FILTRO;
            addr_ok = addr;
        end
    end

    always @(negedge cs_n) begin
        if (en && addr[15:13] != 3'b101) error("#CS en bajo fuera de 0xA000-0xBFFF");
        t_cs_fall = $realtime;
    end

    always @(negedge wr_n) begin
        if (en) begin
            if (!rd_n) error("#WR y #RD activos a la vez");
            if (($realtime - t_addr) < T_SU - EPS) error("ADDR estable menos de T_SU antes de #WR");
        end
        t_wr_fall = $realtime;
    end

    always @(posedge wr_n) begin
        if (en) begin
            n_wr = n_wr + 1;
            if (($realtime - t_wr_fall) < T_WP - EPS) error("pulso #WR menor que T_WP");
            if (^d_cart === 1'bx) error("dato desconocido al subir #WR");
        end
    end

    always @(d_cart) begin
        #(T_FILTRO);
        if (d_cart !== d_ok) begin
            if (en && !wr_n) error("el dato cambia con #WR en bajo");
            d_ok = d_cart;
        end
    end

    always @(negedge rd_n) begin
        if (en && !wr_n) error("#RD y #WR activos a la vez");
        if (en && !cs_n && ($realtime - t_cs_fall) < T_SU - EPS)
            error("#CS activo menos de T_SU antes de #RD (FRAM)");
        t_rd_fall = $realtime;
    end

    always @(posedge rd_n)
        if (en && !cs_n && ($realtime - t_rd_fall) < T_ACC - EPS)
            error("#RD en bajo menos de T_ACC (FRAM)");

    // Choques en el bus de datos: se muestrea 1 ns después de cada flanco
    // (las salidas de las FSM ya se asentaron), como fram_controller_tb.v.
    always @(posedge clk or negedge clk) begin
        #1;
        if (en && fpga_d_oe && data_dir !== 1'b0)
            error("choque: la FPGA maneja D con DIR = cartucho->FPGA");
        if (en && cart_oe && data_dir === 1'b0)
            error("choque: cartucho y buffer manejan el bus del cartucho");
    end

endmodule
