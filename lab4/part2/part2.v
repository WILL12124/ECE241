// Lab 4 Part II: 16-bit counter using Count <= Count + 1 (Q <= Q + 1 in the handout)
// KEY[0] = Clock, SW[1] = Enable, SW[0] = Clear (active-low, synchronous)
// HEX3-0 show the count in hexadecimal
module part2 (SW, KEY, HEX3, HEX2, HEX1, HEX0);
    input  [1:0] SW;
    input  [0:0] KEY;
    output [6:0] HEX3, HEX2, HEX1, HEX0;

    reg [15:0] Count;

    always @(posedge KEY[0]) begin
        if (!SW[0])
            Count <= 16'd0;
        else if (SW[1])
            Count <= Count + 1;
    end

    hex_decoder h3 (Count[15:12], HEX3);
    hex_decoder h2 (Count[11:8],  HEX2);
    hex_decoder h1 (Count[7:4],   HEX1);
    hex_decoder h0 (Count[3:0],   HEX0);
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
