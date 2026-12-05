"""Wrapper LiteX del controlador unificado del cartucho FPGBC (cart_ctrl_wb.v).

cart_ctrl_wb.v es UN solo esclavo Wishbone (direcciones de byte, adr[23]
elige Flash o FRAM). LiteX exige que las regiones sin caché estén en la zona
de I/O (>= 0x80000000), y la Flash (solo lectura, cacheable) y la FRAM
(lectura/escritura, sin caché) necesitan atributos distintos. Por eso el
wrapper presenta el mismo esclavo en dos ventanas del SoC; solo fija adr[23]:

    bus_flash: flash_origin + 0x000000 .. 0x7FFFFF  Flash 8 MB, mode="r",  cached
    bus_fram : fram_origin  + 0x00000  .. 0x1FFFF   FRAM 128 KB, mode="rw", sin caché

Con los valores por defecto se conservan las direcciones del target actual
(FPGBC_unal_target.py: Flash 0x20000000, FRAM 0x90000000).

Uso en el target:

    from cart_ctrl_wb_litex import CartridgeWB
    cart_pads = platform.request("cartridge")
    self.cartridge = CartridgeWB(platform, cart_pads)
    self.cartridge.add_to_soc(self)

Expone bus_flash / bus_fram con los mismos nombres que CartridgeMemoryController
(FPGBC_cartucho_litex), así que los add_slave existentes del target sirven igual.
"""

import os

from migen import Instance, ClockSignal, ResetSignal, Signal, Mux, Cat, Constant
from litex.gen import LiteXModule
from litex.soc.interconnect import wishbone
from litex.soc.integration.soc import SoCRegion

RTL_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "rtl"))

# Fuentes en orden: bloques nuevos, lector Flash y controlador FRAM (validados)
RTL_SOURCES = [
    "wb_req_decoder.v", "wb_slave_fsm.v", "wb_rdata_reg.v",
    "rom_bank_reg.v", "rom_bank_fsm.v", "rom_bank_mux.v",
    "cart_pin_mux.v", "cart_bus_init.v", "cart_ctrl_wb.v",
    "cart_flash/cart_memory.v", "cart_flash/arreglobitscpu.v",
    "cart_flash/controller.v", "cart_flash/rcv_data_register.v",
    "cart_flash/byte_counter.v", "cart_flash/byte_comparator.v",
    "cart_flash/address_generator.v",
    "fram_controller/fram_controller.v", "fram_controller/fram_fsm.v",
    "fram_controller/fram_timer.v", "fram_controller/fram_byte_counter.v",
    "fram_controller/fram_req_reg.v", "fram_controller/fram_addr_mapper.v",
    "fram_controller/fram_addr_out.v", "fram_controller/fram_bank_selector.v",
    "fram_controller/fram_data_reg.v", "fram_controller/fram_dq_mux.v",
    "fram_controller/fram_dq_tri.v",
]

FLASH_SIZE = 0x0080_0000         # 8 MB   -> adr[23] = 0, adr[22:0]
FRAM_SIZE = 0x0002_0000          # 128 KB -> adr[23] = 1, adr[16:0]


class CartridgeWB(LiteXModule):
    """Esclavo Wishbone (classic, 32 bits, direcciones de byte) del cartucho."""

    def __init__(self, platform, pads, flash_wait_cycles=None):
        # flash_wait_cycles: None = valor de rtl/constantes_tiempo.vh (400 ns a
        # 40 MHz = 16 ciclos, como el target actual). Si se da, sobrescribe el
        # parámetro FLASH_WAIT_CYCLES de cart_ctrl_wb (p. ej. otro reloj).
        params = {}
        if flash_wait_cycles is not None:
            params["p_FLASH_WAIT_CYCLES"] = int(flash_wait_cycles)

        # Direcciones de BYTE: el SoC convierte su dirección de palabra a byte
        # (bus_addressing_convert) y adr[1:0] llegan en 0.
        self.bus_flash = wishbone.Interface(data_width=32, address_width=23, addressing="byte")
        self.bus_fram  = wishbone.Interface(data_width=32, address_width=17, addressing="byte")

        # Un solo maestro (FemtoRV): el decodificador del SoC activa como mucho
        # un cyc a la vez, así que basta elegir por bus_fram.cyc.
        fram = self.bus_fram.cyc
        cyc, stb, we = Signal(), Signal(), Signal()
        sel, adr     = Signal(4), Signal(24)
        dat_w, dat_r = Signal(32), Signal(32)
        ack          = Signal()
        self.comb += [
            cyc.eq(self.bus_flash.cyc | self.bus_fram.cyc),
            stb.eq(Mux(fram, self.bus_fram.stb,   self.bus_flash.stb)),
            we.eq( Mux(fram, self.bus_fram.we,    self.bus_flash.we)),
            sel.eq(Mux(fram, self.bus_fram.sel,   self.bus_flash.sel)),
            dat_w.eq(Mux(fram, self.bus_fram.dat_w, self.bus_flash.dat_w)),
            adr.eq(Mux(fram,
                       Cat(self.bus_fram.adr,  Constant(0, 6), Constant(1, 1)),
                       Cat(self.bus_flash.adr, Constant(0, 1)))),
            self.bus_flash.dat_r.eq(dat_r),
            self.bus_fram.dat_r.eq(dat_r),
            self.bus_flash.ack.eq(ack & ~fram),
            self.bus_fram.ack.eq(ack & fram),
        ]

        self.specials += Instance("cart_ctrl_wb",
            **params,
            i_clk           = ClockSignal("sys"),
            i_rst           = ResetSignal("sys"),
            i_wb_cyc_i      = cyc,
            i_wb_stb_i      = stb,
            i_wb_we_i       = we,
            i_wb_sel_i      = sel,
            i_wb_adr_i      = adr,
            i_wb_dat_i      = dat_w,
            o_wb_ack_o      = ack,
            o_wb_dat_o      = dat_r,
            o_cart_addr     = pads.addr,
            io_cart_data    = pads.data,
            o_cart_clk      = pads.clk,
            o_cart_wr_n     = pads.wr_n,
            o_cart_rd_n     = pads.rd_n,
            o_cart_cs_n     = pads.cs_n,
            o_cart_ctrl_oe  = pads.cmd_oe,
            o_cart_data_dir = pads.data_dir,
        )

        platform.add_verilog_include_path(RTL_DIR)
        platform.add_verilog_include_path(os.path.join(RTL_DIR, "fram_controller"))
        for src in RTL_SOURCES:
            platform.add_source(os.path.join(RTL_DIR, src))

    def add_to_soc(self, soc, flash_origin=0x2000_0000, fram_origin=0x9000_0000,
                   name="cart"):
        """Registra las ventanas Flash (cacheable) y FRAM (sin caché, zona I/O)."""
        soc.bus.add_slave(
            name   = f"{name}_flash",
            slave  = self.bus_flash,
            region = SoCRegion(origin=flash_origin, size=FLASH_SIZE, mode="r", cached=True),
        )
        soc.bus.add_slave(
            name   = f"{name}_fram",
            slave  = self.bus_fram,
            region = SoCRegion(origin=fram_origin, size=FRAM_SIZE, mode="rw", cached=False),
        )
