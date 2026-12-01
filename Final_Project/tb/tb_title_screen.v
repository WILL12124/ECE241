// tb_title_screen: 测试开始画面 title_screen
//
//   Test 1  prompt_on = 1：正好 307,200 次写入，每个 pixel 写一次，没有越界；done 在最后一次写入后的那一拍 pulse
//   Test 2  各区域的颜色：天空、地面、两个半圆、两个方块、按钮；标题 / 标签 / 按钮文字的墨水都在
//   Test 3  prompt_on = 0：按钮区域全是地面颜色，按钮以外和 Test 1 完全一样
//   Test 4  忙的时候再给 start 被忽略（不会多写，也不会从头开始）
// 结束时把 Test 1 的画面存成 sim/title_frame.ppm，可以直接打开看。
//
// 墨水 ROM 读 quartus/title_ink.mem（tools/build_title_screen.py 生成），所以要在 Final_Project/ 下运行。
`timescale 1ns/1ps

module tb_title_screen;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg resetn, start, prompt_on;
    wire [9:0] x;
    wire [8:0] y, colour;
    wire plot, done;

    title_screen #(.INK_FILE("quartus/title_ink.mem")) dut (
        .clk(clk), .resetn(resetn), .start(start), .prompt_on(prompt_on),
        .x(x), .y(y), .colour(colour), .plot(plot), .done(done)
    );

    reg [8:0] fb  [0:307199];
    reg [8:0] fb1 [0:307199];       // Test 1 的画面
    reg [1:0] hits [0:307199];      // 每个 pixel 被写了几次
    integer writes = 0, bad = 0, dones = 0, last_write_t = 0, done_t = 0;
    integer errors = 0;
    integer i, j, n, fd;
    reg [8:0] p;

    task check(input cond, input [511:0] msg);
        if (!cond) begin
            errors = errors + 1;
            $display("FAIL @%0t: %0s", $time, msg);
        end
    endtask

    always @(posedge clk) begin
        if (plot) begin
            writes = writes + 1;
            last_write_t = $time;
            if (x > 639 || y > 479) bad = bad + 1;
            else begin
                fb[y * 640 + x] <= colour;
                if (hits[y * 640 + x] != 2'd3) hits[y * 640 + x] = hits[y * 640 + x] + 1;
            end
        end
        if (done) begin
            dones = dones + 1;
            done_t = $time;
        end
    end

    task clear;
        for (i = 0; i < 307200; i = i + 1) hits[i] = 0;
    endtask

    task frame(input on);
        begin
            clear;
            writes = 0; dones = 0;
            @(negedge clk);
            prompt_on = on; start = 1;
            @(negedge clk);
            start = 0; prompt_on = ~on;     // 只在 start 那一拍有效，之后改掉也不影响
            wait (done);
            repeat (3) @(negedge clk);
        end
    endtask

    function [8:0] px(input integer xx, input integer yy);
        px = fb[yy * 640 + xx];
    endfunction

    // 数一个矩形里某个颜色的 pixel
    function integer count_in(input integer x0, input integer y0, input integer x1, input integer y1,
                              input [8:0] col);
        integer xx, yy, k;
        begin
            k = 0;
            for (yy = y0; yy <= y1; yy = yy + 1)
                for (xx = x0; xx <= x1; xx = xx + 1)
                    if (fb[yy * 640 + xx] == col) k = k + 1;
            count_in = k;
        end
    endfunction

    initial begin
        resetn = 0; start = 0; prompt_on = 1;
        repeat (3) @(negedge clk);
        resetn = 1;
        repeat (3) @(negedge clk);
        check(plot == 0, "plot should be 0 when idle");

        // ---------- Test 1 ----------
        $display("Test 1: one full frame with the prompt on");
        frame(1);
        check(writes == NUM_PIXELS, "should write exactly 307200 pixels");
        check(bad == 0, "write outside 640x480");
        check(dones == 1, "done should pulse once");
        check(done_t == last_write_t + 20, "done should come 1 cycle after the last write");
        n = 0;
        for (i = 0; i < 307200; i = i + 1) if (hits[i] != 1) n = n + 1;
        check(n == 0, "every pixel should be written exactly once");
        for (i = 0; i < 307200; i = i + 1) fb1[i] = fb[i];

        // ---------- Test 2 ----------
        $display("Test 2: colours of each area");
        check(px(5, 5)     == C_CREAM, "sky should be cream");
        check(px(320, 200) == C_CREAM, "sky between title and trajectory should be cream");
        check(px(5, 475)   == C_BG,    "ground should be navy");
        check(px(100, 250) == C_P1,    "P1 semicircle should be C_P1");
        check(px(540, 280) == C_P2,    "P2 semicircle should be C_P2");
        check(px(145, 295) == C_BG,    "P1 square should be navy");
        check(px(495, 295) == C_CREAM, "P2 square should be cream");
        check(px(40, 299)  == C_CREAM, "outside the semicircles should be cream");
        check(px(218, 403) == C_CREAM, "button background should be cream");
        n = count_in(0, 40, 639, 115, C_BG);
        $display("      title ink: %0d px", n);
        check(n > 5000, "title text missing");
        n = count_in(200, 150, 440, 200, C_BG);
        check(n > 100, "trajectory missing near its peak");
        check(count_in(120, 320, 180, 350, C_P1) > 50, "P1 label missing");
        check(count_in(460, 320, 520, 350, C_P2) > 50, "P2 label missing");
        n = count_in(215, 400, 424, 435, C_BG);
        $display("      button text: %0d px", n);
        check(n > 300, "PRESS ENTER text missing");

        fd = $fopen("sim/title_frame.ppm", "w");
        $fwrite(fd, "P3\n640 480\n7\n");
        for (j = 0; j < SCREEN_H; j = j + 1)
            for (i = 0; i < SCREEN_W; i = i + 1) begin
                p = fb[j * 640 + i];
                $fwrite(fd, "%0d %0d %0d\n", p[8:6], p[5:3], p[2:0]);
            end
        $fclose(fd);

        // ---------- Test 3 ----------
        $display("Test 3: prompt off -> button area is ground colour, rest unchanged");
        frame(0);
        check(writes == NUM_PIXELS, "second frame should also write 307200 pixels");
        check(count_in(215, 400, 424, 435, C_BG) == 210 * 36, "button area should be all navy");
        n = 0;
        for (j = 0; j < SCREEN_H; j = j + 1)
            for (i = 0; i < SCREEN_W; i = i + 1)
                if (!(i >= 215 && i <= 424 && j >= 400 && j <= 435) && fb[j * 640 + i] != fb1[j * 640 + i])
                    n = n + 1;
        check(n == 0, "pixels outside the button changed between blink phases");

        // ---------- Test 4 ----------
        $display("Test 4: start while busy is ignored");
        clear;
        writes = 0; dones = 0;
        @(negedge clk); prompt_on = 1; start = 1;
        @(negedge clk); start = 0;
        repeat (1000) @(negedge clk);
        start = 1; @(negedge clk); start = 0;
        wait (done);
        repeat (3) @(negedge clk);
        check(writes == NUM_PIXELS, "start during busy should not add writes");
        check(dones == 1, "start during busy should not add a done");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end

    initial begin
        #40_000_000;
        $display("FAILED: timeout");
        $finish;
    end
endmodule
