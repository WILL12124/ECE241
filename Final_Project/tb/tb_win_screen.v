// tb_win_screen: 测试游戏结束画面 win_screen
//
//   Test 1  winner = P1：正好 307,200 次写入，每个 pixel 写一次；done 在最后一次写入后的那一拍 pulse；
//           放大 8 倍的 sprite 和 sprite ROM 逐 pixel 一致（透明的地方是圆的颜色或背景）；
//           标题是 C_CURVE1 的字，PRESS ENTER TO RESTART 是 C_CREAM 的字；四个角是背景
//   Test 2  winner = P2：同样的检查，sprite 用 Gengar，标题是 C_CURVE2
//   Test 3  忙的时候再给 start 被忽略
// 两张画面存成 sim/win_p1.ppm、sim/win_p2.ppm，可以直接打开看。
`timescale 1ns/1ps

module tb_win_screen;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg resetn, start, winner;
    wire [9:0] x;
    wire [8:0] y, colour;
    wire plot, done;

    win_screen dut (
        .clk(clk), .resetn(resetn), .start(start), .winner(winner),
        .x(x), .y(y), .colour(colour), .plot(plot), .done(done)
    );

    reg [8:0] fb   [0:307199];
    reg [1:0] hits [0:307199];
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

    // 画一张，检查，存成 ppm
    task frame(input who, input [8:0] title_col, input [8*16-1:0] fname);
        integer r, c, xx, yy, sbad, base, dx, dy;
        reg [8:0] rom, want;
        begin
            for (i = 0; i < 307200; i = i + 1) hits[i] = 0;
            writes = 0; dones = 0;
            @(negedge clk); winner = who; start = 1;
            @(negedge clk); start = 0; winner = ~who;     // 只在 start 那一拍有效
            wait (done);
            repeat (3) @(negedge clk);

            check(writes == NUM_PIXELS, "should write exactly 307200 pixels");
            check(bad == 0, "write outside 640x480");
            check(dones == 1, "done should pulse once");
            check(done_t == last_write_t + 20, "done should come 1 cycle after the last write");
            n = 0;
            for (i = 0; i < 307200; i = i + 1) if (hits[i] != 1) n = n + 1;
            check(n == 0, "every pixel should be written exactly once");

            // sprite：264x264，每个 ROM pixel 变成 8x8
            sbad = 0;
            base = who ? 33 : 0;
            for (yy = 118; yy < 118 + 264; yy = yy + 1)
                for (xx = 188; xx < 188 + 264; xx = xx + 1) begin
                    rom = dut.icon.sprite_rom.mem[(base + (yy - 118) / 8) * 36 + (xx - 188) / 8];
                    dx = xx - 320; dy = yy - 250;
                    if (rom != 9'h1C7) want = rom;
                    else if (dx * dx + dy * dy <= 150 * 150) want = who ? 9'b110_101_111 : 9'b011_101_111;
                    else want = C_BG;
                    if (fb[yy * 640 + xx] != want) sbad = sbad + 1;
                end
            check(sbad == 0, "enlarged sprite does not match the sprite ROM");
            if (sbad != 0) $display("      %0d sprite pixels differ", sbad);

            n = count_in(0, 30, 639, 70, title_col);
            $display("      title ink: %0d px", n);
            check(n > 1000, "title text missing");
            n = count_in(0, 420, 639, 440, C_CREAM);
            $display("      restart ink: %0d px", n);
            check(n > 500, "PRESS ENTER TO RESTART missing");
            check(fb[0] == C_BG && fb[639] == C_BG && fb[479 * 640] == C_BG && fb[307199] == C_BG,
                  "corners should be background");
            check(fb[250 * 640 + 175] == (who ? 9'b110_101_111 : 9'b011_101_111), "disc colour left of the sprite");

            fd = $fopen(fname, "w");
            $fwrite(fd, "P3\n640 480\n7\n");
            for (j = 0; j < SCREEN_H; j = j + 1)
                for (i = 0; i < SCREEN_W; i = i + 1) begin
                    p = fb[j * 640 + i];
                    $fwrite(fd, "%0d %0d %0d\n", p[8:6], p[5:3], p[2:0]);
                end
            $fclose(fd);
        end
    endtask

    initial begin
        resetn = 0; start = 0; winner = 0;
        repeat (3) @(negedge clk);
        resetn = 1;
        repeat (3) @(negedge clk);
        check(plot == 0, "plot should be 0 when idle");

        $display("Test 1: Pikachu wins");
        frame(0, C_CURVE1, "sim/win_p1.ppm");

        $display("Test 2: Gengar wins");
        frame(1, C_CURVE2, "sim/win_p2.ppm");

        $display("Test 3: start while busy is ignored");
        writes = 0; dones = 0;
        @(negedge clk); winner = 0; start = 1;
        @(negedge clk); start = 0;
        repeat (1000) @(negedge clk);
        start = 1; @(negedge clk); start = 0;
        wait (done);
        repeat (3) @(negedge clk);
        check(writes == NUM_PIXELS && dones == 1, "start during busy should not add writes or a done");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end

    initial begin
        #60_000_000;
        $display("FAILED: timeout");
        $finish;
    end
endmodule
