module circuitB (M, B);
    input  [3:0] M;
    output [3:0] B;

    assign B[3] = M[1];
    assign B[2] = ~M[1];
    assign B[1] = ~M[1];
    assign B[0] = M[0];
endmodule

module part4 (SW, LEDR, HEX5, HEX4, HEX3, HEX2, HEX1, HEX0);
    input  [8:0] SW;
    output [9:0] LEDR;
    output [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0;

    wire greater9, S1, errX, errY;
    wire [3:0] adderOutput, outputA, mux1output, outputB, mux2output;

    adder4bit add1 (SW[7:4], SW[3:0], SW[8], adderOutput, S1);

    //0-15
    comparitor9 c1 (.SW(adderOutput), .greater9(greater9)); //ONLY checks least four bit! Does not check greater than 9
    circuitA    a1 (.v(adderOutput), .a(outputA)); 
    mux4bit2to1 m1 (outputA, adderOutput, greater9, mux1output);

    //16-19
    circuitB    b1 (adderOutput, outputB);
    mux4bit2to1 m2 (outputB, mux1output, S1, mux2output);

    //number result
    seg7 h1 (.x({3'b000, greater9 | S1}), .seg(HEX1)); //OR is needed, see prev comment
    seg7 h0 (.x(mux2output), .seg(HEX0));

    //input displayed
    seg7 h5 (.x(SW[7:4]), .seg(HEX5));
    seg7 h3 (.x(SW[3:0]), .seg(HEX3));
    assign HEX4 = 7'b1111111;   // blank (active-low)
    assign HEX2 = 7'b1111111;

    //led
    comparitor9 cx (.SW(SW[7:4]), .greater9(errX));//invalid input if each number is greater than 9
    comparitor9 cy (.SW(SW[3:0]), .greater9(errY));
    assign LEDR[4:0] = {S1, adderOutput}; //sum result in binary
    assign LEDR[8:5] = 4'b0000;
    assign LEDR[9]   = errX | errY;
endmodule

module adder4bit(a, b, cin, S, S1);
  input [3:0] a, b;
  input cin;
  output S1;
  output [3:0] S;

  wire c1, c2, c3;

  fullAdder fa0 (.a(a[0]), .b(b[0]), .ci(cin), .s(S[0]), .co(c1));
  fullAdder fa1 (.a(a[1]), .b(b[1]), .ci(c1),  .s(S[1]), .co(c2));
  fullAdder fa2 (.a(a[2]), .b(b[2]), .ci(c2),  .s(S[2]), .co(c3));
  fullAdder fa3 (.a(a[3]), .b(b[3]), .ci(c3),  .s(S[3]), .co(S1));
endmodule

module adder4bit(a, b, cin, S, S1);
  input [3:0] a, b;
  input cin;
  output S1;
  output [3:0] S;

  wire c1, c2, c3;

  fullAdder fa0 (.a(a[0]), .b(b[0]), .ci(cin), .s(S[0]), .co(c1));
  fullAdder fa1 (.a(a[1]), .b(b[1]), .ci(c1),  .s(S[1]), .co(c2));
  fullAdder fa2 (.a(a[2]), .b(b[2]), .ci(c2),  .s(S[2]), .co(c3));
  fullAdder fa3 (.a(a[3]), .b(b[3]), .ci(c3),  .s(S[3]), .co(S1));
endmodule

module fullAdder(a, b, ci, s, co);
  input a, b, ci;
  output s, co;

  assign s  = a ^ b ^ ci;
  assign co = (a & b) | (a & ci) | (b & ci);
endmodule

module part2 (SW, HEX1, HEX0);
    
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
