module PROTOCOL_READ_CONTROL (
    input wire             clk,
    input wire             selected,
    input wire             read_byte,
    input wire   [3:0]     pos,
    input wire   [7:0]     rx_data,
    input wire   [15:0]    address,
    input wire   [15:0]    requested_count,
    input wire   [12:0]    remaining,
    input wire   [7:0]     read_data,
    input wire             busy,
    input wire             ready,
    input wire   [2:0]     buffer_error,
    input wire             cart_ctrl_oe,
    input wire             bank_valid,
    input wire   [15:0]    saved_address,
    input wire   [12:0]    saved_count,
    output wire            LD_ADDR_H,
    output wire            LD_ADDR_L,
    output wire            LD_COUNT_H,
    output wire            LD_COUNT,
    output wire            LD_REMAINING,
    output wire            CLR_INDEX,
    output wire            ADVANCE_READ,
    output wire            read_start,
    output reg   [7:0]     read_response
);

    // FSM del comando 54: argumentos, espera, cabecera y datos.
    localparam S_ARG = 4'd0, S_POLL = 4'd1, S_AH = 4'd2, S_AL = 4'd3,
        S_NH = 4'd4, S_NL = 4'd5, S_DATA = 4'd6, S_FINISHED = 4'd7, S_REJECTED = 4'd8;
    reg [3:0] STATE = S_ARG;
    reg [3:0] NEXT_STATE;
    wire [16:0] end_addr = {1'b0,address} + {1'b0,requested_count};
    wire valid_read = !busy && buffer_error == 0 && cart_ctrl_oe && requested_count != 0 &&
        requested_count <= 4096 && ((address < 16'h4000 && end_addr <= 17'h04000) ||
        (bank_valid && address >= 16'h4000 && end_addr <= 17'h08000));

    always @(posedge clk) STATE <= NEXT_STATE;

    // Transiciones: solo avanzan al recibir un byte de esta trama.
    always @(*) begin
        NEXT_STATE = STATE;
        if (!selected) NEXT_STATE = S_ARG;
        else if (read_byte) begin
            case (STATE)
                S_ARG: if (pos == 4) NEXT_STATE = valid_read ? S_POLL : S_REJECTED;
                S_POLL: if (!busy && ready) NEXT_STATE = S_AH;
                S_AH: NEXT_STATE = S_AL;
                S_AL: NEXT_STATE = S_NH;
                S_NH: NEXT_STATE = S_NL;
                S_NL: NEXT_STATE = S_DATA;
                S_DATA: if (remaining == 1) NEXT_STATE = S_FINISHED;
                default: NEXT_STATE = STATE;
            endcase
        end
    end

    // Salidas de control del datapath.
    assign LD_ADDR_H = read_byte && STATE == S_ARG && pos == 1;
    assign LD_ADDR_L = read_byte && STATE == S_ARG && pos == 2;
    assign LD_COUNT_H = read_byte && STATE == S_ARG && pos == 3;
    assign LD_COUNT = read_byte && STATE == S_ARG && pos == 4 && valid_read;
    assign read_start = LD_COUNT;
    assign LD_REMAINING = read_byte && STATE == S_POLL && !busy && ready;
    assign CLR_INDEX = read_byte && STATE == S_NL;
    assign ADVANCE_READ = read_byte && STATE == S_DATA;

    // Byte de respuesta; PROTOCOL_DATA lo registra para el siguiente byte SPI.
    always @(*) begin
        read_response = 0;
        case (STATE)
            S_ARG: if (pos == 4) read_response = valid_read ? 8'hA5 : 8'hE1;
            S_POLL: read_response = !busy && ready ? 8'hA5 : 8'h01;
            S_AH: read_response = saved_address[15:8];
            S_AL: read_response = saved_address[7:0];
            S_NH: read_response = {3'b0,saved_count[12:8]};
            S_NL: read_response = saved_count[7:0];
            S_DATA: read_response = read_data;
            default: read_response = 0;
        endcase
    end

endmodule
