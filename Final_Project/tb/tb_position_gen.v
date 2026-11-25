// tb_position_gen: 测试随机位置生成器 position_gen
//
//   Test 1  reset 后 p1y = p2y = 240
//   Test 2  pos_load 那一拍：p1y = 100 + lfsr[7:0]，p2y = 100 + lfsr[15:8]，并且都在 100..355
//   Test 3  没有 pos_load 时 p1y/p2y 保持不变
//   Test 4  LFSR 周期刚好是 65535（taps 正确），中途不会变成 0
//   Test 5  在不同时间 load 得到不同的位置（随机性）
//
// ModelSim：在 Final_Project/ 下  vsim -c -do sim/run_all.do
`timescale 1ns/1ps

module tb_position_gen;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg resetn, pos_load;
    wire [8:0] p1y, p2y;

    position_gen dut (.clk(clk), .resetn(resetn), .pos_load(pos_load), .p1y(p1y), .p2y(p2y));

    integer errors = 0;
    integer i, k;
    reg [15:0] l;
    reg [8:0] e1, e2, old1, old2;
    reg [8:0] seen1 [0:7];
    integer same;

    task check(input cond, input [511:0] msg);
        if (!cond) begin
            errors = errors + 1;
            $display("FAIL @%0t: %0s", $time, msg);
        end
    endtask

    // 在当前 cycle 发一个 pos_load，检查结果
    task load_and_check;
        begin
            @(negedge clk);
            l = dut.lfsr;                       // 时钟沿之前的 lfsr
            e1 = PY_MIN + l[7:0];
            e2 = PY_MIN + l[15:8];
            pos_load = 1;
            @(negedge clk);
            pos_load = 0;
            check(p1y == e1, "p1y != 100 + lfsr[7:0]");
            check(p2y == e2, "p2y != 100 + lfsr[15:8]");
            check(p1y >= PY_MIN && p1y <= PY_MAX, "p1y out of 100..355");
            check(p2y >= PY_MIN && p2y <= PY_MAX, "p2y out of 100..355");
        end
    endtask

    initial begin
        resetn = 0; pos_load = 0;
        repeat (3) @(negedge clk);

        // ---------- Test 1 ----------
        $display("Test 1: reset value");
        check(p1y == PY_RESET && p2y == PY_RESET, "reset value is not 240");
        check(dut.lfsr == LFSR_SEED, "lfsr is not seed after reset");
        resetn = 1;

        // ---------- Test 2 ----------
        $display("Test 2: pos_load picks 100 + lfsr bits");
        for (i = 0; i < 20; i = i + 1) begin
            repeat (i * 7 + 3) @(negedge clk);
            load_and_check;
        end

        // ---------- Test 3 ----------
        $display("Test 3: hold without pos_load");
        old1 = p1y; old2 = p2y;
        repeat (500) @(negedge clk);
        check(p1y == old1 && p2y == old2, "p1y/p2y changed without pos_load");

        // ---------- Test 4 ----------
        $display("Test 4: LFSR period = 65535");
        resetn = 0; @(negedge clk); resetn = 1;
        k = 0;
        for (i = 1; i <= 65535; i = i + 1) begin
            @(negedge clk);
            if (dut.lfsr == 16'h0000) begin
                errors = errors + 1;
                $display("FAIL: lfsr became 0 at step %0d", i);
            end
            if (dut.lfsr == LFSR_SEED && k == 0) k = i;   // 第一次回到 seed
        end
        check(k == 65535, "lfsr period is not 65535");
        if (k != 65535) $display("      period = %0d", k);

        // ---------- Test 5 ----------
        $display("Test 5: different load times give different positions");
        for (i = 0; i < 8; i = i + 1) begin
            repeat (13 + i * 5) @(negedge clk);
            load_and_check;
            seen1[i] = p1y;
        end
        same = 0;
        for (i = 1; i < 8; i = i + 1)
            if (seen1[i] == seen1[0]) same = same + 1;
        check(same < 7, "all 8 loads gave the same p1y");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
