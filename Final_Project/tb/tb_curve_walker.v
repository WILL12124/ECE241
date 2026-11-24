// tb_curve_walker: 测试 curve_walker + func_eval_poly + rate_div + obstacle_map 连在一起能不能工作
//
// 连接关系（和板子上一样）：
//   rate_div --tick--> curve_walker --eval_init/eval_step--> func_eval_poly --y_int--> curve_walker
//   curve_walker 内部自己例化 obstacle_map
//
// 测试内容：
//   Test 1  P1 在 (16,120) 水平射击        -> 撞 O1（x=100），最后一个点 (99,120)
//   Test 2  P1 在 (16,20) 水平射 P2 (303,20) -> 命中，最后一个点 x=298（目标方块左边一列）
//   Test 3  P2 在 (303,20) 向左射 P1 (16,20) -> 命中，最后一个点 x=21
//   Test 4  从 (16,30) b=-60 往下            -> 从 O3 上方擦过，在右边界出界，最后一个点 x=319
//   Test 5  b=64 直线，y0=60                 -> 斜率 0.5，每列只有一个点，且必须满足 py = 60 - (px-16)/2
//                                             （检查 eval_step 是组合输出、曲线没有错开一列）
//   Test 6  b=999 很陡                       -> 从顶边出界；点必须连续，且点数比列数多（确实补了线）
//   Test 7  中途 reset                       -> 回到 IDLE，不再 plot；之后还能正常再射一发
// 所有测试都检查：
//   - 射击者自己的列里（|px - x0| <= 4）不画点
//   - done 只高 1 个 cycle，result 从 done 起保持
//
// 运行（iverilog）：
//   iverilog -g2005 -I src -o sim/tb_cw.vvp tb/tb_curve_walker.v src/curve_walker.v src/func_eval_poly.v src/rate_div.v src/obstacle_map.v
//   vvp sim/tb_cw.vvp
// ModelSim：vsim -c -do sim/run_all.do
`timescale 1ns/1ps

module tb_curve_walker;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg        resetn, start, dir;
    reg  signed [10:0] a, b;
    reg  [8:0] x0, tx;
    reg  [7:0] y0, ty;

    wire tick;
    // 仿真时 N=4：每 4 个 cycle 一个 tick（板子上是 RATE_N）
    rate_div #(.N(4)) div (.clk(clk), .resetn(resetn), .tick(tick));

    wire        ei, es, plot, done;
    wire [1:0]  result;
    wire signed [15:0] y_int;
    wire [8:0]  px;
    wire [7:0]  py;

    curve_walker dut (
        .clk(clk), .resetn(resetn), .start(start), .tick(tick), .dir(dir),
        .x0(x0), .y0(y0), .tx(tx), .ty(ty), .y_int(y_int),
        .eval_init(ei), .eval_step(es),
        .px(px), .py(py), .plot(plot), .done(done), .result(result)
    );
    func_eval_poly ev (
        .clk(clk), .resetn(resetn), .eval_init(ei), .eval_step(es),
        .a(a), .b(b), .c(11'sd0), .y_int(y_int)
    );

    integer errors = 0;

    task check(input cond, input [511:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL @%0t: %0s", $time, msg);
            end
        end
    endtask

    // ---------------- 每一发的统计 ----------------
    integer   n;                    // plot 的次数
    integer   ncol;                 // 画过点的列数
    reg [8:0] lx;                   // 最后一个点
    reg [7:0] ly;
    reg       got;                  // 这一发已经 done
    reg       watch_line;           // Test 5 用
    reg       watch_cont;           // Test 6 用

    // 两个坐标的差的绝对值
    function integer absdiff(input integer p, input integer q);
        absdiff = (p > q) ? p - q : q - p;
    endfunction

    always @(posedge clk) begin
        if (plot) begin
            check(absdiff(px, x0) > PR, "plotted inside shooter's own columns");
            if (watch_line) begin
                check(py == 60 - ((px - 16) >> 1), "point not on y = 60 - (x-16)/2 (off by a column?)");
                if (n > 0) check(px != lx, "slope 0.5: should plot exactly one point per column");
            end
            if (watch_cont && n > 0)
                check((px == lx && absdiff(py, ly) == 1) || absdiff(px, lx) == 1,
                      "curve is not continuous");
            if (n == 0 || px != lx) ncol = ncol + 1;
            n  = n + 1;
            lx = px;
            ly = py;
        end
        if (done) got <= 1;
    end

    // done 只能高 1 个 cycle
    reg done_q;
    always @(posedge clk) begin
        done_q <= done;
        if (resetn) check(!(done && done_q), "done high for more than 1 cycle");
    end

    // 射一发：设好参数，发 1 个 cycle 的 start，等 done（最多 20000 cycle）
    task shot(input signed [10:0] ta, input signed [10:0] tb_, input td,
              input [8:0] sx, input [7:0] sy, input [8:0] gx, input [7:0] gy);
        integer k;
        begin
            a = ta; b = tb_; dir = td;
            x0 = sx; y0 = sy; tx = gx; ty = gy;
            n = 0; ncol = 0; got = 0; lx = 0; ly = 0;
            repeat (2) @(negedge clk);      // 确保已经回到 IDLE（DONE 那一拍的 start 会被忽略）
            start = 1;
            @(negedge clk) start = 0;
            k = 0;
            while (!got && k < 20000) begin
                @(negedge clk);
                k = k + 1;
            end
            check(k < 20000, "timeout: done never came");
            // result 从 done 起保持
            repeat (3) @(negedge clk);
        end
    endtask

    // 检查一发的结果
    task expect_res(input [1:0] r, input [511:0] name);
        begin
            if (result !== r) begin
                errors = errors + 1;
                $display("FAIL: %0s  result=%b, expected %b", name, result, r);
            end
        end
    endtask

    initial begin
        $dumpfile("sim/tb_curve_walker.vcd");
        $dumpvars(0, tb_curve_walker);

        resetn = 0; start = 0; dir = 0; a = 0; b = 0;
        x0 = P1X; y0 = PY_RESET; tx = P2X; ty = PY_RESET;
        watch_line = 0; watch_cont = 0;
        n = 0; ncol = 0; got = 0;
        repeat (4) @(negedge clk);
        resetn = 1;
        repeat (2) @(negedge clk);
        check(!plot && !done && !ei && !es, "after reset: idle, no outputs");

        // ---------- Test 1: 水平射击撞 O1 ----------
        $display("Test 1: horizontal shot into O1");
        shot(0, 0, 0, P1X, 120, P2X, 120);
        expect_res(RES_WALL, "Test 1");
        check(lx == 99 && ly == 120, "Test 1: last point should be (99,120)");
        // 第一列是 17，17..20 在自己的列里不画，所以画了 21..99 共 79 个点
        check(n == 79, "Test 1: should plot 79 points (x=21..99)");

        // ---------- Test 2: P1 命中 P2 ----------
        $display("Test 2: P1 hits P2");
        shot(0, 0, 0, P1X, 20, P2X, 20);
        expect_res(RES_HIT, "Test 2");
        check(lx == P2X - PR - 1, "Test 2: last point should be just left of the target block");

        // ---------- Test 3: P2 向左命中 P1 ----------
        $display("Test 3: P2 shoots left and hits P1");
        shot(0, 0, 1, P2X, 20, P1X, 20);
        expect_res(RES_HIT, "Test 3");
        check(lx == P1X + PR + 1, "Test 3: last point should be just right of the target block");
        check(n == 278, "Test 3: should plot x=298..21 (278 points)");

        // ---------- Test 4: 往下走，右边界出界 ----------
        $display("Test 4: downward curve leaves the right edge");
        shot(0, -60, 0, P1X, 30, P2X, 30);
        expect_res(RES_OFF, "Test 4");
        check(lx == 319, "Test 4: last point should be at x=319");

        // ---------- Test 5: 斜率 0.5 的直线，检查没有错开一列 ----------
        $display("Test 5: b=64 line, every point on y = 60 - (x-16)/2");
        watch_line = 1;
        shot(0, 64, 0, 16, 60, P2X, 120);
        watch_line = 0;
        expect_res(RES_OFF, "Test 5");
        check(ly == 0, "Test 5: should leave through the top edge");

        // ---------- Test 6: 很陡，检查补线 ----------
        $display("Test 6: steep b=999, curve is continuous");
        watch_cont = 1;
        shot(0, 999, 0, P1X, 120, P2X, 120);
        watch_cont = 0;
        expect_res(RES_OFF, "Test 6");
        check(ly == 0, "Test 6: curve should be filled all the way to y=0");
        check(n > ncol, "Test 6: should plot more points than columns (gap filling)");

        // ---------- Test 7: 中途 reset ----------
        $display("Test 7: reset mid-shot");
        a = 0; b = 0; dir = 0; x0 = P1X; y0 = 20; tx = P2X; ty = 20;
        @(negedge clk) start = 1;
        @(negedge clk) start = 0;
        repeat (200) @(negedge clk);
        check(dut.state != 0, "Test 7: should be running before reset");
        resetn = 0;
        repeat (2) @(negedge clk);
        check(dut.state == 0, "Test 7: reset returns to IDLE");
        check(!plot && !es, "Test 7: no plot / eval_step during reset");
        resetn = 1;
        repeat (20) @(negedge clk);
        check(!plot && !done, "Test 7: stays idle without start");
        shot(0, 0, 0, P1X, 20, P2X, 20);
        expect_res(RES_HIT, "Test 7 (shot after reset)");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
