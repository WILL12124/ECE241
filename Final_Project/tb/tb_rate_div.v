// tb_rate_div: 测试分频器 rate_div
//
// 同时例化 N=2、4、5 三个，每个 N 都用一个 tick_monitor 检查：
//   - 每个 tick 只有 1 个 cycle 宽
//   - 相邻两个 tick 之间刚好隔 N 个 cycle
//   - 20*N 个 cycle 里大约有 20 个 tick
// 另外测试 reset：reset 期间 tick 保持 0，松开 reset 后重新计数。
`timescale 1ns/1ps

// 监视器：看着一个 tick 信号，统计 tick 数量并检查间隔
module tick_monitor #(parameter N = 4, parameter NAME = 0) (
    input clk, input resetn, input tick,
    output reg [31:0] ticks,
    output reg [31:0] bad
);
    reg [31:0] gap;          // 距离上一个 tick 过了多少个 cycle
    reg        seen;         // 是否已经见过第一个 tick
    reg        tick_prev;

    always @(posedge clk) begin
        if (!resetn) begin
            ticks <= 0; bad <= 0; gap <= 0; seen <= 0; tick_prev <= 0;
        end else begin
            tick_prev <= tick;
            gap <= gap + 1;
            if (tick && tick_prev) begin           // tick 宽度超过 1 个 cycle
                bad <= bad + 1;
                $display("FAIL N=%0d: tick is wider than 1 cycle @%0t", N, $time);
            end
            if (tick) begin
                ticks <= ticks + 1;
                gap <= 1;
                seen <= 1;
                if (seen && gap != N) begin        // 间隔不是 N
                    bad <= bad + 1;
                    $display("FAIL N=%0d: gap=%0d, expected %0d @%0t", N, gap, N, $time);
                end
            end
        end
    end
endmodule

module tb_rate_div;

    reg clk = 0;
    always #10 clk = ~clk;               // 50 MHz

    reg resetn;
    wire tick2, tick4, tick5;
    wire [31:0] ticks2, ticks4, ticks5, bad2, bad4, bad5;

    rate_div #(.N(2)) d2 (.clk(clk), .resetn(resetn), .tick(tick2));
    rate_div #(.N(4)) d4 (.clk(clk), .resetn(resetn), .tick(tick4));
    rate_div #(.N(5)) d5 (.clk(clk), .resetn(resetn), .tick(tick5));

    tick_monitor #(.N(2)) m2 (.clk(clk), .resetn(resetn), .tick(tick2), .ticks(ticks2), .bad(bad2));
    tick_monitor #(.N(4)) m4 (.clk(clk), .resetn(resetn), .tick(tick4), .ticks(ticks4), .bad(bad4));
    tick_monitor #(.N(5)) m5 (.clk(clk), .resetn(resetn), .tick(tick5), .ticks(ticks5), .bad(bad5));

    integer errors = 0;

    initial begin
        resetn = 0;
        repeat (4) @(negedge clk);

        // ---------- Test 1: reset 期间没有 tick ----------
        $display("Test 1: no tick during reset");
        if (tick2 !== 0 || tick4 !== 0 || tick5 !== 0) begin
            errors = errors + 1;
            $display("FAIL: tick is not 0 during reset");
        end

        // ---------- Test 2: 间隔和数量 ----------
        $display("Test 2: tick spacing and count (N=2,4,5)");
        resetn = 1;
        repeat (100) @(negedge clk);       // 100 个 cycle：N=2 约 50 个，N=4 约 25 个，N=5 约 20 个
        if (bad2 + bad4 + bad5 != 0) errors = errors + 1;
        if (ticks2 < 49 || ticks2 > 50) begin errors = errors + 1; $display("FAIL N=2: %0d ticks in 100 cycles", ticks2); end
        if (ticks4 < 24 || ticks4 > 25) begin errors = errors + 1; $display("FAIL N=4: %0d ticks in 100 cycles", ticks4); end
        if (ticks5 < 19 || ticks5 > 20) begin errors = errors + 1; $display("FAIL N=5: %0d ticks in 100 cycles", ticks5); end

        // ---------- Test 3: 中途 reset 后重新计数 ----------
        $display("Test 3: reset mid-run");
        repeat (1) @(negedge clk);
        resetn = 0;
        repeat (3) @(negedge clk);
        if (tick4 !== 0) begin errors = errors + 1; $display("FAIL: tick4 not 0 during reset"); end
        resetn = 1;
        repeat (40) @(negedge clk);        // 重新运行 40 个 cycle：N=4 应有 9 到 10 个 tick
        if (ticks4 < 9 || ticks4 > 10) begin errors = errors + 1; $display("FAIL N=4: %0d ticks after reset", ticks4); end
        if (bad2 + bad4 + bad5 != 0) errors = errors + 1;

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
