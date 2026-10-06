module part5 (SW, LEDR, HEX5, HEX4, HEX3, HEX2, HEX1, HEX0);
    input  [8:0] SW;
    output [9:0] LEDR;
    output [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0;

    wire [3:0] X, Y;
    wire       cin;
    assign X   = SW[7:4];
    assign Y   = SW[3:0];
    assign cin = SW[8];

    reg [4:0] T0;   // full sum, 0-19
    reg [3:0] S0;   // ones digit
    reg       S1;   // tens digit

    always @(*)
    begin
        T0 = X + Y + cin;
        if (T0 > 9)
        begin
            S0 = T0 - 10;
            S1 = 1'b1;
        end
        else
        begin
            S0 = T0[3:0];
            S1 = 1'b0;
        end
    end

    // Result
    seg7 h1 (.x({3'b000, S1}), .seg(HEX1));
    seg7 h0 (.x(S0), .seg(HEX0));

    // Inputs
    seg7 h5 (.x(X), .seg(HEX5));
    seg7 h3 (.x(Y), .seg(HEX3));
    assign HEX4 = 7'b1111111;   // blank (active-low)
    assign HEX2 = 7'b1111111;

    // LEDs
    assign LEDR[4:0] = T0;
    assign LEDR[8:5] = 4'b0000;
    assign LEDR[9]   = (X > 9) | (Y > 9);
endmodule

module seg7 (
    input  [3:0] x,
    output [6:0] seg
);
    wire A, B, C, D;
    assign {A, B, C, D} = x;

    assign seg[0] = (~A & ~B & ~C & D) | (B & ~C & ~D);
    assign seg[1] = (B & ~C & D) | (B & C & ~D);
    assign seg[2] = ~B & C & ~D;
    assign seg[3] = seg[0] | (B & C & D);
    assign seg[4] = D | (B & ~C);
    assign seg[5] = (~A & ~B & D) | (~B & C) | (C & D);
    assign seg[6] = (~A & ~B & ~C) | (B & C & D);
endmodule
