// Puente SPI transparente entre el CH32V203 (SSPI) y la Flash externa (MSPI).
// Se carga temporalmente en la SRAM de la FPGA con --sspi_as_gpio y --mspi_as_gpio
// para leer, borrar y programar la SPI Flash externa (W25Q16JV) por USB-C.
module flash_bridge (
    input  wire spi_sclk,
    input  wire spi_mosi,
    input  wire spi_cs_n,
    output wire spi_miso,

    output wire flash_clk,
    output wire flash_cs_n,
    output wire flash_mosi,
    input  wire flash_miso
);

    // Mantener SCLK en bajo mientras CS_N esté inactivo (alto) para evitar
    // flancos espurios durante la transición tras DONE.
    assign flash_cs_n = spi_cs_n;
    assign flash_clk  = spi_cs_n ? 1'b0 : spi_sclk;
    assign flash_mosi = spi_mosi;
    assign spi_miso   = flash_miso;

endmodule
