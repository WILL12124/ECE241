// tb_game_ctrl: 测试回合 FSM game_ctrl
//
// scene_drawer 和 curve_walker 用 testbench 里的假模块代替：
//   假 drawer：收到 start_draw 后忙 DRAW_LEN 个 cycle，然后 draw_done pulse
//   假 walker：收到 start_shot 后忙 SHOT_LEN 个 cycle，然后 shot_done pulse，result = next_result
// 两个 monitor 一直在检查：drawer 忙的时候 mux_sel 必须是 0，walker 忙的时候 mux_sel 必须是 1。
//
//   Test 1  reset -> pos_load、重画（MODE_SCENE），然后进入输入，player = P1
//   Test 2  P1 未命中 -> 交换到 P2，不重画、没有 pos_load，比分不变
//   Test 3  P2 命中 -> score2 = 1，暂停期间 last_hit = 1，然后 pos_load + 重画，交换到 P1
//   Test 4  P1 连续命中 3 次（中间 P2 未命中）-> 画 MODE_P1_WIN，draw_done 之后 game_over
//   Test 5  game_over 之后保持，fire 被忽略
//   Test 6  enable 之外的 fire（暂停期间）被忽略
//   Test 7  reset 回到初始状态
//
// ModelSim：在 Final_Project/ 下  vsim -c -do sim/run_all.do
`timescale 1ns/1ps

module tb_game_ctrl;
    `include "params.vh"

    localparam SHOW = 10, DRAW_LEN = 20, SHOT_LEN = 15;

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg resetn, fire;
    reg [1:0] next_result;
    reg draw_done, shot_done;
    reg [1:0] result;

    wire player, last_hit, mux_sel, input_en, start_draw, start_shot, pos_load, show_result, game_over;
    wire [1:0] score1, score2, mode;

    game_ctrl #(.SHOW_N(SHOW)) dut (
        .clk(clk), .resetn(resetn), .fire(fire),
        .draw_done(draw_done), .shot_done(shot_done), .result(result),
        .player(player), .score1(score1), .score2(score2), .last_hit(last_hit),
        .mux_sel(mux_sel), .mode(mode), .input_en(input_en),
        .start_draw(start_draw), .start_shot(start_shot), .pos_load(pos_load),
        .show_result(show_result), .game_over(game_over)
    );

    integer errors = 0;
    integer draws = 0, shots = 0, loads = 0, show_len = 0, last_show_len = 0;
    integer draw_cnt = 0, shot_cnt = 0;
    reg draw_busy = 0, shot_busy = 0;
    reg [1:0] last_mode;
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
        if (!resetn) begin
            draw_busy <= 0; shot_busy <= 0;
        end else begin
            if (start_draw) begin
                draws = draws + 1;
                last_mode = mode;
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

    initial begin
        resetn = 0; fire = 0; next_result = RES_OFF; result = RES_OFF;
        draw_done = 0; shot_done = 0;
        repeat (3) @(negedge clk);
        resetn = 1;

        // ---------- Test 1 ----------
        $display("Test 1: reset -> new round, draw scene, input");
        wait (input_en);
        @(negedge clk);
        check(loads == 1, "expected 1 pos_load after reset");
        check(draws == 1, "expected 1 draw after reset");
        check(last_mode == MODE_SCENE, "first draw mode is not MODE_SCENE");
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
        check(last_mode == MODE_SCENE, "redraw mode is not MODE_SCENE");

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
        check(last_mode == MODE_P1_WIN, "win screen mode is not MODE_P1_WIN");
        check(draws == 5, "expected 5 draws total (2 + 2 hits + win screen)");
        check(loads == 4, "expected 4 pos_load total");
        check(mux_sel == 0, "mux_sel should be 0 in S_OVER");
        check(player == 0, "player should stay as winner P1");

        // ---------- Test 5 ----------
        $display("Test 5: game over holds, fire ignored");
        fire = 1; @(negedge clk); fire = 0;
        repeat (100) @(negedge clk);
        check(game_over == 1, "game_over did not hold");
        check(shots == 7, "fire after game over should be ignored");
        check(input_en == 0, "input_en should be 0 after game over");

        // ---------- Test 7 ----------
        $display("Test 7: reset restarts the game");
        resetn = 0; @(negedge clk); @(negedge clk); resetn = 1;
        check(score1 == 0 && score2 == 0 && player == 0 && game_over == 0, "reset did not clear state");
        wait (input_en); @(negedge clk);
        check(draws == 6 && loads == 5, "reset should pos_load and redraw");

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
