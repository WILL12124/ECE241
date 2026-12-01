// game_ctrl: 整个游戏的回合 FSM（manual §6.11）
//
// 开始画面：reset 后先画 title_screen，PRESS ENTER 每 BLINK_N 个 cycle 亮 / 灭一次（每次重画一遍），
//   按 Enter（或 KEY3）进入第一局
// 新一局：pos_load -> 重画场景 -> 画回合标签 -> 等待输入 -> 发射 -> 等 walker 结束 -> 暂停 1 秒
//   命中：比分 +1；到 3 分就画胜利画面（win_screen），否则交换玩家并重新开一局（重画，清掉旧曲线）
//   未命中：交换玩家，重画左上角的回合标签，回到输入（不重画场景，曲线留在屏幕上）
// 胜利画面上按 Enter（或 KEY3）：比分清零，P1 先手，直接开始新的一局（不回开始画面）
//
// 所有输出都是由 state 直接译码的（Moore）。mux_sel 是电平，不是 pulse。
// start_draw / start_shot / pos_load 所在的 state 只停留 1 个 cycle，所以它们是 1 个 cycle 的 pulse。
//
// 参数 SHOW_N：S_SHOW 停留的 cycle 数。上板用 SHOW_CYCLES（1 秒），仿真时用 #(.SHOW_N(10))
// 参数 BLINK_N：开始画面亮 / 灭各多少个 cycle。上板用 BLINK_CYCLES（0.5 秒）
module game_ctrl #(
    parameter SHOW_N  = 50_000_000,
    parameter BLINK_N = 25_000_000
) (
    input clk, resetn,
    input start_game,               // 开始画面上按 Enter 或 KEY3（1-cycle pulse）
    input title_done,               // from title_screen
    input label_done,               // from turn_label
    input win_done,                 // from win_screen
    input fire,                     // from coef_entry
    input draw_done,                // from scene_drawer
    input shot_done,                // from curve_walker (done)
    input [1:0] result,             // from curve_walker
    output reg player,              // 0 = P1, 1 = P2（也就是 walker 的 dir）
    output reg [1:0] score1, score2,
    output reg last_hit,
    output mux_sel,                 // 0 = scene_drawer, 1 = curve_walker
    output input_en, start_draw, start_shot, pos_load,
    output show_result,             // 给 status_display：S_SHOW 期间为 1
    output game_over,
    output title_sel,               // 1 = VGA 接 title_screen（开始画面期间）
    output start_title,             // title_screen 的 start pulse
    output label_sel,               // 1 = VGA 接 turn_label（画回合标签期间）
    output start_label,             // turn_label 的 start pulse
    output win_sel,                 // 1 = VGA 接 win_screen（画胜利画面期间）
    output start_win,               // win_screen 的 start pulse（winner = player）
    output reg prompt_on            // 这一遍开始画面画不画 PRESS ENTER 按钮
);
    `include "params.vh"

    localparam S_NEW_ROUND = 4'd0, S_DRAW      = 4'd1, S_WAIT_DRAW = 4'd2,
               S_INPUT     = 4'd3, S_SHOOT     = 4'd4, S_WAIT_SHOT = 4'd5,
               S_SHOW      = 4'd6, S_OVER_DRAW = 4'd7, S_WAIT_OVER = 4'd8,
               S_OVER      = 4'd9,
               S_TITLE_DRAW = 4'd10, S_TITLE_WAIT = 4'd11, S_TITLE = 4'd12,
               S_LABEL     = 4'd13, S_WAIT_LABEL = 4'd14;

    localparam COUNT_MAX = (SHOW_N > BLINK_N) ? SHOW_N : BLINK_N;

    reg [3:0] state;
    reg [$clog2(COUNT_MAX+1)-1:0] count;  // S_SHOW 和开始画面闪烁共用的计时器

    // 当前射击者的比分（S_WAIT_SHOT 已经加过 1）
    wire [1:0] my_score = player ? score2 : score1;

    // ---------- 由 state 译码的输出 ----------
    assign mux_sel     = (state == S_INPUT) || (state == S_SHOOT) ||
                         (state == S_WAIT_SHOT) || (state == S_SHOW);
    assign pos_load    = (state == S_NEW_ROUND);
    assign start_draw  = (state == S_DRAW);
    assign input_en    = (state == S_INPUT);
    assign start_shot  = (state == S_SHOOT);
    assign show_result = (state == S_SHOW);
    assign game_over   = (state == S_OVER);
    assign title_sel   = (state == S_TITLE_DRAW) || (state == S_TITLE_WAIT) || (state == S_TITLE);
    assign start_title = (state == S_TITLE_DRAW);
    assign label_sel   = (state == S_LABEL) || (state == S_WAIT_LABEL);
    assign start_label = (state == S_LABEL);
    assign win_sel     = (state == S_OVER_DRAW) || (state == S_WAIT_OVER);
    assign start_win   = (state == S_OVER_DRAW);
    // 游戏结束时 player 没有交换，所以 player 就是获胜者（win_screen 在 start_win 时锁存）

    // ---------- FSM ----------
    always @(posedge clk) begin
        if (!resetn) begin
            state     <= S_TITLE_DRAW;
            player    <= 1'b0;
            score1    <= 2'd0;
            score2    <= 2'd0;
            last_hit  <= 1'b0;
            count     <= 0;
            prompt_on <= 1'b1;
        end else case (state)
            // ---------- 开始画面 ----------
            // count 从 S_TITLE_DRAW 这一拍开始数（它算第 0 拍），包括重画的 6 ms，
            // 所以两次 start_title 之间正好 BLINK_N 个 cycle
            S_TITLE_DRAW: begin
                count <= 1;
                state <= S_TITLE_WAIT;
            end

            // 重画期间按 Enter 也算：直接开始，scene_drawer 会把整个屏幕重画一遍，
            // title_screen 剩下的 pixel 因为 title_sel = 0 不会写进 VGA
            S_TITLE_WAIT: begin
                count <= count + 1'b1;
                if (start_game)      state <= S_NEW_ROUND;
                else if (title_done) state <= S_TITLE;
            end

            S_TITLE: begin
                count <= count + 1'b1;
                if (start_game) state <= S_NEW_ROUND;
                else if (count >= BLINK_N - 1) begin
                    prompt_on <= ~prompt_on;
                    state     <= S_TITLE_DRAW;
                end
            end

            // ---------- 游戏 ----------
            S_NEW_ROUND: state <= S_DRAW;

            S_DRAW:      state <= S_WAIT_DRAW;

            S_WAIT_DRAW: if (draw_done) state <= S_LABEL;

            // 回合标签：player 已经是这一回合的射击者
            S_LABEL:      state <= S_WAIT_LABEL;

            S_WAIT_LABEL: if (label_done) state <= S_INPUT;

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
                        state  <= last_hit ? S_NEW_ROUND : S_LABEL;
                    end
                end else
                    count <= count + 1'b1;
            end

            S_OVER_DRAW: state <= S_WAIT_OVER;

            S_WAIT_OVER: if (win_done) state <= S_OVER;

            // 按 Enter / KEY3 重新开始：比分清零，P1 先手，新的一局（新地图、新位置）
            S_OVER: if (start_game) begin
                score1   <= 2'd0;
                score2   <= 2'd0;
                player   <= 1'b0;
                last_hit <= 1'b0;
                state    <= S_NEW_ROUND;
            end

            default:     state <= S_TITLE_DRAW;
        endcase
    end
endmodule
