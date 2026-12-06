`timescale 1ns/1ps
// FEMTORV WB BRIDGE: bus mem_* del FemtoRV -> maestro Wishbone classic.
//
// Mismo comportamiento que el adaptador del FemtoRV en LiteX
// (litex/soc/cores/cpu/femtorv/core.py): la petición (mem_rstrb o mem_wmask,
// un ciclo) se registra y se sostiene cyc/stb hasta ack; sel = 1111 en
// lecturas y = mem_wmask en escrituras. mem_*busy = 1 desde el ciclo
// siguiente a la petición hasta que llega el dato.
//
// Solo para el SoC de prueba sin LiteX (test/SOC_wb.v).
// Dos bloques de estado + salidas Moore con valores por defecto.

module femtorv_wb_bridge (
    input  wire        clk,
    input  wire        rst,
    // FemtoRV (ya filtrado por el selector de dirección)
    input  wire        sel_i,          // la dirección pertenece al esclavo
    input  wire [31:0] mem_addr,
    input  wire [31:0] mem_wdata,
    input  wire [3:0]  mem_wmask,
    input  wire        mem_rstrb,
    output wire [31:0] mem_rdata,
    output reg         mem_busy,
    // Wishbone (maestro)
    output reg         wb_cyc,
    output reg         wb_stb,
    output reg         wb_we,
    output reg  [3:0]  wb_sel,
    output reg  [31:0] wb_adr,
    output reg  [31:0] wb_dat_w,
    input  wire        wb_ack,
    input  wire [31:0] wb_dat_r
);

    localparam ESPERA = 1'b0;
    localparam ACK    = 1'b1;

    reg        state, next_state;
    reg [31:0] rdata;

    wire pide = sel_i && (mem_rstrb || (mem_wmask != 4'd0));

    // 1) Registro de estado y de la petición
    always @(posedge clk) begin
        if (rst) begin
            state    <= ESPERA;
            wb_adr   <= 32'd0;
            wb_dat_w <= 32'd0;
            wb_sel   <= 4'd0;
            wb_we    <= 1'b0;
            rdata    <= 32'd0;
        end else begin
            state <= next_state;
            if (state == ESPERA && pide) begin
                wb_adr   <= mem_addr;
                wb_dat_w <= mem_wdata;
                wb_we    <= (mem_wmask != 4'd0);
                wb_sel   <= (mem_wmask != 4'd0) ? mem_wmask : 4'hF;
            end
            if (state == ACK && wb_ack)
                rdata <= wb_dat_r;
        end
    end

    // 2) Estado siguiente
    always @(*) begin
        next_state = state;
        case (state)
            ESPERA: if (pide)   next_state = ACK;
            ACK:    if (wb_ack) next_state = ESPERA;
            default:            next_state = ESPERA;
        endcase
    end

    // 3) Salidas
    always @(*) begin
        wb_cyc   = 1'b0;
        wb_stb   = 1'b0;
        mem_busy = 1'b0;
        if (state == ACK) begin
            wb_cyc   = 1'b1;
            wb_stb   = 1'b1;
            mem_busy = !wb_ack;
        end
    end

    // Dato inmediato en el ciclo de ack, luego el registrado (como LiteX)
    assign mem_rdata = (state == ACK && wb_ack) ? wb_dat_r : rdata;

endmodule
