module MBC5_DATA (
    input wire             clk,
    input wire   [8:0]     bank,
    input wire             begin_bank,
    input wire             begin_flash,
    input wire             next_bank,
    input wire             finish_bank,
    output reg   [8:0]     pending_bank,
    output reg             high_part,
    output reg             bank_valid,
    output reg   [8:0]     selected_bank
);

    // Banco solicitado y confirmación después de las dos escrituras físicas.
    initial begin pending_bank = 0; high_part = 0; bank_valid = 0; selected_bank = 0; end
    always @(posedge clk) begin
        if (begin_bank) begin
            pending_bank <= bank;
            high_part <= 0;
        end
        if (begin_bank || begin_flash) bank_valid <= 0;
        if (next_bank) high_part <= 1;
        if (finish_bank) begin selected_bank <= pending_bank; bank_valid <= 1; end
    end

endmodule
