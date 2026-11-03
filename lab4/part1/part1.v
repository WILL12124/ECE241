// Lab 4 Part I: 8-bit synchronous counter built from T flip-flops (Figure 1)
// KEY[0] = Clock, SW[1] = Enable, SW[0] = Clear (active-low, synchronous)
// HEX1-0 show the count in hexadecimal
module part1 (SW, KEY, HEX1, HEX0);
    input  [1:0] SW;
    input  [0:0] KEY;
    output [6:0] HEX1, HEX0;

    wire [7:0] Count;

    counter8 c0 (.Enable(SW[1]), .Clock(KEY[0]), .Clear_n(SW[0]), .Q(Count));

    hex_decoder h1 (Count[7:4], HEX1);
    hex_decoder h0 (Count[3:0], HEX0);
endmodule

// 8-bit counter: T input of each stage = Enable AND all lower Q bits
module counter8 (Enable, Clock, Clear_n, Q);
    input Enable, Clock, Clear_n;
    output [7:0] Q;

    wire [7:0] T;

    assign T[0] = Enable;
    assign T[1] = T[0] & Q[0];
    assign T[2] = T[1] & Q[1];
    assign T[3] = T[2] & Q[2];
    assign T[4] = T[3] & Q[3];
    assign T[5] = T[4] & Q[4];
    assign T[6] = T[5] & Q[5];
    assign T[7] = T[6] & Q[6];

    t_ff f0 (.T(T[0]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[0]));
    t_ff f1 (.T(T[1]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[1]));
    t_ff f2 (.T(T[2]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[2]));
    t_ff f3 (.T(T[3]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[3]));
    t_ff f4 (.T(T[4]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[4]));
    t_ff f5 (.T(T[5]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[5]));
    t_ff f6 (.T(T[6]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[6]));
    t_ff f7 (.T(T[7]), .Clock(Clock), .Clear_n(Clear_n), .Q(Q[7]));
endmodule

// T flip-flop with synchronous active-low clear
module t_ff (T, Clock, Clear_n, Q);
    input T, Clock, Clear_n;
    output reg Q;

    always @(posedge Clock) begin
        if (!Clear_n)
            Q <= 1'b0;
        else if (T)
            Q <= ~Q;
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
