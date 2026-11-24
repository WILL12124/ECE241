// DE1-SoC HEX segments are active low, ordered {g,f,e,d,c,b,a}.
module status_display (
    input clk, input resetn,
    input [1:0] score1, score2,
    input player,             // 0 = P1, 1 = P2
    input [1:0] field,
    input sel_neg,
    input [9:0] sel_mag,      // selected coefficient magnitude, 0..999
    input last_hit,
    input show_result,        // high during game_ctrl's S_SHOW state
    input game_over,
    output [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0,
    output reg [9:0] LEDR
);
    `include "params.vh"
    localparam [6:0] BLANK = 7'b1111111, MINUS = 7'b0111111, LETTER_P = 7'b0001100;

    function [6:0] segments;
        input [3:0] digit;
        begin
            case (digit)
                0: segments = 7'b1000000;
                1: segments = 7'b1111001;
                2: segments = 7'b0100100;
                3: segments = 7'b0110000;
                4: segments = 7'b0011001;
                5: segments = 7'b0010010;
                6: segments = 7'b0000010;
                7: segments = 7'b1111000;
                8: segments = 7'b0000000;
                9: segments = 7'b0010000;
                default: segments = BLANK;
            endcase
        end
    endfunction

    // Double dabble: before shifting in each binary bit, add 3 to
    // any decimal digit >= 5. The three nibbles end up as hundreds/tens/ones.
    reg [11:0] bcd;
    integer bit_index;
    always @(*) begin
        bcd = 12'd0;
        for (bit_index = 9; bit_index >= 0; bit_index = bit_index - 1) begin
            if (bcd[3:0] >= 5)  bcd[3:0]  = bcd[3:0]  + 4'd3;
            if (bcd[7:4] >= 5)  bcd[7:4]  = bcd[7:4]  + 4'd3;
            if (bcd[11:8] >= 5) bcd[11:8] = bcd[11:8] + 4'd3;
            bcd = {bcd[10:0], sel_mag[bit_index]};
        end
    end

    wire [3:0] winner_digit = (score1 == WIN_SCORE) ? 4'd1 : 4'd2;
    assign HEX5 = segments({2'b00, score1});
    assign HEX4 = segments({2'b00, score2});
    assign HEX3 = game_over ? LETTER_P : (sel_neg ? MINUS : BLANK);
    assign HEX2 = game_over ? BLANK : segments(bcd[11:8]);
    assign HEX1 = game_over ? BLANK : segments(bcd[7:4]);
    assign HEX0 = game_over ? segments(winner_digit) : segments(bcd[3:0]);

    // Toggle every quarter second for two complete flashes per second.
    localparam HALF_PERIOD = CLK_HZ / 4;
    reg [$clog2(HALF_PERIOD)-1:0] blink_count;
    reg blink_on;
    always @(posedge clk) begin
        if (!resetn || !game_over) begin
            blink_count <= 0;
            blink_on <= 1'b1;
        end else if (blink_count == HALF_PERIOD-1) begin
            blink_count <= 0;
            blink_on <= ~blink_on;
        end else begin
            blink_count <= blink_count + 1'b1;
        end
    end

    always @(*) begin
        LEDR = 10'b0;
        if (game_over)
            LEDR = {10{blink_on}};
        else begin
            LEDR[9] = !player;
            LEDR[8] = player;
            LEDR[7] = show_result && last_hit;
            LEDR[2] = (field == FIELD_C);
            LEDR[1] = (field == FIELD_B);
            LEDR[0] = (field == FIELD_A);
        end
    end
endmodule
