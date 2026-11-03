// Lab 4 Part III: digit flipper, shows 0..9 on HEX0, about one second each.
// Every flip-flop is clocked by CLOCK_50; no derived clocks.
// KEY[0] (pressed = 0) is a synchronous reset for both counters.
module part3 (KEY, CLOCK_50, HEX0);
    input  [0:0] KEY;
    input  CLOCK_50;
    output [6:0] HEX0;

    // 50 MHz -> 50,000,000 cycles per second (needs 26 bits).
    // Override MAX with a small value for ModelSim / DESim.
    parameter MAX = 26'd50_000_000;

    wire       reset = ~KEY[0];
    wire       enable;
    reg  [3:0] digit;

    rate_divider #(.MAX(MAX)) rd (.Clock(CLOCK_50), .Reset(reset), .Enable(enable));

    // 4-bit modulo-ten counter, advances only when enable pulses
    always @(posedge CLOCK_50) begin
        if (reset)
            digit <= 4'd0;
        else if (enable) begin
            if (digit == 4'd9)
                digit <= 4'd0;
            else
                digit <= digit + 1;
        end
    end

    hex_decoder h0 (digit, HEX0);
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

// 7-segment decoder, active-low, segment 0 = a ... segment 6 = g
module hex_decoder (c, display);
    input [3:0] c;
    output reg [6:0] display;

    always @(*) begin
        case (c)
            4'h0: display = 7'b1000000;
            4'h1: display = 7'b1111001;
            4'h2: display = 7'b0100100;
            4'h3: display = 7'b0110000;
            4'h4: display = 7'b0011001;
            4'h5: display = 7'b0010010;
            4'h6: display = 7'b0000010;
            4'h7: display = 7'b1111000;
            4'h8: display = 7'b0000000;
            4'h9: display = 7'b0010000;
            4'hA: display = 7'b0001000;
            4'hB: display = 7'b0000011;
            4'hC: display = 7'b1000110;
            4'hD: display = 7'b0100001;
            4'hE: display = 7'b0000110;
            4'hF: display = 7'b0001110;
        endcase
    end
endmodule
