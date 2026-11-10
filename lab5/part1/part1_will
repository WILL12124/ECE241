module dff (input D, input Clock, input Reset, output reg Q);

    always @(posedge Clock)
        if (!Reset)                 
            Q <= 1'b0; // each stores one bit
        else
            Q <= D;
endmodule

module part1 (input [1:0] SW, input [0:0] KEY, output [9:0] LEDR);
    wire Clock = KEY[0];
    wire Reset = SW[0];
    wire w  = SW[1];

  wire [8:0] y;   // current state
  wire [8:0] Y;   // ns

  assign Y[0] = 1'b0;
  assign Y[1] = (~w & y[0]) | (~w & y[5]) | (~w & y[6]) | (~w & y[7]) | (~w & y[8]);
  assign Y[2] = ~w & y[1];
  assign Y[3] = ~w & y[2];
  assign Y[4] = (~w & y[3]) | (~w & y[4]);
  assign Y[5] = ( w & y[0]) | ( w & y[1]) | ( w & y[2]) | ( w & y[3]) | ( w & y[4]);
  assign Y[6] = w & y[5];
  assign Y[7] = w & y[6];
  assign Y[8] = (w & y[7]) | (w & y[8]);

    dff #(1'b1) f0 (Y[0], Clock, Reset, y[0]);   // A 复位为 1
    dff #(1'b0) f1 (Y[1], Clock, Reset, y[1]);
    dff #(1'b0) f2 (Y[2], Clock, Reset, y[2]);
    dff #(1'b0) f3 (Y[3], Clock, Reset, y[3]);
    dff #(1'b0) f4 (Y[4], Clock, Reset, y[4]);
    dff #(1'b0) f5 (Y[5], Clock, Reset, y[5]);
    dff #(1'b0) f6 (Y[6], Clock, Reset, y[6]);
    dff #(1'b0) f7 (Y[7], Clock, Reset, y[7]);
    dff #(1'b0) f8 (Y[8], Clock, Reset, y[8]);

    assign LEDR[9]   = y[4] | y[8];   // z
    assign LEDR[8:0] = y;
endmodule
