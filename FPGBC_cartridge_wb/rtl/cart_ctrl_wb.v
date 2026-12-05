`timescale 1ns/1ps
// Controlador unificado del cartucho FPGBC: esclavo Wishbone (classic) que
// lee toda la Flash S29GL064N (8 MB) y lee / escribe toda la FRAM FM28V100
// (128 KB) del cartucho MBC5.
//
// Módulo superior estructural: solo instancia bloques del data path.
//
// Mapa (wb_adr_i = dirección de BYTE dentro de una ventana de 16 MB):
//   0x000000 - 0x7FFFFF  Flash, solo lectura (las escrituras se reconocen y
//                        se ignoran). Banco = adr[22:14]. El banco 0 se lee
//                        directo en 0x0000-0x3FFF; los bancos 1..511 por la
//                        ventana 0x4000-0x7FFF tras escribir ROMB (0x2000 /
//                        0x3000) si el banco cambió.
//   0x800000 - 0x81FFFF  FRAM, lectura / escritura (wb_sel = carriles).
//                        El controlador FRAM escribe RAMB (0x4000) y RAMG
//                        (0x0000) por sí mismo. 0x820000-0xFFFFFF son alias.
//
// Bloques validados que se reutilizan sin modificar:
//   rtl/cart_flash/*       (cart_memory y su lector, equipo Flash)
//   rtl/fram_controller/*  (fram_controller, fram_timer, fram_dq_tri, equipo FRAM)

`include "constantes_tiempo.vh"
`include "cart_defs.vh"

module cart_ctrl_wb #(
    parameter integer FLASH_WAIT_CYCLES = `FLASH_WAIT_CYCLES
) (
    input  wire        clk,
    input  wire        rst,             // activo en alto, síncrono
    // Wishbone (esclavo)
    input  wire        wb_cyc_i,
    input  wire        wb_stb_i,
    input  wire        wb_we_i,
    input  wire [3:0]  wb_sel_i,
    input  wire [23:0] wb_adr_i,
    input  wire [31:0] wb_dat_i,
    output wire        wb_ack_o,
    output wire [31:0] wb_dat_o,
    // Cartucho (vía buffers de la consola)
    output wire [15:0] cart_addr,
    inout  wire [7:0]  cart_data,
    output wire        cart_clk,
    output wire        cart_wr_n,
    output wire        cart_rd_n,
    output wire        cart_cs_n,
    output wire        cart_ctrl_oe,    // pin 48: OE del buffer de control
    output wire        cart_data_dir    // pin 59: DIR del buffer de datos
);

    // ---------------- Señales internas ----------------
    wire        init;               // rst + arranque del bus: reset interno
    // decodificador
    wire        is_fram, wr_ignore, rom_win;
    wire [8:0]  rom_bank;
    wire [13:0] flash_addr;
    wire [16:0] fram_addr;
    wire [3:0]  fram_wmask;
    // FSM Wishbone
    wire [1:0]  owner;
    wire        romb_go, flash_rd, fram_rstrb, fram_wr_go, ld_flash, ld_fram;
    // ROMB
    wire        banco_cambia, romb_done, romb_bank_ld, romb_reg_hi;
    wire        romb_tmr_ld, romb_tmr_done;
    wire [2:0]  romb_tmr_sel;
    wire        romb_wr_n, romb_d_oe, romb_dir, romb_d_oe_pin;
    wire [15:0] romb_addr;
    wire [7:0]  romb_data;
    wire [7:0]  romb_d_in_nc;
    // lector Flash
    wire [31:0] flash_rdata;
    wire        flash_busy, flash_re;
    wire [15:0] flash_cart_addr;
    // FRAM
    wire [31:0] fram_rdata;
    wire        fram_rbusy, fram_wbusy;
    wire [15:0] fram_cart_addr;
    wire        fram_wr_n, fram_rd_n, fram_cs_n, fram_cmd_oe, fram_data_dir;

    // ---------------- Arranque del bus ----------------
    cart_bus_init u_init (
        .clk  (clk),
        .rst  (rst),
        .init (init)
    );

    // ---------------- Lado Wishbone ----------------
    wb_req_decoder u_decoder (
        .wb_adr     (wb_adr_i),
        .wb_we      (wb_we_i),
        .wb_sel     (wb_sel_i),
        .fram_wr_go (fram_wr_go),
        .is_fram    (is_fram),
        .wr_ignore  (wr_ignore),
        .rom_bank   (rom_bank),
        .rom_win    (rom_win),
        .flash_addr (flash_addr),
        .fram_addr  (fram_addr),
        .fram_wmask (fram_wmask)
    );

    wb_slave_fsm u_wb_fsm (
        .clk          (clk),
        .rst          (init),
        .wb_cyc       (wb_cyc_i),
        .wb_stb       (wb_stb_i),
        .wb_we        (wb_we_i),
        .wb_ack       (wb_ack_o),
        .is_fram      (is_fram),
        .wr_ignore    (wr_ignore),
        .rom_win      (rom_win),
        .banco_cambia (banco_cambia),
        .romb_done    (romb_done),
        .flash_busy   (flash_busy),
        .fram_rbusy   (fram_rbusy),
        .fram_wbusy   (fram_wbusy),
        .owner        (owner),
        .romb_go      (romb_go),
        .flash_rd     (flash_rd),
        .fram_rstrb   (fram_rstrb),
        .fram_wr_go   (fram_wr_go),
        .ld_flash     (ld_flash),
        .ld_fram      (ld_fram)
    );

    wb_rdata_reg u_rdata (
        .clk         (clk),
        .rst         (init),
        .ld_flash    (ld_flash),
        .ld_fram     (ld_fram),
        .flash_rdata (flash_rdata),
        .fram_rdata  (fram_rdata),
        .wb_dat_o    (wb_dat_o)
    );

    // ---------------- Banco de ROM (MBC5 ROMB) ----------------
    rom_bank_reg u_romb_reg (
        .clk          (clk),
        .rst          (init),
        .banco        (rom_bank),
        .bank_ld      (romb_bank_ld),
        .banco_cambia (banco_cambia)
    );

    rom_bank_fsm u_romb_fsm (
        .clk      (clk),
        .rst      (init),
        .go       (romb_go),
        .tmr_done (romb_tmr_done),
        .tmr_ld   (romb_tmr_ld),
        .tmr_sel  (romb_tmr_sel),
        .reg_hi   (romb_reg_hi),
        .wr_n     (romb_wr_n),
        .d_oe     (romb_d_oe),
        .data_dir (romb_dir),
        .bank_ld  (romb_bank_ld),
        .done     (romb_done)
    );

    fram_timer u_romb_timer (           // bloque validado, reutilizado
        .clk      (clk),
        .blk_rst  (init),
        .tmr_ld   (romb_tmr_ld),
        .tmr_sel  (romb_tmr_sel),
        .tmr_done (romb_tmr_done)
    );

    rom_bank_mux u_romb_mux (
        .reg_hi (romb_reg_hi),
        .banco  (rom_bank),
        .addr   (romb_addr),
        .data   (romb_data)
    );

    fram_dq_tri u_romb_dq (             // bloque validado, reutilizado
        .d_out (romb_data),
        .d_oe  (romb_d_oe_pin),
        .d     (cart_data),
        .d_in  (romb_d_in_nc)
    );

    // ---------------- Lector Flash (validado) ----------------
    cart_memory #(
        .WAIT_CYCLES (FLASH_WAIT_CYCLES)
    ) u_flash (
        .clk         (clk),
        .reset       (init),
        .cs          (flash_rd),
        .rd          (flash_rd),
        .addr        (flash_addr),
        .d_out       (flash_rdata),
        .rbusy       (flash_busy),
        .cart_data   (cart_data),
        .cart_addr   (flash_cart_addr),
        .read_enable (flash_re)
    );

    // ---------------- Controlador FRAM (validado) ----------------
    fram_controller u_fram (
        .clk       (clk),
        .rst       (init),
        .mem_addr  (fram_addr),
        .mem_wdata (wb_dat_i),
        .mem_wmask (fram_wmask),
        .mem_rstrb (fram_rstrb),
        .mem_rdata (fram_rdata),
        .mem_rbusy (fram_rbusy),
        .mem_wbusy (fram_wbusy),
        .addr      (fram_cart_addr),
        .d         (cart_data),
        .wr_n      (fram_wr_n),
        .rd_n      (fram_rd_n),
        .cs_n      (fram_cs_n),
        .cmd_oe    (fram_cmd_oe),
        .data_dir  (fram_data_dir)
    );

    // ---------------- Pines del cartucho ----------------
    cart_pin_mux u_pins (
        .rst             (rst),
        .init            (init),
        .owner           (owner),
        .rom_win         (rom_win),
        .flash_cart_addr (flash_cart_addr),
        .flash_re        (flash_re),
        .romb_addr       (romb_addr),
        .romb_wr_n       (romb_wr_n),
        .romb_d_oe       (romb_d_oe),
        .romb_dir        (romb_dir),
        .fram_addr       (fram_cart_addr),
        .fram_wr_n       (fram_wr_n),
        .fram_rd_n       (fram_rd_n),
        .fram_cs_n       (fram_cs_n),
        .fram_cmd_oe     (fram_cmd_oe),
        .fram_data_dir   (fram_data_dir),
        .cart_addr       (cart_addr),
        .cart_wr_n       (cart_wr_n),
        .cart_rd_n       (cart_rd_n),
        .cart_cs_n       (cart_cs_n),
        .cart_ctrl_oe    (cart_ctrl_oe),
        .cart_data_dir   (cart_data_dir),
        .romb_d_oe_pin   (romb_d_oe_pin),
        .cart_clk        (cart_clk)
    );

endmodule
