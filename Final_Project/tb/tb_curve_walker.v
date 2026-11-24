// tb_curve_walker: curve_walker + func_eval_poly + rate_div + obstacle_map 连在一起测
//
//   rate_div --tick--> curve_walker --eval_init/eval_step--> func_eval_poly --y_int--> curve_walker
//
// 4 个关键情况：
//   Test 1  P1 在 (16,120) 水平射击   -> 撞 O1，结果 WALL，最后一个点 (99,120)，共 79 个点
//   Test 2  P2 在 (303,20) 向左射 P1  -> 结果 HIT，最后一个点 x=21（dir=1 + 命中）
//   Test 3  b=64 直线（斜率 0.5）     -> 每个点都在 y = 60 - (x-16)/2 上（检查没有错开一列）
//   Test 4  b=999 很陡                -> 从顶边出界，点必须连续（检查补线）
// 每一发都检查：射击者自己的列里不画点；done 只高 1 个 cycle
//
// ModelSim：在 Final_Project/ 下  do sim/tb_curve_walker.do
`timescale 1ns/1ps

module tb_curve_walker;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg        resetn, start, dir;
    reg  signed [10:0] a, b;
    reg  [8:0] x0, tx;
    reg  [7:0] y0, ty;

    wire        tick, ei, es, plot, done;
    wire [1:0]  result;
    wire signed [15:0] y_int;
    wire [8:0]  px;
    wire [7:0]  py;

    // 仿真时 N=4：每 4 个 cycle 一个 tick
    rate_div #(.N(4)) div (.clk(clk), .resetn(resetn), .tick(tick));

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
        if (!cond) begin
            errors = errors + 1;
            $display("FAIL @%0t: %0s", $time, msg);
        end
    endtask

    // ---------- 每一发的统计 ----------
    integer   n;            // 画了多少个点
    integer   ncol;         // 画过点的列数
    reg [8:0] lx;           // 最后一个点
    reg [7:0] ly;
    reg       line_chk;     // Test 3 打开
    reg       cont_chk;     // Test 4 打开
    reg       done_q;

    function integer absdiff(input integer p, input integer q);
        absdiff = (p > q) ? p - q : q - p;
    endfunction

    always @(posedge clk) begin
        if (plot) begin
            check(absdiff(px, x0) > PR, "plotted inside shooter's own columns");
            if (line_chk)
                check(py == 60 - ((px - 16) >> 1), "point not on y = 60 - (x-16)/2 (off by a column?)");
            if (cont_chk && n > 0)
                check((px == lx && absdiff(py, ly) == 1) || absdiff(px, lx) == 1,
                      "curve is not continuous");
            if (n == 0 || px != lx) ncol = ncol + 1;
            n  = n + 1;
            lx = px;
            ly = py;
        end
        done_q <= done;
        check(!(done && done_q), "done high for more than 1 cycle");
    end

    // 射一发：设参数 -> 1 个 cycle 的 start -> 等 done
    task shot(input signed [10:0] ta, input signed [10:0] tb_, input td,
              input [8:0] sx, input [7:0] sy, input [8:0] gx, input [7:0] gy);
        begin
            a = ta; b = tb_; dir = td;
            x0 = sx; y0 = sy; tx = gx; ty = gy;
            n = 0; ncol = 0; lx = 0; ly = 0;
            repeat (2) @(negedge clk);      // 等 FSM 回到 IDLE（DONE 那一拍的 start 会被忽略）
            start = 1;
            @(negedge clk) start = 0;
            @(posedge done);
            @(negedge clk);
        end
    endtask

    task expect_res(input [1:0] r, input [511:0] name);
        if (result !== r) begin
            errors = errors + 1;
            $display("FAIL: %0s  result=%b, expected %b", name, result, r);
        end
    endtask

    initial begin
        resetn = 0; start = 0; dir = 0; a = 0; b = 0;
        x0 = P1X; y0 = PY_RESET; tx = P2X; ty = PY_RESET;
        line_chk = 0; cont_chk = 0; done_q = 0;
        n = 0; ncol = 0; lx = 0; ly = 0;
        repeat (4) @(negedge clk);
        resetn = 1;

        // ---------- Test 1: 水平射击撞 O1 ----------
        $display("Test 1: horizontal shot into O1");
        shot(0, 0, 0, P1X, 120, P2X, 120);
        expect_res(RES_WALL, "Test 1");
        check(lx == 99 && ly == 120, "Test 1: last point should be (99,120)");
        check(n == 79, "Test 1: should plot 79 points (x=21..99)");

        // ---------- Test 2: P2 向左命中 P1 ----------
        $display("Test 2: P2 shoots left and hits P1");
        shot(0, 0, 1, P2X, 20, P1X, 20);
        expect_res(RES_HIT, "Test 2");
        check(lx == P1X + PR + 1, "Test 2: last point should be x=21");

        // ---------- Test 3: 斜率 0.5，检查时序 ----------
        $display("Test 3: b=64 line, every point on y = 60 - (x-16)/2");
        line_chk = 1;
        shot(0, 64, 0, 16, 60, P2X, 120);
        line_chk = 0;
        expect_res(RES_OFF, "Test 3");
        check(ly == 0, "Test 3: should leave through the top edge");

        // ---------- Test 4: 很陡，检查补线 ----------
        $display("Test 4: steep b=999, curve is continuous");
        cont_chk = 1;
        shot(0, 999, 0, P1X, 120, P2X, 120);
        cont_chk = 0;
        expect_res(RES_OFF, "Test 4");
        check(ly == 0, "Test 4: curve should reach y=0");
        check(n > ncol, "Test 4: should plot more points than columns (gap filling)");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
