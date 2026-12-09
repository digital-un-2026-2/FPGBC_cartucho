`timescale 1ns / 1ps

module mbc5_controller (

    input wire        RD,   // Señal (Lectura) activa en bajo
    input wire        WR,   // Señal (Escritura) activa en bajo
    input wire        CS,   // Señal (Chip Select de RAM) activa en bajo
    input wire [15:8] ADDR, // Solo requerimos de A8 y A12-A15 según lo obtenido en el esquemático
    
    // Bus de datos bidireccional conectado al transceptor LJ245A (Lado 3.3V)
    inout wire [7:0]  DATA,
    
    // Señales de Control de Periféricos y Transceptor
    output wire       DATA_DIR,    // Control DIR de U4 (0 = B->A lectura GB, 1 = A->B escritura GB)
    output wire       ROM_CE_N,    // Chip Enable de la Flash ROM (Activo en bajo)
    output wire       RAM_CE_N,    // Chip Enable de la FRAM (Activo en bajo)
    
    // Buses de Direcciones Extendidos generados por el MBC5
    output reg [22:14] ROM_ADDR,   // Bits de selección para bancos de ROM (9 bits)
    output reg [16:13] RAM_ADDR    // Bits de selección para bancos de FRAM (4 bits)
);

    // REGISTROS INTERNOS DEL MBC5

    reg        fram_enabled;       // Registro de habilitación de la FRAM
    reg [8:0]  rom_bank;           // Registro del banco de ROM actual (Hasta 512 bancos)
    reg [3:0]  ram_bank;           // Registro del banco de FRAM actual (Hasta 16 bancos)

    // Cuando la Game Boy escribe (WR es 0), los datos van de la Consola a la FPGA (A -> B).
    // DATA_DIR debe ser 1 en escrituras y 0 en lecturas.
    assign DATA_DIR = (~WR); 
    
    // El bus DATA de la FPGA actúa como entrada o salida de alta impedancia (Hi-Z)
    // Solo manejamos el bus si la Game Boy quiere leer algo que esté dentro de la FPGA.
    // El MBC5 estándar no devuelve datos leídos por sí mismo, la lectura va directo a ROM/RAM.
    assign DATA = 8'bzzzzzzzz;

    // ROM_CE_N: Se activa si se accede al rango 0x0000 a 0x7FFF y se está leyendo.
    // Direcciones 0x0000-0x7FFF esto corresponde cuando ADDR[15] es 0.
    assign ROM_CE_N = (ADDR[15] == 1'b0 && RD == 1'b0) ? 1'b0 : 1'b1;

    // RAM_CE_N: Se activa en el rango 0xA000 a 0xBFFF si la RAM está habilitada eléctricamente
    // y la línea CS de la Game Boy se encuentra activa (baja).
    // El rango 0xA000-0xBFFF se identifica cuando ADDR[15:12] == 4'b1010 (0xA).
    assign RAM_CE_N = (CS == 1'b0 && ADDR[15:12] == 4'b1010 && fram_enabled) ? 1'b0 : 1'b1;

    // El MBC5 intercepta las escrituras de la CPU en el espacio de la ROM (0x0000 - 0x7FFF)
    
    always @(posedge WR) begin
        if (ADDR[15] == 1'b0) begin // Confirmamos que es el rango 0x0000 - 0x7FFF
            
            case (ADDR[14:12])
                // 1. Habilitación de FRAM (Rango 0x0000 - 0x1FFF -> ADDR[14:12] == 3'b000 o 3'b001)
                3'b000, 3'b001: begin
                    if (DATA == 8'h0A)
                        fram_enabled <= 1'b1;  // Código mágico 0x0A habilita la FRAM
                    else
                        fram_enabled <= 1'b0;  // Cualquier otro valor la bloquea contra corrupción
                end

                // 2. Bits [7:0] del Banco de ROM (Rango 0x2000 - 0x2FFF -> ADDR[14:12] == 3'b010)
                3'b010: begin
                    rom_bank[7:0] <= DATA;     // Asigna los 8 bits bajos directamente
                end

                // 3. Bit 8 del Banco de ROM (Rango 0x3000 - 0x3FFF -> ADDR[14:12] == 3'b011)
                3'b011: begin
                    rom_bank[8] <= DATA[0];    // El noveno bit permite indexar hasta el banco 511
                end

                // 4. Número de Banco de FRAM (Rango 0x4000 - 0x5FFF -> ADDR[14:12] == 3'b100 o 3'b101)
                3'b100, 3'b101: begin
                    ram_bank <= DATA[3:0];     // Registro de 4 bits para un máximo de 16 bancos
                end
                
                default: begin
                    // No hacer nada en rangos fuera de la especificación
                end
            endcase
            
        end
    end

    // =========================================================================
    // DIRECCIONAMIENTO DE BANCOS EXTENDIDOS (Mapeo combinacional hacia los pines)
    // =========================================================================
    always @(*) begin
        // --- MAPEO DE ROM ---
        if (ADDR[15] == 1'b0 && ADDR[14] == 1'b0) begin
            // Rango 0x0000 - 0x3FFF: Corresponde estrictamente al BANCO 0 (Fijo)
            ROM_ADDR = 9'b000000000;
        end else begin
            // Rango 0x4000 - 0x7FFF: Banco conmutable indexado por el registro 'rom_bank'
            // A diferencia del MBC1, el MBC5 permite mapear de forma segura el banco 0 en esta región.
            ROM_ADDR = rom_bank;
        end

        // --- MAPEO DE RAM ---
        // Asignación directa del banco activo hacia las líneas de dirección extendidas de la FRAM.
        RAM_ADDR = ram_bank;
    end

    // =========================================================================
    // ESTADO INICIAL (Bloque de Reset para simulación y síntesis FPGA)
    // =========================================================================
    initial begin
        fram_enabled = 1'b0;      // La FRAM inicia bloqueada por seguridad
        rom_bank     = 9'd1;     // Por defecto apunta al banco 1 en la región conmutable
        ram_bank     = 4'd0;     // Banco de RAM inicializado en 0
    end

endmodule
