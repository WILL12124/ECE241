// Lab 4 Part IV: scroll "dE1" right-to-left across HEX5-HEX0, about one second per step.
// Every flip-flop is clocked by CLOCK_50. KEY[0] (pressed = 0) is a synchronous reset.
//
//  step | HEX5 HEX4 HEX3 HEX2 HEX1 HEX0
//    0  |                 d    E    1
//    1  |            d    E    1
//    2  |       d    E    1
//    3  |  d    E    1
//    4  |  E    1                   d
//    5  |  1                   d    E
module part4 (KEY, CLOCK_50, HEX5, HEX4, HEX3, HEX2, HEX1, HEX0);
    input  [0:0] KEY;
    input  CLOCK_50;
    output [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0;

    parameter MAX = 26'd50_000_000;   // override with a small value for simulation

    // 2-bit character codes
    localparam CH_D     = 2'd0,
               CH_E     = 2'd1,
               CH_1     = 2'd2,
               CH_BLANK = 2'd3;

    wire reset = ~KEY[0];
    wire enable;

    // c5..c0 hold the character shown on HEX5..HEX0; rotate left once per second
    reg [1:0] c5, c4, c3, c2, c1, c0;

    rate_divider #(.MAX(MAX)) rd (.Clock(CLOCK_50), .Reset(reset), .Enable(enable));

    always @(posedge CLOCK_50) begin
        if (reset) begin
            c5 <= CH_BLANK; c4 <= CH_BLANK; c3 <= CH_BLANK;
            c2 <= CH_D;     c1 <= CH_E;     c0 <= CH_1;
        end
        else if (enable) begin
            c5 <= c4; c4 <= c3; c3 <= c2;
            c2 <= c1; c1 <= c0; c0 <= c5;
        end
    end

    char_decoder d5 (c5, HEX5);
    char_decoder d4 (c4, HEX4);
    char_decoder d3 (c3, HEX3);
    char_decoder d2 (c2, HEX2);
    char_decoder d1 (c1, HEX1);
    char_decoder d0 (c0, HEX0);
endmodule

// Large counter: produces a one-cycle Enable pulse every MAX clock cycles
module rate_divider (Clock, Reset, Enable);
    parameter MAX = 26'd50_000_000;
    input  Clock, Reset;
    output Enable;

    reg [25:0] count;

    assign Enable = (count == MAX - 1);

    always @(posedge Clock) begin
        if (Reset || Enable)
            count <= 26'd0;
        else
            count <= count + 1;
    end
endmodule

// Character decoder for d, E, 1, blank (active-low, segment 0 = a ... 6 = g)
module char_decoder (c, display);
    input [1:0] c;
    output reg [6:0] display;

    always @(*) begin
        case (c)
            2'd0: display = 7'b0100001;   // d
            2'd1: display = 7'b0000110;   // E
            2'd2: display = 7'b1111001;   // 1
            default: display = 7'b1111111; // blank
        endcase
    end
endmodule
