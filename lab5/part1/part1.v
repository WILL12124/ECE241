// Part I: one-hot sequence detector.
module part1 (SW, KEY, LEDR);
    input [1:0] SW;
    input [0:0] KEY;
    output [9:0] LEDR;

    wire z;
    wire w;
    reg [8:0] y_Q;
    wire [8:0] Y_D;

    assign w = SW[1];

    // A, B, C, D, E, F, G, H, I use bits 0 through 8.
    assign Y_D[0] = 1'b0;
    assign Y_D[1] = ~w & (y_Q[0] | y_Q[5] | y_Q[6] | y_Q[7] | y_Q[8]);
    assign Y_D[2] = ~w & y_Q[1];
    assign Y_D[3] = ~w & y_Q[2];
    assign Y_D[4] = ~w & (y_Q[3] | y_Q[4]);
    assign Y_D[5] = w & (y_Q[0] | y_Q[1] | y_Q[2] | y_Q[3] | y_Q[4]);
    assign Y_D[6] = w & y_Q[5];
    assign Y_D[7] = w & y_Q[6];
    assign Y_D[8] = w & (y_Q[7] | y_Q[8]);

    // Active-low synchronous reset. KEY0 clocks on release.
    always @(posedge KEY[0]) begin
        if (SW[0] == 1'b0)
            y_Q <= 9'b000000001;
        else
            y_Q <= Y_D;
    end

    assign LEDR[8:0] = y_Q;
    assign z = y_Q[4] | y_Q[8];
    assign LEDR[9] = z;
endmodule
