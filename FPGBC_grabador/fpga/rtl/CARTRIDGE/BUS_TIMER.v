module BUS_TIMER (
    input wire             clk,
    input wire             LD_TIMER,
    input wire             DEC_TIMER,
    input wire   [4:0]     timer_value,
    output wire            timer_zero
);

    reg [4:0] timer = 0;
    always @(posedge clk) begin
        if (LD_TIMER)       timer <= timer_value;
        else if (DEC_TIMER) timer <= timer - 1'b1;
    end
    assign timer_zero = timer == 0;

endmodule
