# Construcción del diseño digital del grabador FPGBC

.DEFAULT_GOAL := all
.DELETE_ON_ERROR:

# Herramientas de síntesis, implementación y empaquetado.
YOSYS   ?= yosys
NEXTPNR ?= nextpnr-himbaechel
PACK    ?= gowin_pack

# Configuración del dispositivo.
DEVICE       := GW2AR-LV18EQ144PC8/I7
SYNTH_FAMILY := gw2a
FAMILY       := GW2A-18C
FREQ         := 40
TOP          := cart_top

# Directorios y archivos generados.
BUILD_DIR := build

SYNTH     := $(BUILD_DIR)/$(TOP)_synth.json
PNR       := $(BUILD_DIR)/$(TOP)_pnr.json
BITSTREAM := $(BUILD_DIR)/$(TOP).fs

# Puente SPI transparente para programar la Flash externa (W25Q16JV) por USB.
BRIDGE_TOP       := flash_bridge
BRIDGE_SRC       := rtl/flash_bridge.v
BRIDGE_CST       := constraints/flash_bridge.cst
BRIDGE_SYNTH     := $(BUILD_DIR)/$(BRIDGE_TOP)_synth.json
BRIDGE_PNR       := $(BUILD_DIR)/$(BRIDGE_TOP)_pnr.json
BRIDGE_BITSTREAM := $(BUILD_DIR)/$(BRIDGE_TOP).fs

# Restricciones físicas y temporales.
CST := constraints/cart.cst
SDC := constraints/cart.sdc

# Módulos Verilog que forman el grabador.
SOURCES := \
    rtl/CARTRIDGE/BUS_CONTROL.v \
    rtl/CARTRIDGE/BUS_DATA.v \
    rtl/CARTRIDGE/BUS_TIMER.v \
    rtl/CARTRIDGE/CART_BUFFER.v \
    rtl/CARTRIDGE/CART_BUS_TOP.v \
    rtl/CARTRIDGE/CART_CONTROL.v \
    rtl/CARTRIDGE/CART_READ_DATA.v \
    rtl/CARTRIDGE/CART_STATUS.v \
    rtl/CARTRIDGE/MBC5_DATA.v \
    rtl/CARTRIDGE/NOR_DATA.v \
    rtl/CARTRIDGE/NOR_IDENTIFICATION.v \
    rtl/CARTRIDGE/NOR_POLLING.v \
    rtl/CARTRIDGE/NOR_SEQUENCE.v \
    rtl/PROTOCOL/CRC16.v \
    rtl/PROTOCOL/PROTOCOL_CONTROL.v \
    rtl/PROTOCOL/PROTOCOL_DATA.v \
    rtl/PROTOCOL/PROTOCOL_PAGE_CONTROL.v \
    rtl/PROTOCOL/PROTOCOL_PAGE_DATA.v \
    rtl/PROTOCOL/PROTOCOL_READ_CONTROL.v \
    rtl/PROTOCOL/PROTOCOL_READ_DATA.v \
    rtl/PROTOCOL/PROTOCOL_SHORT_CONTROL.v \
    rtl/PROTOCOL/PROTOCOL_SHORT_DATA.v \
    rtl/PROTOCOL/PROTOCOL_TOP.v \
    rtl/SPI/SPI_CONTROL.v \
    rtl/SPI/SPI_COUNTER.v \
    rtl/SPI/SPI_SHIFT_REG.v \
    rtl/SPI/SPI_SYNC.v \
    rtl/SPI/SPI_TOP.v \
    rtl/cart_top.v

.PHONY: all flash-bridge clean

# Objetivo principal: generar el bitstream del grabador de cartuchos.
all: $(BITSTREAM)

# Objetivo auxiliar: generar el puente SPI hacia la Flash externa de configuración.
flash-bridge: $(BRIDGE_BITSTREAM)

# Crear el directorio de resultados.
$(BUILD_DIR):
	mkdir -p "$@"

# Etapa 1: síntesis lógica.
# Convierte Verilog en recursos digitales Gowin.
$(SYNTH): $(SOURCES) Makefile | $(BUILD_DIR)
	"$(YOSYS)" -Q -T -q \
	    -l $(BUILD_DIR)/$(TOP)_synth.log \
	    -p 'read_verilog $(SOURCES); synth_gowin -family $(SYNTH_FAMILY) -top $(TOP) -json $@; check -assert; stat'

# Etapa 2: placement y routing.
# Asigna recursos físicos y comprueba la temporización.
$(PNR): $(SYNTH) $(CST) $(SDC) Makefile | $(BUILD_DIR)
	"$(NEXTPNR)" \
	    --device $(DEVICE) \
	    --top $(TOP) \
	    --json $(SYNTH) \
	    --write $@ \
	    --sdc $(SDC) \
	    --freq $(FREQ) \
	    --vopt family=$(FAMILY) \
	    --vopt cst=$(CST) \
	    --seed 1 \
	    --log $(BUILD_DIR)/$(TOP)_pnr.log

# Etapa 3: generación del bitstream.
# Los pines SSPI se reutilizan como GPIO tras configurar.
$(BITSTREAM): $(PNR) Makefile | $(BUILD_DIR)
	"$(PACK)" \
	    -d $(FAMILY) \
	    --sspi_as_gpio \
	    -o $(BUILD_DIR)/$(TOP).tmp.fs \
	    $(PNR)
	mv $(BUILD_DIR)/$(TOP).tmp.fs "$@"

# Puente SPI hacia Flash externa: síntesis, P&R y empaquetado con SSPI + MSPI como GPIO.
$(BRIDGE_SYNTH): $(BRIDGE_SRC) Makefile | $(BUILD_DIR)
	"$(YOSYS)" -Q -T -q \
	    -l $(BUILD_DIR)/$(BRIDGE_TOP)_synth.log \
	    -p 'read_verilog $(BRIDGE_SRC); synth_gowin -family $(SYNTH_FAMILY) -top $(BRIDGE_TOP) -json $@; check -assert; stat'

$(BRIDGE_PNR): $(BRIDGE_SYNTH) $(BRIDGE_CST) Makefile | $(BUILD_DIR)
	"$(NEXTPNR)" \
	    --device $(DEVICE) \
	    --top $(BRIDGE_TOP) \
	    --json $(BRIDGE_SYNTH) \
	    --write $@ \
	    --vopt family=$(FAMILY) \
	    --vopt cst=$(BRIDGE_CST) \
	    --seed 1 \
	    --log $(BUILD_DIR)/$(BRIDGE_TOP)_pnr.log

$(BRIDGE_BITSTREAM): $(BRIDGE_PNR) Makefile | $(BUILD_DIR)
	"$(PACK)" \
	    -d $(FAMILY) \
	    --sspi_as_gpio \
	    --mspi_as_gpio \
	    -o $(BUILD_DIR)/$(BRIDGE_TOP).tmp.fs \
	    $(BRIDGE_PNR)
	mv $(BUILD_DIR)/$(BRIDGE_TOP).tmp.fs "$@"

# Eliminar únicamente los resultados de compilación.
clean:
	rm -rf -- "$(BUILD_DIR)"
