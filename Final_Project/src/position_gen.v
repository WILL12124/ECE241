// position_gen: 随机生成两名玩家的 y 坐标（manual §6.5）
//
// 16-bit Fibonacci LFSR，taps 16,14,13,11，seed 16'hACE1。
// LFSR 每个 cycle 都在跑；pos_load 什么时候来取决于玩家按键的时间，所以取到的值是随机的。
// 收到 pos_load 时：p1y <= 50 + lfsr[6:0]，p2y <= 50 + lfsr[14:8]（范围 50..177）
// reset 时：p1y = p2y = 120
module position_gen (
    input clk, resetn,
    input pos_load,                 // pulse from game_ctrl
    output reg [7:0] p1y, p2y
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
                p1y <= PY_MIN + lfsr[6:0];
                p2y <= PY_MIN + lfsr[14:8];
            end
        end
    end
endmodule
