`timescale 1ns/1ps
// Buffers de la consola entre la FPGA y el conector del cartucho
// (solo simulación).
//
//   Control (TXB0104, OE = pin 48): con OE = 0 las salidas quedan en alta
//   impedancia y los divisores resistivos del cartucho llevan #WR / #RD / #CS
//   a 0 (mismo modelo que fram_controller_tb.v líneas 77-80).
//   Datos (SN74LVC8T245, DIR = pin 59): DIR = 1 cartucho -> FPGA,
//   DIR = 0 FPGA -> cartucho (fram_fsm.v líneas 57-60).

module console_buffers (
    input  wire       cmd_oe,
    input  wire       data_dir,
    input  wire       wr_n,
    input  wire       rd_n,
    input  wire       cs_n,
    output wire       c_wr_n,
    output wire       c_rd_n,
    output wire       c_cs_n,
    inout  wire [7:0] d_fpga,
    inout  wire [7:0] d_cart
);

    assign c_wr_n = cmd_oe ? wr_n : 1'b0;
    assign c_rd_n = cmd_oe ? rd_n : 1'b0;
    assign c_cs_n = cmd_oe ? cs_n : 1'b0;

    assign d_cart = (data_dir === 1'b0) ? d_fpga : 8'bz;
    assign d_fpga = (data_dir === 1'b1) ? d_cart : 8'bz;

endmodule
