# Simulación del controlador unificado del cartucho (Icarus Verilog + GTKWave).
#
#   make            todos los testbench (resumen PASA / FALLA)
#   make <TB>       un testbench, p. ej. make cart_ctrl_wb_TB
#   make wave TB=<TB>   simula y abre GTKWave
#   make rapido     cart_ctrl_wb_TB sin el barrido largo del banco 0
#   make synth      síntesis de prueba (yosys synth_gowin, GW2A)
#   make clean
#
# Herramientas: entorno pixi de FPGBC_digital_UN si existe, si no las del PATH.

PIXI_BIN ?= $(abspath ../../../repo_consola/FPGBC_digital_UN/.pixi/envs/default/bin)
IVERILOG ?= $(if $(wildcard $(PIXI_BIN)/iverilog),$(PIXI_BIN)/iverilog,iverilog)
VVP      ?= $(if $(wildcard $(PIXI_BIN)/vvp),$(PIXI_BIN)/vvp,vvp)
YOSYS    ?= $(if $(wildcard $(PIXI_BIN)/yosys),$(PIXI_BIN)/yosys,yosys)
GTKWAVE  ?= gtkwave
PYTHON   ?= python3

RTL   := ../rtl
BUILD := build

FLASH_SRC := $(wildcard $(RTL)/cart_flash/*.v)
FRAM_SRC  := $(wildcard $(RTL)/fram_controller/*.v)
NEW_SRC   := $(RTL)/wb_req_decoder.v $(RTL)/wb_slave_fsm.v $(RTL)/wb_rdata_reg.v \
             $(RTL)/rom_bank_reg.v $(RTL)/rom_bank_fsm.v $(RTL)/rom_bank_mux.v \
             $(RTL)/cart_pin_mux.v $(RTL)/cart_bus_init.v $(RTL)/cart_ctrl_wb.v
RTL_SRC   := $(NEW_SRC) $(FLASH_SRC) $(FRAM_SRC)
MODELS    := models/cart_model.v models/console_buffers.v models/cart_bus_checker.v
HEADERS   := $(RTL)/constantes_tiempo.vh $(RTL)/cart_defs.vh \
             $(RTL)/fram_controller/times.vh models/patrones.vh

GB_IMG := data/firmware_mbc5.gb
GB_HEX := $(BUILD)/firmware_mbc5.hex

IVFLAGS := -g2005 -Wall -Wno-timescale -Wno-implicit-dimensions -DBENCH \
           -I$(RTL) -I$(RTL)/fram_controller -Imodels \
           -DGB_HEX=\"$(notdir $(GB_HEX))\"   # vvp corre dentro de $(BUILD)

TBS := wb_req_decoder_TB wb_rdata_reg_TB rom_bank_reg_TB rom_bank_mux_TB \
       cart_pin_mux_TB cart_bus_init_TB rom_bank_fsm_TB wb_slave_fsm_TB \
       cart_memory_TB fram_controller_TB cart_ctrl_wb_TB

.PHONY: all $(TBS) rapido wave synth clean

all: $(GB_HEX)
	@fallas=0; for tb in $(TBS); do \
	  $(MAKE) --no-print-directory $$tb > $(BUILD)/$$tb.log 2>&1; \
	  if grep -q "PASA" $(BUILD)/$$tb.log; then echo "  PASA  $$tb"; \
	  else echo "  FALLA $$tb  (ver $(BUILD)/$$tb.log)"; fallas=1; fi; \
	done; exit $$fallas

$(BUILD):
	mkdir -p $(BUILD)

$(GB_HEX): $(GB_IMG) gb2hex.py | $(BUILD)
	$(PYTHON) gb2hex.py $(GB_IMG) $@ 16384   # banco 0 (el banco 1 de la imagen es 0xFF)

$(TBS): %: %.v $(RTL_SRC) $(MODELS) $(HEADERS) $(GB_HEX) | $(BUILD)
	$(IVERILOG) $(IVFLAGS) $(EXTRA) -s $@ -o $(BUILD)/$@.vvp $< $(MODELS) $(RTL_SRC)
	cd $(BUILD) && $(VVP) -n $@.vvp

rapido:
	$(MAKE) cart_ctrl_wb_TB EXTRA=-DRAPIDO

TB ?= cart_ctrl_wb_TB
wave: $(TB)
	$(GTKWAVE) $(BUILD)/$(TB).vcd $(wildcard $(TB).gtkw) &

synth: | $(BUILD)
	$(YOSYS) -q -l $(BUILD)/synth.log -p 'read_verilog -I$(RTL) -I$(RTL)/fram_controller $(NEW_SRC) $(FLASH_SRC) $(FRAM_SRC); synth_gowin -family gw2a -top cart_ctrl_wb; check -assert; tee -o $(BUILD)/synth_stat.txt stat'
	@grep -E "LUT|DFF|IOBUF|ALU" $(BUILD)/synth_stat.txt

clean:
	rm -rf $(BUILD)
