// tb_obstacle_map: 测试圆形障碍物的组合逻辑
//
// 圆 i 在 obs[25*i +: 25] = {r, cy, cx}；在圆里 <=> (x-cx)^2 + (y-cy)^2 <= r*(r+1)（见 params.vh）
//
// 测试内容（地图 A = OBS_DEFAULT，地图 B = 两个圆被上下边切掉）：
//   Test 1  每个圆的圆心、上下左右最边上的 pixel -> wall = 1；再往外一个 pixel -> wall = 0
//   Test 2  空白处的几个点（包括两个玩家的位置）-> wall = 0
//   Test 3  扫描整个屏幕，和 testbench 自己算的参考答案逐点比较；pixel 总数 = 三个圆面积之和（不重叠）
//   Test 4  地图 B：圆被屏幕上下边切掉，同样逐点比较（检查 y < cy 时的绝对值）
`timescale 1ns/1ps

module tb_obstacle_map;

    `include "params.vh"

    reg  [9:0]  x;
    reg  [8:0]  y;
    reg  [74:0] obs;
    wire        wall;

    obstacle_map dut (.x(x), .y(y), .obs(obs), .wall(wall));

    // 地图 B：圆 0 贴着顶边（圆心 y=10），圆 1 贴着底边（圆心 y=470），圆 2 是最小的圆
    localparam [74:0] OBS_EDGE = {6'd30, 9'd240, 10'd320,
                                  6'd60, 9'd470, 10'd450,
                                  6'd60, 9'd10,  10'd170};

    integer errors = 0;
    integer xi, yi, k, count, expected_count;

    // 参考答案：直接用 integer 算，不经过 DUT 的位宽
    function ref_wall(input integer px, input integer py, input [74:0] m);
        integer i, cx, cy, r;
        begin
            ref_wall = 0;
            for (i = 0; i < OBS_N; i = i + 1) begin
                cx = m[25*i +: 10];
                cy = m[25*i + 10 +: 9];
                r  = m[25*i + 19 +: 6];
                if ((px-cx)*(px-cx) + (py-cy)*(py-cy) <= r*(r+1)) ref_wall = 1;
            end
        end
    endfunction

    // 半径 r 的圆一共有多少个 pixel（不考虑屏幕边）
    function integer disc_area(input integer r);
        integer dx, dy;
        begin
            disc_area = 0;
            for (dx = -r; dx <= r; dx = dx + 1)
                for (dy = -r; dy <= r; dy = dy + 1)
                    if (dx*dx + dy*dy <= r*(r+1)) disc_area = disc_area + 1;
        end
    endfunction

    // 设置坐标，等组合逻辑稳定，然后和期望值比较（超出屏幕的点跳过）
    task check_pt(input integer tx, input integer ty, input exp);
        begin
            if (tx >= 0 && tx < SCREEN_W && ty >= 0 && ty < SCREEN_H) begin
                x = tx; y = ty;
                #1;
                if (wall !== exp) begin
                    errors = errors + 1;
                    $display("FAIL (x=%0d, y=%0d): wall=%b, expected %b", tx, ty, wall, exp);
                end
            end
        end
    endtask

    // 一个圆：圆心 + 4 个最边上的 pixel（里面）+ 再往外 1 个 pixel（外面）
    task check_circle(input [24:0] c);
        integer cx, cy, r;
        begin
            cx = c[9:0]; cy = c[18:10]; r = c[24:19];
            check_pt(cx,         cy,         1);
            check_pt(cx - r,     cy,         1);
            check_pt(cx + r,     cy,         1);
            check_pt(cx,         cy - r,     1);
            check_pt(cx,         cy + r,     1);
            check_pt(cx - r - 1, cy,         0);
            check_pt(cx + r + 1, cy,         0);
            check_pt(cx,         cy - r - 1, 0);
            check_pt(cx,         cy + r + 1, 0);
            // 45 度方向：r/sqrt(2) 以内在里面，外接正方形的角在外面
            check_pt(cx + (r*7)/10, cy + (r*7)/10, 1);
            check_pt(cx - r,        cy - r,        0);
        end
    endtask

    // 扫全屏，逐点和参考答案比较，返回 wall pixel 数
    task scan(input [74:0] m, output integer n);
        integer bad;
        begin
            obs = m;
            n = 0; bad = 0;
            for (yi = 0; yi < SCREEN_H; yi = yi + 1)
                for (xi = 0; xi < SCREEN_W; xi = xi + 1) begin
                    x = xi; y = yi;
                    #1;
                    if (wall) n = n + 1;
                    if (wall !== ref_wall(xi, yi, m)) begin
                        bad = bad + 1;
                        if (bad <= 5) $display("FAIL (x=%0d, y=%0d): wall=%b, expected %b",
                                               xi, yi, wall, ref_wall(xi, yi, m));
                    end
                end
            errors = errors + bad;
        end
    endtask

    initial begin
        obs = OBS_DEFAULT;

        // ---------- Test 1: 每个圆的边界 ----------
        $display("Test 1: centre and edge pixels of each circle");
        for (k = 0; k < OBS_N; k = k + 1) check_circle(OBS_DEFAULT[25*k +: 25]);

        // ---------- Test 2: 空白处 ----------
        $display("Test 2: empty space");
        check_pt(0,   0,   0);
        check_pt(P1X, 240, 0);     // P1 的位置
        check_pt(P2X, 240, 0);     // P2 的位置
        check_pt(639, 479, 0);
        check_pt(OBS_X_MIN - 1, 320, 0);   // 障碍物区域左边外面一列
        check_pt(OBS_X_MAX + 1, 380, 0);   // 障碍物区域右边外面一列
        check_pt(320, 240, 0);     // 三个圆中间

        // ---------- Test 3: 地图 A 全屏 ----------
        $display("Test 3: whole screen, default map");
        scan(OBS_DEFAULT, count);
        // 三个圆都完整在屏幕里、互不重叠，所以总数 = 三个圆各自的 pixel 数之和
        expected_count = disc_area(50) + disc_area(45) + disc_area(40);
        $display("      %0d wall pixels", count);
        if (count !== expected_count) begin
            errors = errors + 1;
            $display("FAIL: %0d wall pixels, expected %0d", count, expected_count);
        end

        // ---------- Test 4: 地图 B，圆被上下边切掉 ----------
        $display("Test 4: circles cut by the top and bottom edges");
        obs = OBS_EDGE;
        for (k = 0; k < OBS_N; k = k + 1) check_circle(OBS_EDGE[25*k +: 25]);
        scan(OBS_EDGE, count);
        $display("      %0d wall pixels", count);

        if (errors == 0) $display("PASS: all tests passed");
        else             $display("FAILED: %0d error(s)", errors);
        $finish;
    end
endmodule
