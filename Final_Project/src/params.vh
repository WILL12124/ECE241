//file for global parameters, see docs/manual.md §4
//
// 用法：在 module 内部（端口声明之后）写  `include "params.vh"
//   - 这里全部是 localparam，只能在 module 内部 include，不能放在文件最顶部。
//   - 不要加 `ifndef include guard：guard 会让同一次编译里的第二个 module 拿不到这些 localparam。
//   - 同一个 module 里只能 include 一次，否则会重复声明。
//   - 这个文件不要加进 Quartus / ModelSim 的编译文件列表，只需要把 src/ 设为 include 路径。
//   - 限制：这些名字不能用在 ANSI 端口声明里（如 input [X_W-1:0] x），因为端口在 include 之前就声明了。
//     端口位宽目前要直接写数字（[8:0]）。是否改成 `define 方式，待团队决定。
//
// 标注说明：
//   [manual]  manual 里明确写出的值
//   [derived] 由 manual 里的值直接推算出来的
//   屏幕和颜色设置（320x240、9-bit）已确认 vga_adapter 支持（2026-11-11）

// ---------------------------------------------------------------- clock (§4.1)
localparam CLK_HZ        = 50_000_000;   // [manual] CLOCK_50

// ---------------------------------------------------------------- screen (§4.2, D3)
localparam SCREEN_W      = 320;          // [manual]
localparam SCREEN_H      = 240;          // [manual]
localparam X_W           = 9;            // [manual] x[8:0], 0..319
localparam Y_W           = 8;            // [manual] y[7:0], 0..239
localparam SXY_W         = 11;           // [manual] 内部 signed x/y，用来检测越界
localparam NUM_PIXELS    = SCREEN_W * SCREEN_H;  // [derived] 76,800，scene_drawer 扫屏次数

// ---------------------------------------------------------------- colour (§4.3)
// colour[8:0] = {R[2:0], G[2:0], B[2:0]}
localparam COLOUR_W      = 9;            // [manual] BITS_PER_COLOUR_CHANNEL = 3
// 配色方案：夜空（2026-11-11 选定，替换 manual §4.3 的初版配色）
localparam [COLOUR_W-1:0] C_BG     = 9'b000_000_001;  // 背景（深夜蓝）
localparam [COLOUR_W-1:0] C_P1     = 9'b001_101_111;  // P1 方块（天蓝）
localparam [COLOUR_W-1:0] C_P2     = 9'b111_011_010;  // P2 方块（珊瑚）
localparam [COLOUR_W-1:0] C_OBS    = 9'b010_010_011;  // 障碍物（石板灰）
localparam [COLOUR_W-1:0] C_CURVE1 = 9'b100_111_111;  // P1 曲线（浅青）
localparam [COLOUR_W-1:0] C_CURVE2 = 9'b111_110_011;  // P2 曲线（杏黄）

// ---------------------------------------------------------------- players (§4.4, §6.5)
localparam P1X           = 16;           // [manual] P1 方块中心 x
localparam P2X           = 303;          // [manual] P2 方块中心 x
localparam PR            = 4;            // [manual] 方块半边长：9x9 = 中心 ± 4，命中判定也用它
localparam PY_MIN        = 50;           // [manual] 随机 y = PY_MIN + lfsr[6:0]
localparam PY_MAX        = PY_MIN + 127; // [derived] 177
localparam PY_RESET      = 120;          // [manual] reset 时双方的 y

// ---------------------------------------------------------------- obstacles (§4.5)
// half-open：x0 <= x < x1, y0 <= y < y1
localparam O1_X0 = 100, O1_X1 = 140, O1_Y0 = 120, O1_Y1 = 200;  // [manual]
localparam O2_X0 = 180, O2_X1 = 210, O2_Y0 = 40,  O2_Y1 = 100;  // [manual]
localparam O3_X0 = 230, O3_X1 = 260, O3_Y0 = 150, O3_Y1 = 240;  // [manual]

// ---------------------------------------------------------------- coefficients (§4.6, D4)
localparam COEF_W        = 11;           // [manual] signed two's complement
localparam COEF_MAG_W    = 10;           // [manual] mag[9:0]
localparam COEF_MAX      = 999;          // [manual] 键盘输入的最大绝对值
localparam DEBUG_SHIFT   = 2;            // [manual] debug mode：系数 = SW[7:0] <<< 2（x4）

// coef_entry 的 field 编码（§6.7）
localparam FIELD_A       = 2'd0;         // [manual]
localparam FIELD_B       = 2'd1;         // [manual]
localparam FIELD_C       = 2'd2;         // [manual] 保留给 cubic

// ---------------------------------------------------------------- fixed point (§5, D5)
localparam ACC_W         = 40;           // [manual] Y、D1、D2、D3 的位宽（Q15.24）
localparam FRAC          = 24;           // [manual] 小数位数；y_int = Y >>> FRAC
localparam YINT_W        = 16;           // [manual] func_eval_poly 输出 y_int 的位宽
localparam A_SHIFT       = 8;            // [manual] A = a <<< 8   （a * 2^-16 px/col^2）
localparam B_SHIFT       = 17;           // [manual] B = b <<< 17  （b * 2^-7  px/col）
localparam C_SHIFT       = 0;            // [manual] C = c         （c * 2^-24 px/col^3）

// curve_walker 的 result 编码（§6.2）
localparam [1:0] RES_OFF  = 2'b00;       // [manual] 出界
localparam [1:0] RES_WALL = 2'b01;       // [manual] 撞墙
localparam [1:0] RES_HIT  = 2'b10;       // [manual] 命中

// ---------------------------------------------------------------- timing (§6.4, §6.11)
localparam RATE_N        = 250_000;      // [manual] rate_div 默认值：每 N 个 cycle 走一列
localparam SHOW_CYCLES   = 50_000_000;   // [manual] 每发之后曲线停留 1 秒

// ---------------------------------------------------------------- game (§6.11, D7)
localparam WIN_SCORE     = 3;            // [manual] 先命中 3 次获胜
localparam SCORE_W       = 2;            // [derived] 0..3 用 2 bit

// scene_drawer 的 mode 编码（§6.8）
localparam [1:0] MODE_SCENE  = 2'd0;     // [manual] 普通场景
localparam [1:0] MODE_P1_WIN = 2'd1;     // [manual] 全屏 C_P1
localparam [1:0] MODE_P2_WIN = 2'd2;     // [manual] 全屏 C_P2

// ---------------------------------------------------------------- LFSR (§6.5)
localparam [15:0] LFSR_SEED = 16'hACE1;  // [manual] taps 16,14,13,11（写在 position_gen 里）

// ---------------------------------------------------------------- PS/2 set 2 make codes (附录 A)
localparam [7:0] PS2_EXT   = 8'hE0;      // [manual] extended prefix
localparam [7:0] PS2_BREAK = 8'hF0;      // [manual] break prefix
localparam [7:0] KEY_0     = 8'h45;      // [manual]
localparam [7:0] KEY_1     = 8'h16;
localparam [7:0] KEY_2     = 8'h1E;
localparam [7:0] KEY_3     = 8'h26;
localparam [7:0] KEY_4     = 8'h25;
localparam [7:0] KEY_5     = 8'h2E;
localparam [7:0] KEY_6     = 8'h36;
localparam [7:0] KEY_7     = 8'h3D;
localparam [7:0] KEY_8     = 8'h3E;
localparam [7:0] KEY_9     = 8'h46;
localparam [7:0] KEY_MINUS = 8'h4E;
localparam [7:0] KEY_BKSP  = 8'h66;
localparam [7:0] KEY_TAB   = 8'h0D;
localparam [7:0] KEY_ENTER = 8'h5A;
