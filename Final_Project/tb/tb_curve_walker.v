// tb_curve_walker: 测试 curve_walker + func_eval_poly + rate_div 连在一起能不能工作
//
// 连接关系（和板子上一样）：
//   rate_div --tick--> curve_walker --eval_init/eval_step--> func_eval_poly --y_int--> curve_walker
//
// 测试内容：
//   Test 1  b=64, a=0   -> 斜率 0.5 的直线，每走一列 y_int 应该等于 x/2（向下取整）
//   Test 2  同样的直线   -> 走到 x=319 时 running 应该自己变 0（走完整个屏幕）
//   Test 3  b=999（很陡）-> y_int 超过 240，在 x=319 之前就停（出界）
//           （注意 b=128 的斜率 1 直线在 x=241 就会出界，所以 Test 1 用 b=64）
//   Test 4  重新触发     -> state_calc 拉低再拉高，x 回到 0，重新开始
//   Test 5  中途 reset   -> running 和 x 都清零
//
// 运行（iverilog）：
//   iverilog -g2005 -I src -o sim/tb_cw.vvp tb/tb_curve_walker.v src/curve_walker.v src/func_eval_poly.v src/rate_div.v
//   vvp sim/tb_cw.vvp
// ModelSim：把上面 4 个 .v 都加进工程，把 src/ 加到 include 路径，仿真 tb_curve_walker
`timescale 1ns/1ps

module tb_curve_walker;

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg  resetn;
    reg  state_calc;                // 拉高 = 开始画一条新曲线
    reg  signed [10:0] a, b, c;

    wire tick;
    wire eval_init, eval_step;
    wire signed [15:0] y_int;
    wire [8:0] x;
    wire running;

    // 仿真时 N=4：每 4 个 cycle 一个 tick（板子上是 250_000）
    rate_div #(.N(4)) div (.clk(clk), .resetn(resetn), .tick(tick));

    curve_walker dut (
        .clk(clk), .resetn(resetn),
        .tick(tick), .state_calc(state_calc),
        .y_int(y_int),
        .eval_init(eval_init), .eval_step(eval_step),
        .x(x), .running(running)
    );

    func_eval_poly evaluator (
        .clk(clk), .resetn(resetn),
        .eval_init(eval_init), .eval_step(eval_step),
        .a(a), .b(b), .c(c), .y_int(y_int)
    );

    integer errors = 0;

    // 小工具：检查条件，失败就打印
    task check(input cond, input [511:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL @%0t: %0s  (x=%0d running=%b y_int=%0d)", $time, msg, x, running, y_int);
            end
        end
    endtask

    // 小工具：开始一条新曲线（拉高 state_calc）
    task start_curve(input signed [10:0] ta, input signed [10:0] tb);
        begin
            a = ta; b = tb; c = 0;
            @(negedge clk) state_calc = 1;
        end
    endtask

    // 小工具：等曲线结束（running 掉下来），最多等 5000 个 cycle 防止卡死
    task wait_done;
        integer n;
        begin
            n = 0;
            @(negedge clk);              // 先等一拍，让 running 有时间在 eval_init 之后拉高
            while (running && n < 5000) begin
                @(negedge clk);
                n = n + 1;
            end
            check(n < 5000, "timeout: running never went low");
        end
    endtask

    // Test 1 用：直线 b=64 时，running 期间 y_int 必须等于 x/2
    reg watch_line = 0;
    always @(negedge clk)
        if (watch_line && running && x < 319)
            check(y_int == $signed({8'b0, x[8:1]}), "y_int != x/2 on the straight line");

    initial begin
        $dumpfile("sim/tb_curve_walker.vcd");
        $dumpvars(0, tb_curve_walker);

        resetn = 0; state_calc = 0; a = 0; b = 0; c = 0;
        repeat (4) @(negedge clk);
        resetn = 1;
        repeat (2) @(negedge clk);

        check(running == 0 && x == 0, "after reset: idle");

        // ---------- Test 1 + 2: 直线 y = t ----------
        $display("Test 1/2: straight line b=64");
        watch_line = 1;
        start_curve(0, 64);
        @(negedge clk);
        check(running == 1 && x == 0, "start: running=1, x=0");
        wait_done;
        watch_line = 0;
        check(x == 319, "straight line should run to x=319");
        check(running == 0, "running should drop at the right edge");

        // ---------- Test 3: 很陡的曲线，应该提前停 ----------
        $display("Test 3: steep line b=999");
        @(negedge clk) state_calc = 0;       // 拉低，准备下一次上升沿
        repeat (3) @(negedge clk);
        start_curve(0, 999);
        wait_done;
        check(x < 319, "steep line should stop before x=319");
        check(y_int > 240, "steep line should stop because y_int > 240");

        // ---------- Test 4: 重新触发 ----------
        $display("Test 4: restart");
        @(negedge clk) state_calc = 0;
        repeat (3) @(negedge clk);
        start_curve(0, 64);
        @(negedge clk);
        check(running == 1, "restart: running again");
        check(x == 0, "restart: x back to 0");
        repeat (40) @(negedge clk);
        check(x > 0, "restart: x is advancing");

        // ---------- Test 5: 中途 reset ----------
        $display("Test 5: reset mid-run");
        resetn = 0;
        @(negedge clk);
        @(negedge clk);
        check(running == 0 && x == 0, "reset clears running and x");
        resetn = 1;

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
