
module mux2to1 (x,y,s,f);
    input x,y,s;
    output f;

    assign f=(s&x)|(~s&y);

endmodule

module seg7 (
    input  [3:0] x,
    output [6:0] seg
);
    wire A, B, C, D;
    assign {A, B, C, D} = x;

    assign seg[0] = (~A & ~B & ~C & D)
                  | ( B & ~C & ~D);          // 1

    assign seg[1] = (B & ~C & D)
                  | (B & C & ~D);            // 2

    assign seg[2] = ~B & C & ~D;             // 3

    assign seg[3] = seg[0] | (B & C & D);     // 4

    assign seg[4] = D | (B & ~C);            // 5

    assign seg[5] = (~A & ~B & D)
                  | (~B & C)
                  | ( C & D);                // 6

    assign seg[6] = (~A & ~B & ~C)
                  | ( B & C & D);            // 7
endmodule

module part1 (SW, LEDR, HEX1, HEX0);
    input [7:0] SW;
    output [7:0] LEDR;
    output [6:0] HEX1, HEX0;

    assign LEDR=SW;

    seg7 hex0 (SW[3:0],HEX0);
    seg7 hex1 (SW[7:4],HEX1);

endmodule

