// win_screen: 游戏结束画面，raster scan 画满整个屏幕（307,200 个 pixel，约 6.1 ms）
//
// 版面（640x480）：
//   深蓝背景（C_BG）
//   y 36..63    "PIKACHU WINS!" / "GENGAR WINS!"，5x7 字体放大 4 倍，颜色 = 获胜者曲线的颜色
//   中间        一个亮色的圆（圆心 (320,250)，r = 150），上面是获胜者的 sprite 放大 8 倍（264x264）
//   y 424..437  "PRESS ENTER TO RESTART"，放大 2 倍，C_CREAM
// 颜色优先级：字 -> sprite 不透明的 pixel -> 圆 -> 背景
//
// 字的 bitmap 是 tools/font5x7.py 生成的常量（每个字 8 列，所以用移位就能找到列，不用除法）。
// sprite 用自己的 player_sprite ROM（和 scene_drawer 那个内容一样）。ROM 是同步读，所以和 title_screen 一样
// 多一级 pipeline：计数器 (cx, cy) 发出地址，下一拍 x, y, plot 和 ROM 输出一起有效，colour 由组合逻辑算出。
// done 在最后一个 pixel 写完之后的那一拍 pulse。winner 在 start 时锁存（0 = P1 Pikachu，1 = P2 Gengar）。
module win_screen (
    input clk, resetn, start,
    input winner,
    output reg [9:0] x, output reg [8:0] y,
    output reg [8:0] colour, output reg plot, output reg done
);
    `include "params.vh"

    // ---------------------------------------------------------------- 版面
    localparam CX = 320, CY = 250, R = 150;             // 亮色的圆
    localparam SCALE_SH = 3;                            // sprite 放大 8 倍
    localparam SX0 = CX - 132, SY0 = CY - 132;          // sprite 左上角：33 * 8 = 264
    localparam SW  = 33 << SCALE_SH;
    localparam TY0 = 36;                                // 标题：放大 4 倍，7 * 4 = 28 行
    localparam TX0_P1 = 118, TX0_P2 = 134;              // 标题左边：(640 - 宽度) / 2
    localparam RY0 = 424, RX0 = 147;                    // PRESS ENTER TO RESTART：放大 2 倍

    localparam [8:0] C_DISC_P1 = 9'b011_101_111;        // Pikachu 背后的圆（天蓝）
    localparam [8:0] C_DISC_P2 = 9'b110_101_111;        // Gengar 背后的圆（浅紫）

    reg  [9:0] cx;
    reg  [8:0] cy;
    reg        busy, last, winner_q;

    // ---------------------------------------------------------------- sprite（地址用计数器）
    wire [9:0] sdx = cx - SX0;
    wire [8:0] sdy = cy - SY0;
    wire in_spr = (cx >= SX0) && (cx < SX0 + SW) && (cy >= SY0) && (cy < SY0 + SW);
    wire       spr_opaque;
    wire [8:0] spr_colour;
    player_sprite icon (.clk(clk), .visible(in_spr), .player(winner_q),
                        .col(sdx[SCALE_SH +: 6]), .row(sdy[SCALE_SH +: 6]),
                        .opaque(spr_opaque), .colour(spr_colour));
    reg in_spr_q;                                       // 和 ROM 输出对齐

    // ---------------------------------------------------------------- 圆（用 pipeline 之后的 x, y）
    wire signed [10:0] dx = $signed({1'b0, x}) - CX;
    wire signed [10:0] dy = $signed({2'b00, y}) - CY;
    wire in_disc = (dx * dx + dy * dy) <= R * R;

    // ---------------------------------------------------------------- 标题
    wire [9:0] tx0  = winner_q ? TX0_P2 : TX0_P1;
    wire [9:0] tdx  = x - tx0;
    wire [8:0] tdy  = y - TY0;
    wire       in_t = (x >= tx0) && (tdx < 104 * 4) && (y >= TY0) && (tdy < 7 * 4);
    reg [103:0] t_bits;
    always @(*) begin
        case ({winner_q, tdy[4:2]})
            // "PIKACHU WINS!"
            {1'b0, 3'd0}: t_bits = 104'h041e111f110011110e0e111f0f;
            {1'b0, 3'd1}: t_bits = 104'h04011304110011111111090411;
            {1'b0, 3'd2}: t_bits = 104'h04011504110011110111050411;
            {1'b0, 3'd3}: t_bits = 104'h040e19041500111f011f03040f;
            {1'b0, 3'd4}: t_bits = 104'h04101104150011110111050401;
            {1'b0, 3'd5}: t_bits = 104'h001011041b0011111111090401;
            {1'b0, 3'd6}: t_bits = 104'h040f111f11000e110e11111f01;
            // "GENGAR WINS!"
            {1'b1, 3'd0}: t_bits = 104'h041e111f11000f0e0e111f0e;
            {1'b1, 3'd1}: t_bits = 104'h040113041100111111130111;
            {1'b1, 3'd2}: t_bits = 104'h040115041100111101150101;
            {1'b1, 3'd3}: t_bits = 104'h040e190415000f1f1d190f1d;
            {1'b1, 3'd4}: t_bits = 104'h041011041500051111110111;
            {1'b1, 3'd5}: t_bits = 104'h001011041b00091111110111;
            {1'b1, 3'd6}: t_bits = 104'h040f111f110011111e111f1e;
            default:      t_bits = 104'h0;
        endcase
    end
    wire t_ink = in_t && t_bits[tdx[8:2]];

    // ---------------------------------------------------------------- PRESS ENTER TO RESTART
    wire [9:0] rdx  = x - RX0;
    wire [8:0] rdy  = y - RY0;
    wire       in_r = (x >= RX0) && (rdx < 176 * 2) && (y >= RY0) && (rdy < 7 * 2);
    reg [175:0] r_bits;
    always @(*) begin
        case (rdy[3:1])
            3'd0: r_bits = 176'h1f0f0e1f1e1f0f000e1f000f1f1f111f001e1e1f0f0f;
            3'd1: r_bits = 176'h04111104010111001104001101041301000101011111;
            3'd2: r_bits = 176'h04111104010111001104001101041501000101011111;
            3'd3: r_bits = 176'h040f1f040e0f0f001104000f0f04190f000e0e0f0f0f;
            3'd4: r_bits = 176'h04051104100105001104000501041101001010010501;
            3'd5: r_bits = 176'h04091104100109001104000901041101001010010901;
            3'd6: r_bits = 176'h041111040f1f11000e0400111f04111f000f0f1f1101;
            default: r_bits = 176'h0;
        endcase
    end
    wire r_ink = in_r && r_bits[rdx[8:1]];

    always @(*) begin
        if      (t_ink)                   colour = winner_q ? C_CURVE2 : C_CURVE1;
        else if (r_ink)                   colour = C_CREAM;
        else if (in_spr_q && spr_opaque)  colour = spr_colour;
        else if (in_disc)                 colour = winner_q ? C_DISC_P2 : C_DISC_P1;
        else                              colour = C_BG;
    end

    // ---------------------------------------------------------------- 扫屏
    always @(posedge clk) begin
        if (!resetn) begin
            busy <= 1'b0; last <= 1'b0; plot <= 1'b0; done <= 1'b0;
            cx <= 0; cy <= 0; x <= 0; y <= 0;
            in_spr_q <= 1'b0;
            winner_q <= 1'b0;
        end else begin
            plot     <= busy;
            x        <= cx;
            y        <= cy;
            in_spr_q <= in_spr;
            last     <= busy && (cx == SCREEN_W-1) && (cy == SCREEN_H-1);
            done     <= last;

            if (!busy) begin
                if (start) begin
                    busy     <= 1'b1;
                    cx       <= 0;
                    cy       <= 0;
                    winner_q <= winner;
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
        end
    end
endmodule
