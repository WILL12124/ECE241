// tb_game_ctrl: 测试回合 FSM game_ctrl
//
// title_screen、scene_drawer 和 curve_walker 用 testbench 里的假模块代替：
//   假 title：收到 start_title 后忙 TITLE_LEN 个 cycle，然后 title_done pulse
//   假 drawer：收到 start_draw 后忙 DRAW_LEN 个 cycle，然后 draw_done pulse
//   假 walker：收到 start_shot 后忙 SHOT_LEN 个 cycle，然后 shot_done pulse，result = next_result
//   假 label：收到 start_label 后忙 LABEL_LEN 个 cycle，然后 label_done pulse
//   假 win：收到 start_win 后忙 WIN_LEN 个 cycle，然后 win_done pulse
// monitor 一直在检查：title 忙的时候 title_sel 必须是 1、mux_sel 是 0；drawer 忙的时候 title_sel、mux_sel 都是 0；
// walker 忙的时候 mux_sel 必须是 1；label 忙的时候 label_sel = 1、mux_sel = 0。
// 每次进入输入（input_en 变 1）之前，必须刚画过回合标签，而且画的是这一回合的 player。
//
//   Test 0  reset -> 开始画面：画 title，不 pos_load、不画场景；PRESS ENTER 每 BLINK 个 cycle 亮 / 灭交替；
//           开始画面上的 fire 被忽略；重画期间按 start_game 也能开始
//   Test 1  start_game -> pos_load、重画场景，然后进入输入，player = P1
//   Test 2  P1 未命中 -> 交换到 P2，不重画、没有 pos_load，比分不变
//   Test 3  P2 命中 -> score2 = 1，暂停期间 last_hit = 1，然后 pos_load + 重画，交换到 P1
//   Test 4  P1 连续命中 3 次（中间 P2 未命中）-> 画胜利画面（start_win 时 player = P1），win_done 之后 game_over
//   Test 5  game_over 之后保持，fire 被忽略；start_game -> 比分清零、P1 先手、pos_load + 重画，开始新的一局
//   Test 6  enable 之外的 fire（暂停期间）被忽略
//   Test 7  reset 回到开始画面，start_game 之后重新开始
//
// ModelSim：在 Final_Project/ 下  vsim -c -do sim/run_all.do
`timescale 1ns/1ps

module tb_game_ctrl;
    `include "params.vh"

    localparam SHOW = 10, DRAW_LEN = 20, SHOT_LEN = 15, TITLE_LEN = 25, BLINK = 60, LABEL_LEN = 8, WIN_LEN = 30;

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg resetn, fire, start_game;
    reg [1:0] next_result;
    reg draw_done, shot_done, title_done, label_done, win_done;
    reg [1:0] result;

    wire player, last_hit, mux_sel, input_en, start_draw, start_shot, pos_load, show_result, game_over;
    wire title_sel, start_title, prompt_on, label_sel, start_label, win_sel, start_win;
    wire [1:0] score1, score2;

    game_ctrl #(.SHOW_N(SHOW), .BLINK_N(BLINK)) dut (
        .clk(clk), .resetn(resetn),
        .start_game(start_game), .title_done(title_done), .label_done(label_done), .win_done(win_done), .fire(fire),
        .draw_done(draw_done), .shot_done(shot_done), .result(result),
        .player(player), .score1(score1), .score2(score2), .last_hit(last_hit),
        .mux_sel(mux_sel), .input_en(input_en),
        .start_draw(start_draw), .start_shot(start_shot), .pos_load(pos_load),
        .show_result(show_result), .game_over(game_over),
        .title_sel(title_sel), .start_title(start_title), .prompt_on(prompt_on),
        .label_sel(label_sel), .start_label(start_label),
        .win_sel(win_sel), .start_win(start_win)
    );

    integer errors = 0;
    integer draws = 0, shots = 0, loads = 0, show_len = 0, last_show_len = 0;
    integer draw_cnt = 0, shot_cnt = 0;
    integer titles = 0, title_cnt = 0, title_ons = 0, title_offs = 0, title_period = 0, last_title_t = -1, cyc = 0;
    integer labels = 0, label_cnt = 0, inputs = 0;
    reg draw_busy = 0, shot_busy = 0, title_busy = 0, label_busy = 0;
    reg label_player = 0, label_fresh = 0, prev_input = 0;
    integer wins = 0, win_cnt = 0, n_titles = 0;
    reg win_busy = 0, win_player = 0;
    reg prev_draw = 0, prev_shot = 0;
    always @(posedge clk) begin prev_draw <= start_draw; prev_shot <= start_shot; end

    task check(input cond, input [511:0] msg);
        if (!cond) begin
            errors = errors + 1;
            $display("FAIL @%0t: %0s", $time, msg);
        end
    endtask

    // ---------- 假 drawer / 假 walker + 计数 + monitor ----------
    always @(posedge clk) begin
        draw_done <= 0;
        shot_done <= 0;
        title_done <= 0;
        label_done <= 0;
        win_done <= 0;
        cyc = cyc + 1;
        prev_input <= input_en;
        if (!resetn) begin
            draw_busy <= 0; shot_busy <= 0; title_busy <= 0; label_busy <= 0; win_busy <= 0;
            label_fresh = 0;
        end else begin
            // 胜利画面
            if (start_win) begin
                wins = wins + 1;
                win_player = player;
                if (win_sel !== 1 || mux_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: start_win without win_sel", $time); end
                win_busy <= 1; win_cnt = 0;
            end else if (win_busy) begin
                if (win_sel !== 1 || mux_sel !== 0 || game_over !== 0) begin errors = errors + 1; $display("FAIL @%0t: bad selects while drawing the win screen", $time); end
                win_cnt = win_cnt + 1;
                if (win_cnt == WIN_LEN) begin win_busy <= 0; win_done <= 1; end
            end
            if ((draw_busy || label_busy || title_busy) && win_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: win_sel=1 while another drawer is busy", $time); end

            // 回合标签
            if (start_label) begin
                labels = labels + 1;
                label_player = player;
                if (label_sel !== 1 || mux_sel !== 0 || title_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: start_label without label_sel", $time); end
                label_busy <= 1; label_cnt = 0;
            end else if (label_busy) begin
                if (label_sel !== 1 || mux_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: label_sel=0 or mux_sel=1 while drawing the label", $time); end
                label_cnt = label_cnt + 1;
                if (label_cnt == LABEL_LEN) begin label_busy <= 0; label_done <= 1; label_fresh = 1; end
            end
            if (draw_busy && label_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: label_sel=1 while drawing the scene", $time); end
            if (input_en && !prev_input) begin
                inputs = inputs + 1;
                if (!label_fresh || label_player !== player) begin
                    errors = errors + 1;
                    $display("FAIL @%0t: entered input without drawing the label for player %0d", $time, player);
                end
                label_fresh = 0;
            end

            if (start_title) begin
                titles = titles + 1;
                if (prompt_on) title_ons = title_ons + 1; else title_offs = title_offs + 1;
                if (last_title_t >= 0) title_period = cyc - last_title_t;
                last_title_t = cyc;
                if (title_sel !== 1 || mux_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: start_title without title_sel", $time); end
                title_busy <= 1; title_cnt = 0;
            end else if (title_busy) begin
                if (title_sel === 1 && mux_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: mux_sel=1 on the title screen", $time); end
                title_cnt = title_cnt + 1;
                if (title_cnt == TITLE_LEN) begin title_busy <= 0; title_done <= 1; end
            end
            if (start_draw && title_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: title_sel=1 at start_draw", $time); end
            if (draw_busy && title_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: title_sel=1 while drawing", $time); end

            if (start_draw) begin
                draws = draws + 1;
                if (mux_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: mux_sel=1 at start_draw", $time); end
                draw_busy <= 1; draw_cnt = 0;
            end else if (draw_busy) begin
                if (mux_sel !== 0) begin errors = errors + 1; $display("FAIL @%0t: mux_sel=1 while drawing", $time); end
                draw_cnt = draw_cnt + 1;
                if (draw_cnt == DRAW_LEN) begin draw_busy <= 0; draw_done <= 1; end
            end

            if (start_shot) begin
                shots = shots + 1;
                if (mux_sel !== 1) begin errors = errors + 1; $display("FAIL @%0t: mux_sel=0 at start_shot", $time); end
                shot_busy <= 1; shot_cnt = 0;
            end else if (shot_busy) begin
                if (mux_sel !== 1) begin errors = errors + 1; $display("FAIL @%0t: mux_sel=0 while shooting", $time); end
                shot_cnt = shot_cnt + 1;
                if (shot_cnt == SHOT_LEN) begin shot_busy <= 0; shot_done <= 1; result <= next_result; end
            end

            if (pos_load) loads = loads + 1;

            // S_SHOW 的长度
            if (show_result) begin
                show_len = show_len + 1;
                if (mux_sel !== 1) begin errors = errors + 1; $display("FAIL @%0t: mux_sel=0 during show", $time); end
            end else if (show_len != 0) begin
                last_show_len = show_len; show_len = 0;
            end

            // pulse 只能高 1 个 cycle：前一拍和这一拍不能同时为 1
            if (start_draw && prev_draw) begin errors = errors + 1; $display("FAIL @%0t: start_draw wider than 1 cycle", $time); end
            if (start_shot && prev_shot) begin errors = errors + 1; $display("FAIL @%0t: start_shot wider than 1 cycle", $time); end
        end
    end

    // 打一发：等 input_en，按 fire，等这一发的 S_SHOW 结束
    task shoot(input [1:0] r);
        begin
            wait (input_en);
            @(negedge clk);
            next_result = r;
            fire = 1;
            @(negedge clk);
            fire = 0;
            wait (show_result);
            @(negedge clk);
        end
    endtask

    task wait_next;   // 等到下一个玩家可以输入，或者游戏结束
        begin
            wait (!show_result);
            wait (input_en || game_over);
            @(negedge clk);
        end
    endtask

    task press_start;
        begin
            @(negedge clk); start_game = 1;
            @(negedge clk); start_game = 0;
        end
    endtask

    initial begin
        resetn = 0; fire = 0; start_game = 0; next_result = RES_OFF; result = RES_OFF;
        draw_done = 0; shot_done = 0; title_done = 0; label_done = 0; win_done = 0;
        repeat (3) @(negedge clk);
        resetn = 1;

        // ---------- Test 0 ----------
        $display("Test 0: reset -> title screen, blinking prompt, waits for start_game");
        repeat (4 * BLINK + 10) @(negedge clk);
        check(title_sel == 1, "should still be on the title screen");
        check(titles == 5, "title should be redrawn once per BLINK cycles (5 draws in 4 periods)");
        check(title_ons == 3 && title_offs == 2, "prompt should alternate on / off, starting on");
        check(title_period == BLINK, "blink period should be BLINK_N cycles");
        if (title_period != BLINK) $display("      blink period = %0d", title_period);
        check(loads == 0 && draws == 0 && labels == 0, "title screen should not pos_load, draw the scene or the label");
        check(input_en == 0, "input_en should be 0 on the title screen");
        fire = 1; @(negedge clk); fire = 0;
        repeat (5) @(negedge clk);
        check(shots == 0 && title_sel == 1, "fire should be ignored on the title screen");
        // 在重画期间（title 忙）按 start_game
        wait (start_title); @(negedge clk);
        repeat (5) @(negedge clk);
        check(title_busy == 1, "test setup: title should be busy");
        press_start;

        // ---------- Test 1 ----------
        $display("Test 1: start_game -> new round, draw scene, input");
        wait (input_en);
        @(negedge clk);
        check(title_sel == 0, "title_sel should be 0 after the game starts");
        check(loads == 1, "expected 1 pos_load after reset");
        check(draws == 1, "expected 1 draw after reset");
        check(labels == 1 && label_player == 0, "label should be drawn once, for P1, before the first input");
        check(player == 0, "first player is not P1");
        check(mux_sel == 1, "mux_sel != 1 in S_INPUT");
        check(score1 == 0 && score2 == 0, "scores not 0 after reset");

        // ---------- Test 2 ----------
        $display("Test 2: P1 miss (wall) -> swap, no redraw");
        shoot(RES_WALL);
        check(last_hit == 0, "last_hit should be 0 after a miss");
        wait_next;
        check(player == 1, "player did not swap to P2 after miss");
        check(draws == 1, "miss should not redraw");
        check(labels == 2 && label_player == 1, "miss should redraw the label for P2");
        check(loads == 1, "miss should not pos_load");
        check(score1 == 0 && score2 == 0, "score changed after miss");
        @(negedge clk);
        check(last_show_len == SHOW, "S_SHOW length is not SHOW_N");
        if (last_show_len != SHOW) $display("      show length = %0d", last_show_len);

        // ---------- Test 3 ----------
        $display("Test 3: P2 hit -> score2=1, pos_load, redraw, swap");
        shoot(RES_HIT);
        check(last_hit == 1, "last_hit should be 1 during show after hit");
        check(score2 == 1 && score1 == 0, "score2 should be 1");
        // Test 6：暂停期间按 fire 应该没用
        fire = 1; @(negedge clk); fire = 0;
        wait_next;
        check(shots == 2, "fire during S_SHOW should be ignored");
        check(player == 0, "player did not swap to P1 after hit");
        check(draws == 2, "hit should redraw");
        check(loads == 2, "hit should pos_load");
        check(labels == 3 && label_player == 0, "hit should redraw the scene and then the label for P1");

        // ---------- Test 4 ----------
        $display("Test 4: P1 hits 3 times -> P1 wins");
        shoot(RES_HIT);  wait_next;      // P1 1:1
        check(score1 == 1 && player == 1, "after P1 hit 1");
        shoot(RES_OFF);  wait_next;      // P2 出界
        check(player == 0, "after P2 off-screen");
        shoot(RES_HIT);  wait_next;      // P1 2:1
        check(score1 == 2, "after P1 hit 2");
        shoot(RES_WALL); wait_next;      // P2 撞墙
        shoot(RES_HIT);  wait_next;      // P1 3:1 -> 结束
        check(score1 == 3 && score2 == 1, "final score should be 3:1");
        check(game_over == 1, "game_over not set after 3rd hit");
        check(wins == 1 && win_player == 0, "win screen should be drawn once, for P1");
        check(draws == 4, "expected 4 scene draws total (2 + 2 hits; the win screen is not a scene draw)");
        check(loads == 4, "expected 4 pos_load total");
        check(mux_sel == 0, "mux_sel should be 0 in S_OVER");
        check(player == 0, "player should stay as winner P1");
        check(labels == 7 && inputs == 7, "every turn should start with a label (7 turns)");
        check(label_sel == 0, "label_sel should be 0 in S_OVER");

        // ---------- Test 5 ----------
        $display("Test 5: game over holds, fire ignored");
        fire = 1; @(negedge clk); fire = 0;
        repeat (100) @(negedge clk);
        check(game_over == 1, "game_over did not hold");
        check(shots == 7, "fire after game over should be ignored");
        check(input_en == 0, "input_en should be 0 after game over");
        check(wins == 1, "win screen should be drawn only once");

        $display("Test 5b: start_game on the win screen restarts the game");
        n_titles = titles;
        press_start;
        wait (input_en); @(negedge clk);
        check(game_over == 0 && score1 == 0 && score2 == 0, "restart should clear the scores");
        check(player == 0, "P1 should start the new game");
        check(loads == 5 && draws == 5, "restart should pos_load and redraw the scene");
        check(title_sel == 0 && titles == n_titles, "restart should not go back to the title screen");
        shoot(RES_HIT); wait_next;
        check(score1 == 1 && player == 1, "new game should count from 0");

        // ---------- Test 7 ----------
        $display("Test 7: reset -> title screen, start_game restarts the game");
        titles = 0;
        resetn = 0; @(negedge clk); @(negedge clk); resetn = 1;
        check(score1 == 0 && score2 == 0 && player == 0 && game_over == 0, "reset did not clear state");
        repeat (TITLE_LEN + 10) @(negedge clk);
        check(title_sel == 1 && titles == 1 && prompt_on == 1, "reset should go back to the title screen");
        check(draws == 6 && loads == 6, "title screen should not draw the scene");
        press_start;
        wait (input_en); @(negedge clk);
        check(draws == 7 && loads == 7, "start_game should pos_load and redraw");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end

    initial begin
        #2_000_000;
        $display("FAILED: timeout");
        $finish;
    end
endmodule
