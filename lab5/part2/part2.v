// Part II: the same sequence detector using a binary state machine.
module part2 (SW, KEY, LEDR);
    input [1:0] SW;
    input [0:0] KEY;
    output [9:0] LEDR;

    reg [3:0] y_Q, Y_D;
    wire z;
    wire w;
    parameter A = 4'b0000, B = 4'b0001, C = 4'b0010;
    parameter D = 4'b0011, E = 4'b0100, F = 4'b0101;
    parameter G = 4'b0110, H = 4'b0111, I = 4'b1000;

    assign w = SW[1];

    always @(*) begin
        case (y_Q)
            A: if (!w) Y_D = B; else Y_D = F;
            B: if (!w) Y_D = C; else Y_D = F;
            C: if (!w) Y_D = D; else Y_D = F;
            D: if (!w) Y_D = E; else Y_D = F;
            E: if (!w) Y_D = E; else Y_D = F;
            F: if (!w) Y_D = B; else Y_D = G;
            G: if (!w) Y_D = B; else Y_D = H;
            H: if (!w) Y_D = B; else Y_D = I;
            I: if (!w) Y_D = B; else Y_D = I;
            default: Y_D = A;
        endcase
    end

    always @(posedge KEY[0]) begin
        if (SW[0] == 1'b0)
            y_Q <= A;
        else
            y_Q <= Y_D;
    end

    assign LEDR[3:0] = y_Q;
    assign LEDR[8:4] = 5'b00000;
    assign z = (y_Q == E) | (y_Q == I);
    assign LEDR[9] = z;
endmodule
