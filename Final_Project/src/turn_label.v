// turn_label: 左上角显示现在轮到谁发射（"PIKACHU" 或 "GENGAR"）
//
// 每次进入输入之前（新一局画完场景之后、未命中交换玩家之后）由 game_ctrl 画一遍。
// 画的是整个 LBL_W x LBL_H 的框（params.vh），框里不是字的地方画成背景色，
// 所以会把上一个名字和穿过这里的旧曲线都擦掉。框在 x < 100、y < 84，不会碰到障碍物和玩家。
// 字的颜色 = 这个玩家曲线的颜色（Pikachu 黄 / Gengar 紫）。
//
// 字体：5x7，每个字 6 列（含 1 列间隔），放大 2 倍画，字的左上角在框里的 (4, 4)。
// 和 scene_drawer 一样每 cycle 写一个 pixel（88 x 22 = 1,936 个 pixel，约 39 us），
// done 在最后一个 pixel 写完之后的那一拍 pulse。player 在 start 时锁存。
module turn_label (
    input clk, resetn, start,
    input player,                       // 0 = P1 (Pikachu), 1 = P2 (Gengar)
    output reg [9:0] x, output reg [8:0] y,
    output reg [8:0] colour, output reg plot, output reg done
);
    `include "params.vh"

    localparam TX0 = 4, TY0 = 4;        // 字在框里的位置
    localparam TW  = 41 * 2, TH = 7 * 2; // "PIKACHU" 7 个字 x 6 列 - 1 = 41 列，放大 2 倍

    reg [6:0] lx;                       // 框里的坐标：0..LBL_W-1
    reg [4:0] ly;                       //             0..LBL_H-1
    reg       busy, last, player_q;

    wire [6:0] tx = lx - TX0;
    wire [4:0] ty = ly - TY0;
    wire in_text = (lx >= TX0) && (lx < TX0 + TW) && (ly >= TY0) && (ly < TY0 + TH);
    wire [5:0] fcol = tx[6:1];          // 字体里的列 0..40
    wire [2:0] frow = ty[3:1];          // 字体里的行 0..6

    // 一行字的 bitmap：bits[i] = 字体第 frow 行、第 i 列（从左往右）
    reg [40:0] bits;
    always @(*) begin
        case ({player_q, frow})
            {1'b0, 3'd0}: bits = 41'h1144e3917cf;  // ####..#####.#...#..###...###..#...#.#...#
            {1'b0, 3'd1}: bits = 41'h11451449111;  // #...#...#...#..#..#...#.#...#.#...#.#...#
            {1'b0, 3'd2}: bits = 41'h11441445111;  // #...#...#...#.#...#...#.#.....#...#.#...#
            {1'b0, 3'd3}: bits = 41'h117c17c310f;  // ####....#...##....#####.#.....#####.#...#
            {1'b0, 3'd4}: bits = 41'h11441445101;  // #.......#...#.#...#...#.#.....#...#.#...#
            {1'b0, 3'd5}: bits = 41'h11451449101;  // #.......#...#..#..#...#.#...#.#...#.#...#
            {1'b0, 3'd6}: bits = 41'h0e44e4517c1;  // #.....#####.#...#.#...#..###..#...#..###.
            {1'b1, 3'd0}: bits = 41'h003ce3917ce;  // .###..#####.#...#..###...###..####.......
            {1'b1, 3'd1}: bits = 41'h00451453051;  // #...#.#.....##..#.#...#.#...#.#...#......
            {1'b1, 3'd2}: bits = 41'h00451055041;  // #.....#.....#.#.#.#.....#...#.#...#......
            {1'b1, 3'd3}: bits = 41'h003df7593dd;  // #.###.####..#..##.#.###.#####.####.......
            {1'b1, 3'd4}: bits = 41'h00151451051;  // #...#.#.....#...#.#...#.#...#.#.#........
            {1'b1, 3'd5}: bits = 41'h00251451051;  // #...#.#.....#...#.#...#.#...#.#..#.......
            {1'b1, 3'd6}: bits = 41'h004517917de;  // .####.#####.#...#..####.#...#.#...#......
            default:      bits = 41'h0;
        endcase
    end

    wire ink = in_text && bits[fcol];

    always @(posedge clk) begin
        if (!resetn) begin
            busy <= 1'b0; last <= 1'b0; plot <= 1'b0; done <= 1'b0;
            lx <= 0; ly <= 0; x <= 0; y <= 0; colour <= C_BG;
            player_q <= 1'b0;
        end else begin
            // 输出比计数器晚一拍（和 title_screen 一样）
            plot   <= busy;
            x      <= LBL_X0 + lx;
            y      <= LBL_Y0 + ly;
            colour <= ink ? (player_q ? C_CURVE2 : C_CURVE1) : C_BG;
            last   <= busy && (lx == LBL_W-1) && (ly == LBL_H-1);
            done   <= last;

            if (!busy) begin
                if (start) begin
                    busy     <= 1'b1;
                    lx       <= 0;
                    ly       <= 0;
                    player_q <= player;
                end
            end else if (lx == LBL_W-1) begin
                lx <= 0;
                if (ly == LBL_H-1) begin
                    ly   <= 0;
                    busy <= 1'b0;
                end else
                    ly <= ly + 1'b1;
            end else
                lx <= lx + 1'b1;
        end
    end
endmodule
