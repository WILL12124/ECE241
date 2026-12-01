// title_screen: 开始画面（"GRAPH WAR" + PRESS ENTER），raster scan 画满整个屏幕
//
// 和 scene_drawer 一样每 cycle 写一个 pixel，307,200 个 pixel 约 6.1 ms。
// 画面分两层（版面见 docs/title_screen.png）：
//   形状层：奶白背景、深蓝地面（y >= GY）、两个半圆、两个玩家方块、PRESS ENTER 按钮
//           —— 全部用比较器算，不占 memory
//   墨水层：标题、虚线弹道、P1/P2 标签、按钮上的字 —— 1 bit/pixel 的 ROM（ink_rom）
//           由 tools/build_title_screen.py 生成 quartus/title_ink.mem
// 墨水的颜色由位置决定：地面以上 = 深蓝；按钮里 = 深蓝；地面上其他地方 = 左边 C_P1、右边 C_P2。
//
// prompt_on 在 start 时锁存：1 = 画按钮，0 = 按钮区域画成地面颜色（闪烁的“灭”）。
//
// ROM 是同步读（Quartus 才会放进 M10K），所以多一级 pipeline：
//   计数器 (cx, cy) 发出地址 -> 下一拍 ink_byte、x、y、plot 一起有效 -> colour 由组合逻辑算出
// done 在最后一个 pixel 写完之后的那一拍 pulse（和 scene_drawer 一样）。
//
// 参数 INK_FILE：$readmemh 的路径。Quartus 相对 quartus/ 目录，所以默认就是文件名；
//                仿真在 Final_Project/ 下运行，testbench 传 "quartus/title_ink.mem"。
module title_screen #(
    parameter INK_FILE = "title_ink.mem"
) (
    input clk, resetn, start,
    input prompt_on,
    output reg [9:0] x, output reg [8:0] y,
    output reg [8:0] colour, output reg plot, output reg done
);
    `include "params.vh"

    // ---------------------------------------------------------------- 版面（和 tools/build_title_screen.py 一致）
    localparam GY     = 300;                    // 地面的第一行
    localparam S1_X   = 150, S1_R = 100;        // P1 半圆，圆心在地面线上
    localparam S2_X   = 490, S2_R = 80;         // P2 半圆
    localparam SQ     = 11,  SQ_H = 20;         // 玩家方块：x = 圆心-11 .. 圆心+10，y = GY-20 .. GY-1
    localparam BTN_X0 = 215, BTN_X1 = 424;      // PRESS ENTER 按钮
    localparam BTN_Y0 = 400, BTN_Y1 = 435;
    localparam MID_X  = 320;                    // 地面上的墨水：左边算 P1 标签，右边算 P2 标签

    // ---------------------------------------------------------------- 墨水 ROM：38,400 byte，byte k = pixel 8k..8k+7
    reg [7:0] ink_rom [0:(NUM_PIXELS/8)-1];
    initial $readmemh(INK_FILE, ink_rom);

    reg  [9:0] cx;
    reg  [8:0] cy;
    reg        busy, last, prompt_q;
    reg  [7:0] ink_byte;
    // 地址 = cy*80 + cx/8 = cy*64 + cy*16 + cx[9:3]
    wire [15:0] addr = {cy, 6'd0} + {3'd0, cy, 4'd0} + {9'd0, cx[9:3]};

    always @(posedge clk)
        ink_byte <= ink_rom[addr];              // 没有 reset，才能推断成 M10K

    wire ink = ink_byte[x[2:0]];

    // ---------------------------------------------------------------- 形状层（用 pipeline 之后的 x, y）
    wire signed [10:0] sx  = $signed({1'b0, x});
    wire signed [10:0] sy  = $signed({2'b00, y});
    wire signed [10:0] dx1 = sx - S1_X;
    wire signed [10:0] dx2 = sx - S2_X;
    wire signed [10:0] dy  = sy - GY;
    wire signed [21:0] dy2 = dy * dy;
    wire in_semi1 = (dx1 * dx1 + dy2) <= S1_R * S1_R;
    wire in_semi2 = (dx2 * dx2 + dy2) <= S2_R * S2_R;
    wire in_sq_row = (y >= GY - SQ_H);          // 只在 y < GY 的分支里用
    wire in_sq1 = in_sq_row && (x >= S1_X - SQ) && (x <= S1_X + SQ - 1);
    wire in_sq2 = in_sq_row && (x >= S2_X - SQ) && (x <= S2_X + SQ - 1);
    wire in_btn = (x >= BTN_X0) && (x <= BTN_X1) && (y >= BTN_Y0) && (y <= BTN_Y1);

    always @(*) begin
        if (y >= GY) begin                      // 深蓝地面
            if (in_btn)   colour = (prompt_q && !ink) ? C_CREAM : C_BG;
            else if (ink) colour = (x < MID_X) ? C_P1 : C_P2;
            else          colour = C_BG;
        end else begin                          // 奶白天空
            if (ink)           colour = C_BG;   // 标题、弹道
            else if (in_sq1)   colour = C_BG;
            else if (in_sq2)   colour = C_CREAM;
            else if (in_semi1) colour = C_P1;
            else if (in_semi2) colour = C_P2;
            else               colour = C_CREAM;
        end
    end

    // ---------------------------------------------------------------- 扫屏
    always @(posedge clk) begin
        if (!resetn) begin
            busy <= 1'b0; last <= 1'b0; plot <= 1'b0; done <= 1'b0;
            cx <= 0; cy <= 0; x <= 0; y <= 0;
            prompt_q <= 1'b1;
        end else begin
            // pipeline 第二级：这一拍发出的 (cx, cy) 下一拍出现在 (x, y)
            plot <= busy;
            x    <= cx;
            y    <= cy;
            last <= busy && (cx == SCREEN_W-1) && (cy == SCREEN_H-1);
            done <= last;

            if (!busy) begin
                if (start) begin
                    busy     <= 1'b1;
                    cx       <= 0;
                    cy       <= 0;
                    prompt_q <= prompt_on;
                end
            end else if (cx == SCREEN_W-1) begin
                cx <= 0;
                if (cy == SCREEN_H-1) begin
                    cy   <= 0;
                    busy <= 1'b0;
                end else
                    cy <= cy + 1'b1;
            end else
                cx <= cx + 1'b1;
            // start during busy is ignored, never truncates a frame.
        end
    end
endmodule
