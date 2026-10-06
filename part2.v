module part2 (SW, HEX1, HEX0);
    input [3:0] SW;
  output [6:0] HEX1, HEX0;

    wire greater9;
    wire [3:0] outputA, mux1output;

    comparitor9 c1 (.SW(SW[3:0]), .greater9(greater9));
    circuitA a1 (.v(SW[3:0]), .a(outputA[3:0]));
    mux4bit2to1 m1 (outputA[3:0], SW[3:0], greater9, mux1output);

    seg7 h1 (.x({3'b000, greater9}), .seg(HEX1));
    seg7 h0 (.x(mux1output), .seg(HEX0));
endmodule

module circuitA (v,a);
    input [3:0] v;
    output [3:0] a;

    assign a[3]=1'b0;
    assign a[2]=v[2]&v[1];
    assign a[1]=v[2]&~v[1];
    assign a[0]=v[0];

endmodule

module comparitor9 (SW,greater9);
    input [3:0] SW;
    output greater9;

    assign greater9= SW[3]&(SW[1]|SW[2]);
endmodule

module mux4bit2to1 (x,y,s,f);
    input [3:0] x,y;
    input s;
    output [3:0] f;

    assign f=({4{s}}&x)|(~{4{s}}&y);

endmodule

module seg7 (
    input  [3:0] x,
  output [6:0] seg
);
    wire A, B, C, D;
    assign {A, B, C, D} = x;

    assign seg[0] = (~A & ~B & ~C & D)
                  | ( B & ~C & ~D);
    assign seg[1] = (B & ~C & D)
                  | (B & C & ~D);
    assign seg[2] = ~B & C & ~D;
    assign seg[3] = seg[0] | (B & C & D);
    assign seg[4] = D | (B & ~C);
    assign seg[5] = (~A & ~B & D)
                  | (~B & C)
                  | ( C & D);
    assign seg[6] = (~A & ~B & ~C)
                  | ( B & C & ~D & 1'b0) | (B & C & D);
endmodule
