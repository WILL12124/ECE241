// tb_graph_war_top: 整个系统连起来的 smoke test
//
// vga_adapter 和 PS2_Controller 用 tb/top_stubs.v 里的替身（见那个文件的说明）。
// rate_div 用 RATE=4，暂停用 SHOW=10，这样一局只要几十万个 cycle。
// 开始画面闪烁用 BLINK=400,000（比画一遍的 307,200 长）。
//
//   Test 0  reset -> 开始画面：画满 307,200 个 pixel，按钮亮；下一遍按钮灭；P1/P2 位置不变
//   Test 1  按 Enter -> 画出整个场景（307,200 次写入）+ 左上角回合标签（88x22）；第一局已经是随机地图；
//           P1/P2 sprite 和 sprite ROM 逐 pixel 一致；圆心、背景颜色正确；标签是黄色的 PIKACHU；LEDR9 = 轮到 P1
//   Test 2  P1 用键盘输入 2、5 -> HEX1/HEX0 显示 2 5
//   Test 3  P1 按 Enter -> 画出 P1（黄色）的曲线；未命中 -> 不重画场景，只重画标签（紫色的 GENGAR），轮到 P2（LEDR8）
//   Test 4  P2 用 debug mode（SW9 + KEY1/KEY3）发射 -> 画出 P2（紫色）的曲线，回到 P1，标签变回 PIKACHU
//   Test 5  P1 只用键盘：Backspace 清零、- 变号、Tab 切到 b，输入 a=-30、b=64，Enter 发射
//   Test 6  再 reset 一次，用 KEY3 离开开始画面
//   Test 7  把 walker 的 result 强制成 HIT，打 5 发（P1、P2 轮流命中）-> P1 3:2 获胜：胜利画面是 win_screen 画的，
//           正中间是放大的 Pikachu，标题是黄字；HEX 显示游戏结束；按 Enter -> 比分清零，P1 先手，画出新的场景
//   全程：VGA 没有越界的写入
// 结束时把画面存成 sim/top_frame.ppm，可以直接打开看。
//
// 编译：iverilog -Isrc tb/tb_graph_war_top.v tb/top_stubs.v src/*.v（去掉真的 vga_*.v）
`timescale 1ns/1ps

module tb_graph_war_top;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg [3:0] KEY;
    reg [9:0] SW;
    wire PS2_CLK, PS2_DAT;
    wire [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0;
    wire [9:0] LEDR;
    wire [7:0] VGA_R, VGA_G, VGA_B;
    wire VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK;

    graph_war_top #(.RATE(4), .SHOW(10), .BLINK(400_000), .TITLE_INK("quartus/title_ink.mem")) dut (
        .CLOCK_50(clk), .KEY(KEY), .SW(SW), .PS2_CLK(PS2_CLK), .PS2_DAT(PS2_DAT),
        .HEX5(HEX5), .HEX4(HEX4), .HEX3(HEX3), .HEX2(HEX2), .HEX1(HEX1), .HEX0(HEX0),
        .LEDR(LEDR),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N), .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK)
    );

    localparam [6:0] SEG_2 = 7'b0100100, SEG_5 = 7'b0010010, SEG_0 = 7'b1000000;
    localparam [6:0] SEG_MINUS = 7'b0111111, SEG_BLANK = 7'b1111111;

    integer errors = 0;
    integer i, j, n1, n2, writes_before, fd;
    reg [8:0] p;
    reg [8:0] p1y_now, p2y_now;

    task check(input cond, input [511:0] msg);
        if (!cond) begin
            errors = errors + 1;
            $display("FAIL @%0t: %0s", $time, msg);
        end
    endtask

    // 按一下 KEY[k]（active-low），按住几个 cycle 让 synchroniser 看到
    task press(input integer k);
        begin
            @(negedge clk); KEY[k] = 0;
            repeat (6) @(negedge clk);
            KEY[k] = 1;
            repeat (6) @(negedge clk);
        end
    endtask

    // 键盘：按下再松开（make code，然后 F0 + make code）
    task tap(input [7:0] code);
        begin
            dut.ps2.send_byte(code);
            dut.ps2.send_byte(PS2_BREAK);
            dut.ps2.send_byte(code);
        end
    endtask

    // 等这一发打完、进入下一次输入（或游戏结束）
    task wait_turn;
        begin
            wait (dut.show_result);
            wait (!dut.show_result);
            wait (dut.input_en || dut.game_over);
            repeat (5) @(negedge clk);
        end
    endtask

    // 玩家 sprite：以 (cx, cy) 为中心的 33x33 区域，和 sprite ROM 逐 pixel 比较。
    // base = ROM 里的第一行（P1 = 0，P2 = 33）；透明色 1C7 的地方应该是背景（sprite 旁边不会有障碍物）
    task check_sprite(input integer cx, input integer cy, input integer base, input [511:0] msg);
        integer r, c, bad, opaque;
        reg [8:0] rom;
        begin
            bad = 0; opaque = 0;
            for (r = 0; r < 33; r = r + 1)
                for (c = 0; c < 33; c = c + 1) begin
                    rom = dut.scene.icon.sprite_rom.mem[(base + r) * 36 + c];
                    if (rom != 9'h1C7) opaque = opaque + 1;
                    if (dut.vga.pixel(cx - 16 + c, cy - 16 + r) != ((rom != 9'h1C7) ? rom : C_BG))
                        bad = bad + 1;
                end
            check(opaque > 100, "sprite ROM looks empty (.mif not loaded?)");
            check(bad == 0, msg);
            if (bad != 0) $display("      %0d sprite pixels differ", bad);
        end
    endtask

    // 左上角回合标签：框里只有背景色和这个玩家的颜色（曲线不会画进来），字的 pixel 数正确
    localparam LABEL_INK = 428;             // "PIKACHU" 和 "GENGAR" 正好都是 107 个字体 pixel x 4
    task check_label(input who, input [511:0] msg);
        integer x, y, ink, other;
        reg [8:0] want;
        begin
            want = who ? C_CURVE2 : C_CURVE1;
            ink = 0; other = 0;
            for (y = LBL_Y0; y < LBL_Y0 + LBL_H; y = y + 1)
                for (x = LBL_X0; x < LBL_X0 + LBL_W; x = x + 1)
                    if (dut.vga.pixel(x, y) == want) ink = ink + 1;
                    else if (dut.vga.pixel(x, y) != C_BG) other = other + 1;
            check(ink == LABEL_INK && other == 0, msg);
            if (ink != LABEL_INK || other != 0) $display("      label: %0d ink pixels, %0d other pixels", ink, other);
        end
    endtask

    // 数画面上某个颜色的 pixel
    function integer count_colour(input [8:0] col);
        integer x, y, n;
        begin
            n = 0;
            for (y = 0; y < SCREEN_H; y = y + 1)
                for (x = 0; x < SCREEN_W; x = x + 1)
                    if (dut.vga.pixel(x, y) == col) n = n + 1;
            count_colour = n;
        end
    endfunction

    initial begin
        KEY = 4'b1110; SW = 10'd0;            // KEY0 按下 = reset
        repeat (5) @(negedge clk);
        KEY[0] = 1;

        // ---------- Test 0 ----------
        $display("Test 0: reset shows the title screen");
        wait (dut.title_done);
        repeat (5) @(negedge clk);
        check(dut.vga.writes == NUM_PIXELS, "title screen should write exactly 307200 pixels");
        check(dut.vga.pixel(5, 5) == C_CREAM, "title sky should be cream");
        check(dut.vga.pixel(5, 475) == C_BG, "title ground should be navy");
        check(dut.vga.pixel(218, 403) == C_CREAM, "PRESS ENTER button should be on");
        check(dut.input_en == 0 && dut.pos_load == 0, "game should not start before Enter");
        tap(KEY_5);                           // 数字键在开始画面上没用
        check(dut.title_sel == 1 && dut.a == 0, "digit keys should be ignored on the title screen");
        wait (dut.start_title);
        wait (dut.title_done);
        repeat (5) @(negedge clk);
        check(dut.vga.pixel(218, 403) == C_BG, "PRESS ENTER button should blink off");
        check(dut.vga.pixel(5, 5) == C_CREAM, "rest of the title screen should stay");

        // ---------- Test 1 ----------
        $display("Test 1: Enter starts the game and draws the scene");
        writes_before = dut.vga.writes;
        tap(KEY_ENTER);
        wait (dut.input_en);
        repeat (5) @(negedge clk);
        p1y_now = dut.p1y; p2y_now = dut.p2y;
        check(dut.vga.writes - writes_before == NUM_PIXELS + LBL_W * LBL_H,
              "scene + label should write exactly 307200 + 88*22 pixels");
        check_label(0, "label should say PIKACHU in yellow");
        check(dut.input_en == 1 && dut.mux_sel == 1, "the Enter that starts the game should not also fire");
        check_sprite(P1X, p1y_now, 0,  "P1 sprite does not match the sprite ROM");
        check_sprite(P2X, p2y_now, 33, "P2 sprite does not match the sprite ROM");
        // 有了开始画面以后，第一局的 pos_load 在按 Enter 的时候才发生，所以地图已经是随机的（不再是 OBS_DEFAULT）
        check(dut.obs !== OBS_DEFAULT, "first round should use a random obstacle map, not the reset default");
        for (i = 0; i < OBS_N; i = i + 1)
            check(dut.vga.pixel(dut.obs[25*i +: 10], dut.obs[25*i + 10 +: 9]) == C_OBS,
                  "obstacle colour at a circle centre");
        check(dut.vga.pixel(OBS_X_MIN - 1, 320) == C_BG, "nothing left of the obstacle area");
        check(dut.vga.pixel(320, 0) == C_BG, "background colour");
        check(LEDR[9] == 1 && LEDR[8] == 0, "LEDR9 should show P1's turn");
        check(HEX5 == SEG_0 && HEX4 == SEG_0, "scores should show 0 0");

        // ---------- Test 2 ----------
        $display("Test 2: P1 types 2 5 on the keyboard");
        tap(KEY_2);
        tap(KEY_5);
        check(dut.a == 25, "a should be 25");
        check(HEX1 == SEG_2 && HEX0 == SEG_5, "HEX1/HEX0 should show 2 5");

        // ---------- Test 3 ----------
        $display("Test 3: P1 fires with Enter");
        writes_before = dut.vga.writes;
        tap(KEY_ENTER);
        wait_turn;
        n1 = count_colour(C_CURVE1);
        $display("      P1 result=%b, %0d curve pixels", dut.result, n1);
        check(n1 > 0, "no P1 curve pixels on screen");
        if (dut.result != RES_HIT) begin
            check(dut.vga.writes - writes_before == n1 + LBL_W * LBL_H, "miss should only draw the curve and the label");
            check_label(1, "label should say GENGAR in purple after P1 misses");
            check(LEDR[8] == 1 && LEDR[9] == 0, "LEDR8 should show P2's turn");
        end

        // ---------- Test 4 ----------
        $display("Test 4: P2 fires in debug mode (SW9, KEY1 = a, KEY3 = fire)");
        SW = 10'b10_0000_0101;                // SW9 = 1，SW[7:0] = 5 -> a = 20
        press(1);
        check(dut.a == 20, "debug KEY1 should load a = 4*SW = 20");
        press(3);
        wait_turn;
        n2 = count_colour(C_CURVE2);
        $display("      P2 result=%b, %0d curve pixels", dut.result, n2);
        check(n2 > 0, "no P2 curve pixels on screen");
        check(dut.player == 0, "should be P1's turn again");
        check_label(0, "label should say PIKACHU again");

        // ---------- Test 5 ----------
        $display("Test 5: P1 edits a and b with Backspace, minus and Tab");
        SW = 10'd0;                           // 回到键盘模式
        check(dut.a == 25 && LEDR[0] == 1, "P1's a should still be 25, field a selected");
        tap(KEY_BKSP);
        check(dut.a == 0, "Backspace should clear a");
        tap(KEY_3); tap(KEY_0); tap(KEY_MINUS);
        check(dut.a == -30, "a should be -30");
        check(HEX3 == SEG_MINUS, "HEX3 should show the minus sign");
        tap(KEY_TAB);
        check(LEDR[1] == 1 && LEDR[0] == 0, "Tab should select field b (LEDR1)");
        check(HEX3 == SEG_BLANK && HEX0 == SEG_0, "b should show as 0");
        tap(KEY_6); tap(KEY_4);
        check(dut.b == 64, "b should be 64");
        check(dut.a == -30, "editing b should not change a");
        tap(KEY_TAB); tap(KEY_TAB);
        check(LEDR[0] == 1, "two more Tabs should wrap back to field a");
        tap(KEY_MINUS); tap(KEY_MINUS);
        check(dut.a == -30, "pressing minus twice should restore the sign");
        writes_before = dut.vga.writes;
        tap(KEY_ENTER);
        wait_turn;
        $display("      P1 result=%b, %0d pixels written", dut.result, dut.vga.writes - writes_before);
        check(dut.vga.writes > writes_before, "keyboard fire should draw a curve");
        check(dut.game_over || dut.player == 1 || dut.result == RES_HIT, "turn should pass to P2 after a miss");

        // 存一张画面
        fd = $fopen("sim/top_frame.ppm", "w");
        $fwrite(fd, "P3\n640 480\n7\n");
        for (j = 0; j < SCREEN_H; j = j + 1)
            for (i = 0; i < SCREEN_W; i = i + 1) begin
                p = dut.vga.pixel(i, j);
                $fwrite(fd, "%0d %0d %0d\n", p[8:6], p[5:3], p[2:0]);
            end
        $fclose(fd);

        // ---------- Test 6 ----------
        $display("Test 6: reset again, KEY3 leaves the title screen");
        KEY[0] = 0; repeat (5) @(negedge clk); KEY[0] = 1;
        wait (dut.title_done);
        repeat (5) @(negedge clk);
        check(dut.title_sel == 1 && dut.vga.pixel(5, 5) == C_CREAM, "reset should show the title screen again");
        press(3);
        wait (dut.input_en);
        repeat (5) @(negedge clk);
        check(dut.vga.pixel(320, 0) == C_BG, "KEY3 should start the game and draw the scene");
        check(dut.score1 == 0 && dut.score2 == 0, "scores should be 0 after reset");

        // ---------- Test 7 ----------
        $display("Test 7: forced hits until P1 wins, then Enter restarts");
        force dut.result = RES_HIT;
        for (i = 0; i < 5; i = i + 1) begin
            tap(KEY_ENTER);
            wait_turn;
        end
        release dut.result;
        check(dut.game_over == 1 && dut.score1 == 3 && dut.score2 == 2, "P1 should win 3:2");
        check(dut.vga.pixel(5, 5) == C_BG, "win screen background");
        // sprite 放大 8 倍，左上角 (188,118)：ROM (col 9, row 16) 是 Pikachu 身上的一个不透明 pixel
        check(dut.vga.pixel(188 + 9*8 + 4, 118 + 16*8 + 4) == dut.win.icon.sprite_rom.mem[16 * 36 + 9],
              "win screen should show the enlarged Pikachu");
        check(dut.win.icon.sprite_rom.mem[16 * 36 + 9] != 9'h1C7, "test setup: that sprite pixel should be opaque");
        n1 = 0;
        for (j = 30; j < 70; j = j + 1)
            for (i = 0; i < SCREEN_W; i = i + 1)
                if (dut.vga.pixel(i, j) == C_CURVE1) n1 = n1 + 1;
        check(n1 > 1000, "PIKACHU WINS! title should be yellow");
        n1 = 0;
        for (j = 420; j < 440; j = j + 1)
            for (i = 0; i < SCREEN_W; i = i + 1)
                if (dut.vga.pixel(i, j) == C_CREAM) n1 = n1 + 1;
        check(n1 > 500, "PRESS ENTER TO RESTART should be on the win screen");
        tap(KEY_ENTER);
        wait (dut.input_en);
        repeat (5) @(negedge clk);
        check(dut.game_over == 0 && dut.score1 == 0 && dut.score2 == 0 && dut.player == 0,
              "Enter on the win screen should restart with 0:0, P1 first");
        check(dut.vga.pixel(320, 0) == C_BG && dut.title_sel == 0, "restart should draw a new scene");
        check_label(0, "new game label should say PIKACHU");

        check(dut.vga.bad_writes == 0, "VGA write outside 640x480");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end

    initial begin
        #200_000_000;
        $display("FAILED: timeout");
        $finish;
    end
endmodule
