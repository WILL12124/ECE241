// tb_func_eval_poly: 测试 forward-difference 多项式求值器
//
// 期望值来自 Python golden model（tools/golden.py），存在 sim/expected/*.hex，
// 用 $readmemh 读进来，每走一步就和 y_int 比较。
//
// 测试内容：
//   Test 1  a=b=c=0           -> y_int 一直是 0
//   Test 2  a=0, b=128        -> y_int = t（斜率 1 的直线）
//   Test 3  a=-100, b=300     -> 走 300 步，每一步都和 golden 一致（负的 a）
//   Test 4  a=57, b=-200, c=3 -> 走 300 步，和 golden 一致（负的 b，三次项）
//   Test 5  运行中途 reset    -> y_int 回到 0
//
// 注意：$readmemh 的路径是相对于仿真启动的目录，请在 Final_Project/ 下启动仿真。
`timescale 1ns/1ps

module tb_func_eval_poly;

    reg clk = 0;
    always #10 clk = ~clk;                 // 50 MHz

    reg resetn, eval_init, eval_step;
    reg signed [10:0] a, b, c;
    wire signed [15:0] y_int;

    func_eval_poly dut (
        .clk(clk), .resetn(resetn),
        .eval_init(eval_init), .eval_step(eval_step),
        .a(a), .b(b), .c(c), .y_int(y_int)
    );

    integer errors = 0;
    integer i;
    reg [15:0] expected [0:299];           // golden model 的输出

    // 发一个 cycle 的 init pulse
    task do_init(input signed [10:0] ta, input signed [10:0] tb, input signed [10:0] tc);
        begin
            a = ta; b = tb; c = tc;
            @(negedge clk) eval_init = 1;
            @(negedge clk) eval_init = 0;
        end
    endtask

    // 发一个 cycle 的 step pulse，下一个 negedge 时 y_int 已经更新
    task do_step;
        begin
            eval_step = 1;
            @(negedge clk);
            eval_step = 0;
        end
    endtask

    initial begin
        resetn = 0; eval_init = 0; eval_step = 0; a = 0; b = 0; c = 0;
        repeat (3) @(negedge clk);
        resetn = 1;
        @(negedge clk);

        // ---------- Test 1: 全 0 ----------
        $display("Test 1: a=b=c=0");
        do_init(0, 0, 0);
        for (i = 1; i <= 20; i = i + 1) begin
            do_step;
            if (y_int !== 16'sd0) begin
                errors = errors + 1;
                $display("FAIL t=%0d: y_int=%0d, expected 0", i, y_int);
            end
        end

        // ---------- Test 2: y = t ----------
        $display("Test 2: b=128 -> y_int = t");
        do_init(0, 128, 0);
        for (i = 1; i <= 100; i = i + 1) begin
            do_step;
            if (y_int !== i) begin
                errors = errors + 1;
                $display("FAIL t=%0d: y_int=%0d, expected %0d", i, y_int, i);
            end
        end

        // ---------- Test 3: a=-100, b=300 ----------
        $display("Test 3: a=-100, b=300 vs golden (300 steps)");
        $readmemh("sim/expected/eval_a-100_b300_c0.hex", expected);
        do_init(-100, 300, 0);
        for (i = 0; i < 300; i = i + 1) begin
            do_step;
            if (y_int !== expected[i]) begin
                errors = errors + 1;
                $display("FAIL t=%0d: y_int=%0d, expected %0d", i + 1, y_int, $signed(expected[i]));
            end
        end

        // ---------- Test 4: a=57, b=-200, c=3 ----------
        $display("Test 4: a=57, b=-200, c=3 vs golden (300 steps)");
        $readmemh("sim/expected/eval_a57_b-200_c3.hex", expected);
        do_init(57, -200, 3);
        for (i = 0; i < 300; i = i + 1) begin
            do_step;
            if (y_int !== expected[i]) begin
                errors = errors + 1;
                $display("FAIL t=%0d: y_int=%0d, expected %0d", i + 1, y_int, $signed(expected[i]));
            end
        end

        // ---------- Test 5: 中途 reset ----------
        $display("Test 5: reset mid-run");
        do_init(0, 128, 0);
        repeat (10) do_step;               // y_int = 10
        resetn = 0;
        @(negedge clk);
        @(negedge clk);
        if (y_int !== 16'sd0) begin
            errors = errors + 1;
            $display("FAIL: y_int=%0d after reset, expected 0", y_int);
        end
        resetn = 1;

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
