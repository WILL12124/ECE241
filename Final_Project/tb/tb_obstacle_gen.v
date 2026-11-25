// tb_obstacle_gen: 测试随机圆形障碍物生成器 obstacle_gen
//
//   Test 1  reset 之后 obs = OBS_DEFAULT（第一局用固定地图）
//   Test 2  连续 2000 局（每局之间隔随机 1000..1999 个 cycle）：
//           每张地图都满足规则：半径 30..60，整个圆在 x 100..539，圆心 y <= 479，
//           任意两个圆心距离 >= r1 + r2 + 10
//   Test 3  obs 只在 pos_load 之后一拍改变，一局之内不变
//   Test 4  地图有变化：相邻两局不一样；半径用到了 30 和 60；圆心 x、y 分布够广
//   Test 5  再 reset 一次：回到 OBS_DEFAULT，并且同样的时间点拿到的地图和第一次 reset 之后一样
`timescale 1ns/1ps

module tb_obstacle_gen;
    `include "params.vh"

    reg clk = 0;
    always #10 clk = ~clk;          // 50 MHz

    reg         resetn, pos_load;
    wire [74:0] obs;

    obstacle_gen dut (.clk(clk), .resetn(resetn), .pos_load(pos_load), .obs(obs));

    localparam ROUNDS = 2000;

    integer errors = 0;
    integer k, i, j, gap, same;
    integer cx [0:2], cy [0:2], r [0:2];
    integer r_min, r_max, x_min, x_max, y_min, y_max;
    reg [74:0] prev, second;        // second：第一次 reset 之后的第二张地图

    task check(input cond, input [511:0] msg);
        if (!cond) begin
            errors = errors + 1;
            if (errors <= 10) $display("FAIL @%0t: %0s", $time, msg);
        end
    endtask

    // 检查一张地图的所有规则
    task check_rules(input [74:0] m);
        begin
            for (i = 0; i < 3; i = i + 1) begin
                cx[i] = m[25*i +: 10];
                cy[i] = m[25*i + 10 +: 9];
                r[i]  = m[25*i + 19 +: 6];
                check(r[i] >= OBS_R_MIN && r[i] <= OBS_R_MAX, "radius out of 30..60");
                check(cx[i] - r[i] >= OBS_X_MIN, "circle crosses x = 100");
                check(cx[i] + r[i] <= OBS_X_MAX, "circle crosses x = 539");
                check(cy[i] <= SCREEN_H - 1, "centre below the screen");
            end
            for (i = 0; i < 3; i = i + 1)
                for (j = i + 1; j < 3; j = j + 1)
                    check((cx[i]-cx[j])*(cx[i]-cx[j]) + (cy[i]-cy[j])*(cy[i]-cy[j])
                          >= (r[i]+r[j]+OBS_GAP)*(r[i]+r[j]+OBS_GAP),
                          "two circles too close");
        end
    endtask

    // 一个 cycle 的 pos_load，下一拍 obs 应该已经换好
    task load;
        begin
            @(negedge clk) pos_load = 1;
            @(negedge clk) pos_load = 0;
        end
    endtask

    initial begin
        resetn = 0; pos_load = 0;
        repeat (3) @(negedge clk);
        resetn = 1;

        // ---------- Test 1 ----------
        $display("Test 1: reset gives the default map");
        check(obs === OBS_DEFAULT, "obs after reset should be OBS_DEFAULT");
        load;                                   // 和 game_ctrl 一样：reset 后马上 pos_load
        check(obs === OBS_DEFAULT, "first round should use OBS_DEFAULT");
        check_rules(obs);
        repeat (1000) @(negedge clk);
        load;
        second = obs;
        check_rules(obs);
        check(obs !== OBS_DEFAULT, "second round should get a random map");

        // ---------- Test 2/3/4 ----------
        $display("Test 2-4: %0d random rounds", ROUNDS);
        r_min = 99; r_max = 0; x_min = 999; x_max = 0; y_min = 999; y_max = 0; same = 0;
        for (k = 0; k < ROUNDS; k = k + 1) begin
            prev = obs;
            // 生成一张地图平均 185 个 cycle，实测最长 832 个；真正游戏里两局之间至少要画一屏
            // （307,200 个 cycle），这里用 1000..1999 个 cycle 让仿真快一点
            gap = 1000 + ($urandom % 1000);
            // 一局之内 obs 不变
            repeat (gap) begin
                @(negedge clk);
                check(obs === prev, "obs changed without pos_load");
            end
            load;
            check_rules(obs);
            if (obs === prev) same = same + 1;
            for (i = 0; i < 3; i = i + 1) begin
                if (r[i]  < r_min) r_min = r[i];
                if (r[i]  > r_max) r_max = r[i];
                if (cx[i] < x_min) x_min = cx[i];
                if (cx[i] > x_max) x_max = cx[i];
                if (cy[i] < y_min) y_min = cy[i];
                if (cy[i] > y_max) y_max = cy[i];
            end
        end
        $display("      r %0d..%0d, cx %0d..%0d, cy %0d..%0d, %0d repeated maps",
                 r_min, r_max, x_min, x_max, y_min, y_max, same);
        check(same == 0, "a round reused the previous map");
        check(r_min == OBS_R_MIN && r_max == OBS_R_MAX, "radius should cover 30..60");
        check(x_min <= OBS_X_MIN + 35 && x_max >= OBS_X_MAX - 35, "centre x should cover the whole range");
        check(y_min <= 10 && y_max >= SCREEN_H - 11, "centre y should reach the top and bottom edges");

        // ---------- Test 5 ----------
        $display("Test 5: reset restarts the same sequence");
        @(negedge clk) resetn = 0;
        repeat (2) @(negedge clk);
        resetn = 1;
        check(obs === OBS_DEFAULT, "obs after second reset should be OBS_DEFAULT");
        load;
        check(obs === OBS_DEFAULT, "first round after reset should use OBS_DEFAULT");
        repeat (1000) @(negedge clk);           // 和 Test 1 一样的时间点
        load;
        check(obs === second, "same timing after reset should give the same map");

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
