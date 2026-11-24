// Store a sign and a decimal magnitude for each player's a, b and c.
module coef_entry (
    input clk, resetn, enable, player,
    input [7:0] key_code, input key_ext, key_ev,
    input [9:0] SW, input key1_p, key2_p, key3_p,
    output signed [10:0] a, b, c,
    output reg [1:0] field, output sel_neg, output [9:0] sel_mag,
    output fire
);
    `include "params.vh"
    reg [9:0] magnitude [0:5];
    reg negative [0:5];
    reg enable_previous;
    wire new_turn = enable && !enable_previous;
    // P1 uses slots 0..2, P2 uses slots 3..5.
    wire [2:0] a_index = player ? 3'd3 : 3'd0;
    wire [2:0] b_index = a_index + 3'd1;
    wire [2:0] c_index = a_index + 3'd2;
    wire [1:0] edit_field = new_turn ? FIELD_A : field;
    wire [2:0] selected = a_index + field;
    wire [2:0] edit_index = a_index + edit_field;
    // In debug mode KEY2 loads b (SW8=0) or c (SW8=1).
    wire [2:0] debug_key2_index = SW[8] ? c_index : b_index;
    assign sel_neg = negative[selected];
    assign sel_mag = magnitude[selected];
    wire signed [10:0] abs_a = $signed({1'b0,magnitude[a_index]});
    wire signed [10:0] abs_b = $signed({1'b0,magnitude[b_index]});
    wire signed [10:0] abs_c = $signed({1'b0,magnitude[c_index]});
    assign a = negative[a_index] ? -abs_a : abs_a;
    assign b = negative[b_index] ? -abs_b : abs_b;
    assign c = negative[c_index] ? -abs_c : abs_c;

    reg [3:0] digit;
    always @(*) begin
        case (key_code)
            KEY_0: digit=0; KEY_1: digit=1; KEY_2: digit=2; KEY_3: digit=3;
            KEY_4: digit=4; KEY_5: digit=5; KEY_6: digit=6; KEY_7: digit=7;
            KEY_8: digit=8; KEY_9: digit=9;
            default: digit=15;
        endcase
    end
    wire [13:0] old_mag = {4'b0,magnitude[edit_index]};
    wire [13:0] appended = (old_mag << 3) + (old_mag << 1) + digit;
    wire signed [10:0] switch_value = $signed(SW[7:0]);
    wire signed [10:0] scaled = switch_value <<< DEBUG_SHIFT;
    wire [10:0] abs_scaled = scaled[10] ? -scaled : scaled;
    assign fire = resetn && enable && (SW[9] ? key3_p : (key_ev && key_code == KEY_ENTER));

    integer i;
    always @(posedge clk) begin
        if (!resetn) begin
            field <= FIELD_A;
            enable_previous <= 0;
            for (i=0; i<6; i=i+1) begin
                magnitude[i] <= 0;
                negative[i] <= 0;
            end
        end else begin
            enable_previous <= enable;
            if (new_turn) field <= FIELD_A;
            if (enable && SW[9]) begin
                if (key1_p) begin
                    magnitude[a_index] <= abs_scaled[9:0];
                    negative[a_index] <= scaled[10];
                    field <= FIELD_A;
                end
                if (key2_p) begin
                    magnitude[debug_key2_index] <= abs_scaled[9:0];
                    negative[debug_key2_index] <= scaled[10];
                    field <= SW[8] ? FIELD_C : FIELD_B;
                end
            end else if (enable && key_ev && !key_ext) begin
                case (key_code)
                    KEY_TAB: begin
                        case (edit_field)
                            FIELD_A: field <= FIELD_B;
                            FIELD_B: field <= FIELD_C;
                            default: field <= FIELD_A;
                        endcase
                    end
                    KEY_MINUS: negative[edit_index] <= !negative[edit_index];
                    KEY_BKSP: begin
                        magnitude[edit_index] <= 0;
                        negative[edit_index] <= 0;
                    end
                    default: if (digit<=9 && appended<=COEF_MAX)
                        magnitude[edit_index] <= appended[9:0];
                endcase
            end
        end
    end
endmodule
