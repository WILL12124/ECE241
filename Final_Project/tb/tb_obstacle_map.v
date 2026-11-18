// tb_obstacle_map: 测试 3 个固定障碍物（组合逻辑）
//
// 矩形是半开区间：x0 <= x < x1, y0 <= y < y1（见 params.vh）
//
// 测试内容：
//   Test 1  每个矩形的 4 个角（内侧）-> wall = 1
//   Test 2  每个矩形四条边的外侧一个 pixel -> wall = 0
//   Test 3  空白处的几个点 -> wall = 0
//   Test 4  扫描整个屏幕，wall 的 pixel 总数 = 三个矩形面积之和
`timescale 1ns/1ps

module tb_obstacle_map;

    `include "params.vh"

    reg  [8:0] x;
    reg  [7:0] y;
    wire       wall;

    obstacle_map dut (.x(x), .y(y), .wall(wall));

    integer errors = 0;
    integer xi, yi, count, expected_count;

    // 设置坐标，等组合逻辑稳定，然后和期望值比较
    task check_pt(input [8:0] tx, input [7:0] ty, input exp);
        begin
            x = tx; y = ty;
            #1;
            if (wall !== exp) begin
                errors = errors + 1;
                $display("FAIL (x=%0d, y=%0d): wall=%b, expected %b", tx, ty, wall, exp);
            end
        end
    endtask

    // 一个矩形的 4 个内角 + 8 个外侧点（每条边外侧 2 个）
    task check_rect(input [8:0] x0, input [8:0] x1, input [7:0] y0, input [7:0] y1);
        begin
            // 内侧：四个角
            check_pt(x0,     y0,     1);
            check_pt(x1 - 1, y0,     1);
            check_pt(x0,     y1 - 1, 1);
            check_pt(x1 - 1, y1 - 1, 1);
            // 外侧一个 pixel：左、右、上、下
            check_pt(x0 - 1, y0,     0);
            check_pt(x0 - 1, y1 - 1, 0);
            check_pt(x1,     y0,     0);
            check_pt(x1,     y1 - 1, 0);
            check_pt(x0,     y0 - 1, 0);
            check_pt(x1 - 1, y0 - 1, 0);
            check_pt(x0,     y1,     0);
            check_pt(x1 - 1, y1,     0);
        end
    endtask

    initial begin
        // ---------- Test 1 + 2: 三个矩形的边界 ----------
        $display("Test 1/2: rectangle corners and edges");
        check_rect(O1_X0, O1_X1, O1_Y0, O1_Y1);
        check_rect(O2_X0, O2_X1, O2_Y0, O2_Y1);
        check_rect(O3_X0, O3_X1, O3_Y0, O3_Y1);

        // ---------- Test 3: 空白处 ----------
        $display("Test 3: empty space");
        check_pt(0,   0,   0);
        check_pt(16,  120, 0);     // P1 的位置
        check_pt(303, 120, 0);     // P2 的位置
        check_pt(319, 239, 0);
        check_pt(120, 100, 0);     // O1 正上方

        // ---------- Test 4: 全屏扫描数 pixel ----------
        $display("Test 4: count wall pixels over the whole screen");
        count = 0;
        for (xi = 0; xi < SCREEN_W; xi = xi + 1)
            for (yi = 0; yi < SCREEN_H; yi = yi + 1) begin
                x = xi; y = yi;
                #1;
                if (wall) count = count + 1;
            end
        expected_count = (O1_X1 - O1_X0) * (O1_Y1 - O1_Y0)
                       + (O2_X1 - O2_X0) * (O2_Y1 - O2_Y0)
                       + (O3_X1 - O3_X0) * (O3_Y1 - O3_Y0);   // 三个矩形不重叠
        if (count !== expected_count) begin
            errors = errors + 1;
            $display("FAIL: %0d wall pixels, expected %0d", count, expected_count);
        end

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
