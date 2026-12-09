module PROTOCOL_SHORT_CONTROL (
    input wire             short_byte,
    input wire   [3:0]     pos,
    input wire   [7:0]     op,
    input wire   [7:0]     snapshot,
    input wire   [7:0]     rx_data,
    input wire   [7:0]     bank_hi,
    input wire   [7:0]     kind_full,
    input wire   [15:0]    modify_address,
    input wire   [3:0]     flash_step,
    input wire             busy,
    input wire             bank_valid,
    input wire   [8:0]     selected_bank,
    input wire   [2:0]     buffer_error,
    input wire             cart_ctrl_oe,
    input wire             modify_pending,
    input wire             mapper_locked,
    input wire             flash_done,
    output wire            LD_KIND,
    output wire            LD_MOD_ADDR_H,
    output wire            LD_MOD_ADDR_L,
    output wire            LD_FLASH_STEP,
    output wire            LD_BANK_H,
    output wire            LD_BANK,
    output wire            short_modify,
    output reg   [7:0]     short_response
);

    // Comandos cortos: consultas, banco, identificación y borrado/cierre.
    wire erase_valid = (selected_bank == 0 && (modify_address == 0 || modify_address == 16'h2000)) ||
        (selected_bank > 0 && selected_bank < 4 && (modify_address == 16'h4000 || modify_address == 16'h6000)) ||
        (selected_bank >= 4 && selected_bank[1:0] == 0 && modify_address == 16'h4000);
    wire valid_modify = !busy && buffer_error == 0 && cart_ctrl_oe && rx_data == 0 &&
        ((kind_full == 2 && modify_pending && !mapper_locked && modify_address == 0) ||
         (!modify_pending && bank_valid && kind_full == 0 && erase_valid));
    wire valid_flash = !busy && !modify_pending && cart_ctrl_oe && rx_data <= 7;
    wire valid_bank  = !busy && !modify_pending && cart_ctrl_oe && bank_hi <= 1;

    assign LD_KIND       = short_byte && op == 8'h57 && pos == 1;
    assign LD_MOD_ADDR_H = short_byte && op == 8'h57 && pos == 2;
    assign LD_MOD_ADDR_L = short_byte && op == 8'h57 && pos == 3;
    assign short_modify  = short_byte && op == 8'h57 && pos == 4 && valid_modify;
    assign LD_FLASH_STEP = short_byte && op == 8'h49 && pos == 1 && valid_flash;
    assign LD_BANK_H     = short_byte && op == 8'h42 && pos == 1;
    assign LD_BANK       = short_byte && op == 8'h42 && pos == 2 && valid_bank;

    always @(*) begin
        short_response = 0;
        case (op)
            8'h5A: begin
                if (pos == 1) short_response = 8'h93;
                if (pos == 2) short_response = busy ? 8'h01 : buffer_error != 0 ?
                    {5'b11100,buffer_error} : modify_pending ? 8'hE4 : 8'hA5;
            end
            8'h58: begin
                if (pos == 1) short_response = 8'h91;
                if (pos == 2) short_response = {5'b0,mapper_locked,modify_pending,busy};
            end
            8'h57: if (pos == 4) short_response = valid_modify ? 8'hA5 : 8'hE1;
            8'h49: if (pos == 1) short_response = valid_flash ? 8'hA5 : 8'hE1;
            8'h4A: begin
                if (pos == 1) short_response = busy ? 8'h01 : flash_done ? 8'hA5 : 8'h00;
                if (pos == 2) short_response = {4'b0,flash_step};
            end
            8'h42: if (pos == 2) short_response = valid_bank ? 8'hA5 : 8'hE1;
            8'h53: begin
                if (pos == 1) short_response = snapshot;
                if (pos == 2 && snapshot == 8'hA5) short_response = {7'b0,selected_bank[8]};
                if (pos == 3 && snapshot == 8'hA5) short_response = selected_bank[7:0];
            end
            default: short_response = 0;
        endcase
    end

endmodule
