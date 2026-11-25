// position_gen: randomly generate y coordinate of the two players
//
// 16-bit Fibonacci LFSR，taps 16,14,13,11，seed 16'hACE1。
// LFSR run every cycle；pos_load comes from the time pressed by player，so its random.
// recieve pos_load：p1y <= 100 + lfsr[7:0]，p2y <= 100 + lfsr[15:8]（range 100..355）
// on reset ：p1y = p2y = 240
module position_gen (
    input clk, resetn,
    input pos_load,           // pulse from game_ctrl
    output reg [8:0] p1y, p2y
);
    `include "params.vh"

    reg [15:0] lfsr;

    // taps 16,14,13,11 -> bit 15,13,12,10
    wire feedback = lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10];

    always @(posedge clk) begin
        if (!resetn) begin
            lfsr <= LFSR_SEED;
            p1y  <= PY_RESET;
            p2y  <= PY_RESET;
        end else begin
            lfsr <= {lfsr[14:0], feedback};
            if (pos_load) begin
                p1y <= PY_MIN + lfsr[7:0];
                p2y <= PY_MIN + lfsr[15:8];
            end
        end
    end
endmodule
