// game_ctrl: 整个游戏的回合 FSM（manual §6.11）
//
// 新一局：pos_load -> 重画场景 -> 等待输入 -> 发射 -> 等 walker 结束 -> 暂停 1 秒
//   命中：比分 +1；到 3 分就画胜利画面，否则交换玩家并重新开一局（重画，清掉旧曲线）
//   未命中：交换玩家，直接回到输入（不重画，曲线留在屏幕上）
//
// 所有输出都是由 state 直接译码的（Moore）。mux_sel 是电平，不是 pulse。
// start_draw / start_shot / pos_load 所在的 state 只停留 1 个 cycle，所以它们是 1 个 cycle 的 pulse。
//
// 参数 SHOW_N：S_SHOW 停留的 cycle 数。上板用 SHOW_CYCLES（1 秒），仿真时用 #(.SHOW_N(10))
module game_ctrl #(
    parameter SHOW_N = 50_000_000
) (
    input clk, resetn,
    input fire,                     // from coef_entry
    input draw_done,                // from scene_drawer
    input shot_done,                // from curve_walker (done)
    input [1:0] result,             // from curve_walker
    output reg player,              // 0 = P1, 1 = P2（也就是 walker 的 dir）
    output reg [1:0] score1, score2,
    output reg last_hit,
    output mux_sel,                 // 0 = scene_drawer, 1 = curve_walker
    output [1:0] mode,
    output input_en, start_draw, start_shot, pos_load,
    output show_result,             // 给 status_display：S_SHOW 期间为 1
    output game_over
);
    `include "params.vh"

    localparam S_NEW_ROUND = 4'd0, S_DRAW      = 4'd1, S_WAIT_DRAW = 4'd2,
               S_INPUT     = 4'd3, S_SHOOT     = 4'd4, S_WAIT_SHOT = 4'd5,
               S_SHOW      = 4'd6, S_OVER_DRAW = 4'd7, S_WAIT_OVER = 4'd8,
               S_OVER      = 4'd9;

    reg [3:0] state;
    reg [$clog2(SHOW_N+1)-1:0] count;     // S_SHOW 的计时器

    // 当前射击者的比分（S_WAIT_SHOT 已经加过 1）
    wire [1:0] my_score = player ? score2 : score1;

    // ---------- 由 state 译码的输出 ----------
    assign mux_sel     = (state == S_INPUT) || (state == S_SHOOT) ||
                         (state == S_WAIT_SHOT) || (state == S_SHOW);
    assign pos_load    = (state == S_NEW_ROUND);
    assign start_draw  = (state == S_DRAW) || (state == S_OVER_DRAW);
    assign input_en    = (state == S_INPUT);
    assign start_shot  = (state == S_SHOOT);
    assign show_result = (state == S_SHOW);
    assign game_over   = (state == S_OVER);
    // 游戏结束时 player 没有交换，所以 player 就是获胜者
    assign mode = (state == S_OVER_DRAW) ? (player ? MODE_P2_WIN : MODE_P1_WIN)
                                         : MODE_SCENE;

    // ---------- FSM ----------
    always @(posedge clk) begin
        if (!resetn) begin
            state    <= S_NEW_ROUND;
            player   <= 1'b0;
            score1   <= 2'd0;
            score2   <= 2'd0;
            last_hit <= 1'b0;
            count    <= 0;
        end else case (state)
            S_NEW_ROUND: state <= S_DRAW;

            S_DRAW:      state <= S_WAIT_DRAW;

            S_WAIT_DRAW: if (draw_done) state <= S_INPUT;

            S_INPUT:     if (fire) state <= S_SHOOT;

            S_SHOOT:     state <= S_WAIT_SHOT;

            S_WAIT_SHOT: if (shot_done) begin
                last_hit <= (result == RES_HIT);
                if (result == RES_HIT) begin
                    if (player) score2 <= score2 + 2'd1;
                    else        score1 <= score1 + 2'd1;
                end
                count <= 0;
                state <= S_SHOW;
            end

            S_SHOW: begin
                if (count == SHOW_N - 1) begin
                    if (last_hit && my_score == WIN_SCORE)
                        state <= S_OVER_DRAW;              // player 不交换 = 获胜者
                    else begin
                        player <= ~player;
                        state  <= last_hit ? S_NEW_ROUND : S_INPUT;
                    end
                end else
                    count <= count + 1'b1;
            end

            S_OVER_DRAW: state <= S_WAIT_OVER;

            S_WAIT_OVER: if (draw_done) state <= S_OVER;

            S_OVER:      state <= S_OVER;                  // 保持，直到 reset

            default:     state <= S_NEW_ROUND;
        endcase
    end
endmodule
