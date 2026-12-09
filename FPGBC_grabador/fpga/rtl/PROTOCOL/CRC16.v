module CRC16 (
    input wire   [15:0]    crc,
    input wire   [7:0]     d,
    output wire  [15:0]    crc_next
);

    // CRC-16/CCITT-FALSE: polinomio 0x1021.
    function [15:0] crc_byte(input [15:0] crc, input [7:0] d);
        integer i; reg [15:0] c;
        begin
            c = crc ^ {d,8'b0};
            for(i=0;i<8;i=i+1) c = c[15] ? (c << 1) ^ 16'h1021 : c << 1;
            crc_byte = c;
        end
    endfunction
    assign crc_next = crc_byte(crc,d);

endmodule
