// tb_curve_walker: curve_walker + func_eval_poly + rate_div + obstacle_map 连在一起测
//
//   rate_div --tick--> curve_walker --eval_init/eval_step--> func_eval_poly --y_int--> curve_walker
//
// 障碍物用固定的测试地图 OBS_TB（不经过 obstacle_gen）：
//   圆 0 (250,240) r=50 正好挡在 y=240 上，最左边的 pixel 是 x=200
//   圆 1 (400,400) r=40、圆 2 (480,150) r=30 不挡 Test 2~4 的路线
// 4 个关键情况：
//   Test 1  P1 在 (32,240) 水平射击   -> 撞圆 0，结果 WALL，最后一个点 (199,240)，共 151 个点（x=49..199）
//   Test 2  P2 在 (607,40) 向左射 P1  -> 结果 HIT：Pikachu 第 16 行最右边的不透明 pixel 是第 32 列（x=48），
//                                        最后一个点 x=49（dir=1 + 命中）
//   Test 3  b=64 直线（斜率 0.5）     -> 每个点都在 y = 120 - (x-32)/2 上（检查没有错开一列）
//   Test 4  b=999 很陡                -> 从顶边出界，点必须连续（检查补线）
//   Test 5  P1 在 (32,200) 水平射击   -> 打在圆 0 的弧上：dy=40，dx^2 <= 50*51-40^2 -> dx <= 30，
//                                        第一个碰到的 pixel x=220，最后一个点 (219,200)，共 171 个点
//   Test 6  P2 向左射，正好擦过 Pikachu 第 0 行（只有第 3、4 列不透明）-> HIT 在 x=20，最后一个点 x=21
//           （整个 33x33 框算命中的话会在 x=48 停下）
//   Test 7  P1 向右射，正好擦过 Gengar 第 32 行（只有第 21、22 列不透明）-> HIT 在 x=612，最后一个点 x=611
// 命中 = 目标 33x33 框（中心 ± PR）里不透明的 pixel（sprite_mask，由 player_sprites.mif 生成）
// 每一发都检查：射击者自己的 33x33 框里不画点；done 只高 1 个 cycle
//
// ModelSim：在 Final_Project/ 下  do sim/tb_curve_walker.do
`timescale 1ns/1ps

module tb_curve_walker;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg        resetn, start, dir;
    reg  signed [10:0] a, b;
    reg  [9:0] x0, tx;
    reg  [8:0] y0, ty;

    localparam [74:0] OBS_TB = {6'd30, 9'd150, 10'd480,
                                6'd40, 9'd400, 10'd400,
                                6'd50, 9'd240, 10'd250};
    wire [74:0] obs = OBS_TB;

    wire        tick, ei, es, plot, done;
    wire [1:0]  result;
    wire signed [15:0] y_int;
    wire [9:0]  px;
    wire [8:0]  py;

    // 仿真时 N=4：每 4 个 cycle 一个 tick
    rate_div #(.N(4)) div (.clk(clk), .resetn(resetn), .tick(tick));

    curve_walker dut (
        .clk(clk), .resetn(resetn), .start(start), .tick(tick), .dir(dir),
        .x0(x0), .y0(y0), .tx(tx), .ty(ty), .obs(obs), .y_int(y_int),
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
    reg [9:0] lx;           // 最后一个点
    reg [8:0] ly;
    reg       line_chk;     // Test 3 打开
    reg       cont_chk;     // Test 4 打开
    reg       done_q;

    function integer absdiff(input integer p, input integer q);
        absdiff = (p > q) ? p - q : q - p;
    endfunction

    always @(posedge clk) begin
        if (plot) begin
            check(absdiff(px, x0) > PR || absdiff(py, y0) > PR, "plotted inside shooter's own sprite box");
            if (line_chk)
                check(py == 120 - ((px - 32) >> 1), "point not on y = 120 - (x-32)/2 (off by a column?)");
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
              input [9:0] sx, input [8:0] sy, input [9:0] gx, input [8:0] gy);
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

        // ---------- Test 1: 水平射击撞圆 0 ----------
        $display("Test 1: horizontal shot into circle 0");
        shot(0, 0, 0, P1X, 240, P2X, 240);
        expect_res(RES_WALL, "Test 1");
        check(lx == 199 && ly == 240, "Test 1: last point should be (199,240)");
        check(n == 151, "Test 1: should plot 151 points (x=49..199)");

        // ---------- Test 2: P2 向左命中 P1 ----------
        $display("Test 2: P2 shoots left and hits P1");
        shot(0, 0, 1, P2X, 40, P1X, 40);
        expect_res(RES_HIT, "Test 2");
        check(lx == 49, "Test 2: last point should be x=49");

        // ---------- Test 3: 斜率 0.5，检查时序 ----------
        $display("Test 3: b=64 line, every point on y = 120 - (x-32)/2");
        line_chk = 1;
        shot(0, 64, 0, 32, 120, P2X, 240);
        line_chk = 0;
        expect_res(RES_OFF, "Test 3");
        check(ly == 0, "Test 3: should leave through the top edge");

        // ---------- Test 4: 很陡，检查补线 ----------
        $display("Test 4: steep b=999, curve is continuous");
        cont_chk = 1;
        shot(0, 999, 0, P1X, 240, P2X, 240);
        cont_chk = 0;
        expect_res(RES_OFF, "Test 4");
        check(ly == 0, "Test 4: curve should reach y=0");
        check(n > ncol, "Test 4: should plot more points than columns (gap filling)");

        // ---------- Test 5: 打在圆弧上 ----------
        $display("Test 5: horizontal shot hits the side of circle 0");
        shot(0, 0, 0, P1X, 200, P2X, 240);
        expect_res(RES_WALL, "Test 5");
        check(lx == 219 && ly == 200, "Test 5: last point should be (219,200)");
        check(n == 171, "Test 5: should plot 171 points (x=49..219)");

        // ---------- Test 6: 擦过 Pikachu 头顶（透明的地方不算命中）----------
        $display("Test 6: P2 grazes the top row of Pikachu");
        shot(0, 0, 1, P2X, 60, P1X, 76);
        expect_res(RES_HIT, "Test 6");
        check(lx == 21 && ly == 60, "Test 6: last point should be (21,60): only columns 3-4 of row 0 are opaque");

        // ---------- Test 7: 擦过 Gengar 底部 ----------
        $display("Test 7: P1 grazes the bottom row of Gengar");
        shot(0, 0, 0, P1X, 100, P2X, 84);
        expect_res(RES_HIT, "Test 7");
        check(lx == 611 && ly == 100, "Test 7: last point should be (611,100): only columns 21-22 of row 32 are opaque");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
