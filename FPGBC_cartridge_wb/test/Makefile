# Prueba en placa SIN LiteX: calculadora del profesor leyendo el cartucho por
# el controlador unificado (SOC_wb.v). Usa los núcleos de min_soc del repo de
# la consola (CPU, UART, BRAM, raíz, bin2bcd, bcd2bin) sin copiarlos.
#
#   make sim_bridge   testbench del puente FemtoRV -> Wishbone
#   make sim_calc     calculadora completa en simulación (2+3, 7*6, 9/3, raíz)
#   make check_synth  síntesis rápida (yosys)
#   make build        bitstream out/SOC_wb.fs
#   make load         carga en SRAM de la FPGA (openFPGALoader, ft232RL)
#
# Herramientas: entorno pixi de FPGBC_digital_UN (pixi shell) o PATH.

CONSOLA  ?= $(abspath ../../../repo_consola/FPGBC_digital_UN)
MIN_SOC  ?= $(CONSOLA)/test/env/min_soc
PIXI_BIN ?= $(CONSOLA)/.pixi/envs/default/bin

IVERILOG ?= $(if $(wildcard $(PIXI_BIN)/iverilog),$(PIXI_BIN)/iverilog,iverilog)
VVP      ?= $(if $(wildcard $(PIXI_BIN)/vvp),$(PIXI_BIN)/vvp,vvp)
YOSYS    ?= $(if $(wildcard $(PIXI_BIN)/yosys),$(PIXI_BIN)/yosys,yosys)
NEXTPNR  ?= nextpnr-himbaechel-gowin
PACK     ?= gowin_pack
LOADER   ?= openFPGALoader
PYTHON   ?= python3
FTDI_SERIAL ?=
JTAG_FREQ   ?= 1000000

RTL   := ../rtl
SIM   := ../sim
BUILD := out
TOP   := SOC_wb

CORES := \
	$(MIN_SOC)/cores/cpu/femtorv32_quark_un_irq.v \
	$(MIN_SOC)/cores/uart/perip_uart.v $(MIN_SOC)/cores/uart/uart.v \
	$(MIN_SOC)/cores/bram/bram.v \
	$(MIN_SOC)/cores/bin2bcd/add_sub_c2.v $(MIN_SOC)/cores/bin2bcd/bin2bcd.v \
	$(MIN_SOC)/cores/bin2bcd/mux2.v $(MIN_SOC)/cores/bin2bcd/count.v \
	$(MIN_SOC)/cores/bin2bcd/ctrl_b2b.v $(MIN_SOC)/cores/bin2bcd/perip_bin2bcd.v \
	$(MIN_SOC)/cores/bin2bcd/lsr4.v $(MIN_SOC)/cores/bin2bcd/reg_msb.v \
	$(MIN_SOC)/cores/bcd2bin/bcd2bin.v $(MIN_SOC)/cores/bcd2bin/perip_bcd2bin.v \
	$(MIN_SOC)/cores/bcd2bin/rsr4.v \
	$(MIN_SOC)/cores/sqrt_ASM/perip_sqrt.v $(MIN_SOC)/cores/sqrt_ASM/sqrt.v \
	$(MIN_SOC)/cores/sqrt_ASM/control.v $(MIN_SOC)/cores/sqrt_ASM/count.v \
	$(MIN_SOC)/cores/sqrt_ASM/lsr.v $(MIN_SOC)/cores/sqrt_ASM/lsr2.v \
	$(MIN_SOC)/cores/sqrt_ASM/addc2.v

CART := $(RTL)/wb_req_decoder.v $(RTL)/wb_slave_fsm.v $(RTL)/wb_rdata_reg.v \
	$(RTL)/rom_bank_reg.v $(RTL)/rom_bank_fsm.v $(RTL)/rom_bank_mux.v \
	$(RTL)/cart_pin_mux.v $(RTL)/cart_bus_init.v $(RTL)/cart_ctrl_wb.v \
	$(wildcard $(RTL)/cart_flash/*.v) $(wildcard $(RTL)/fram_controller/*.v)

SOURCES := $(CORES) $(CART) femtorv_wb_bridge.v $(TOP).v
MODELS  := $(SIM)/models/cart_model.v $(SIM)/models/console_buffers.v
INC     := -I$(RTL) -I$(RTL)/fram_controller -I$(SIM)/models
GB_HEX  := $(BUILD)/firmware_mbc5.hex

.PHONY: sim_bridge sim_calc check_synth build load clean

$(BUILD):
	mkdir -p $(BUILD)

$(GB_HEX): $(SIM)/data/firmware_mbc5.gb | $(BUILD)
	$(PYTHON) $(SIM)/gb2hex.py $< $@ 16384

sim_bridge: | $(BUILD)
	$(IVERILOG) -g2005 -Wall -Wno-timescale -DBENCH -s femtorv_wb_bridge_TB \
		-o $(BUILD)/bridge.vvp femtorv_wb_bridge_TB.v femtorv_wb_bridge.v
	cd $(BUILD) && $(VVP) -n bridge.vvp

sim_calc: $(GB_HEX)
	$(IVERILOG) -g2012 -Wno-timescale -DBENCH $(INC) -DGB_HEX=\"firmware_mbc5.hex\" \
		-s tb_cart_calc_wb -o $(BUILD)/calc.vvp tb_cart_calc_wb.v $(MODELS) $(SOURCES)
	cd $(BUILD) && $(VVP) -n calc.vvp

check_synth: | $(BUILD)
	$(YOSYS) -q -l $(BUILD)/check_synth.log -p 'read_verilog $(INC) $(SOURCES); synth_gowin -family gw2a -top $(TOP); check -assert'

build: $(SOURCES) $(TOP).cst $(TOP).sdc | $(BUILD)
	$(YOSYS) -q -l $(BUILD)/$(TOP)_synth.log -p 'read_verilog $(INC) $(SOURCES); synth_gowin -family gw2a -top $(TOP) -json $(BUILD)/$(TOP)_synth.json; check -assert'
	$(NEXTPNR) --device GW2AR-LV18EQ144PC8/I7 --top $(TOP) --json $(BUILD)/$(TOP)_synth.json --write $(BUILD)/$(TOP)_pnr.json --sdc $(TOP).sdc --freq 40 --vopt family=GW2A-18C --vopt cst=$(TOP).cst --seed 1 --report $(BUILD)/$(TOP)_report.json --log $(BUILD)/$(TOP)_pnr.log
	$(PACK) -d GW2A-18C -o $(BUILD)/$(TOP).fs $(BUILD)/$(TOP)_pnr.json

load:
	test -s "$(BUILD)/$(TOP).fs"
	$(LOADER) --cable ft232RL --pins TXD:CTS:RTS:RXD --freq $(JTAG_FREQ) $(if $(strip $(FTDI_SERIAL)),--ftdi-serial "$(FTDI_SERIAL)") --write-sram --bitstream $(BUILD)/$(TOP).fs

clean:
	rm -rf $(BUILD)
