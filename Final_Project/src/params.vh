//file for global parameters, see docs/manual.md §4
//
// 用法：在 module 内部（端口声明之后）写  `include "params.vh"
//   - 这里全部是 localparam，只能在 module 内部 include，不能放在文件最顶部。
//   - 不要加 `ifndef include guard：guard 会让同一次编译里的第二个 module 拿不到这些 localparam。
//   - 同一个 module 里只能 include 一次，否则会重复声明。
//   - 这个文件不要加进 Quartus / ModelSim 的编译文件列表，只需要把 src/ 设为 include 路径。
//   - 限制：这些名字不能用在 ANSI 端口声明里（如 input [X_W-1:0] x），因为端口在 include 之前就声明了。
//     端口位宽目前要直接写数字（x 用 [9:0]，y 用 [8:0]）。是否改成 `define 方式，待团队决定。
//
// 标注说明：
//   [manual]  manual 里明确写出的值
//   [derived] 由 manual 里的值直接推算出来的
//   屏幕和颜色设置（640x480、9-bit）已确认 vga_adapter 支持（2026-11-25 从 320x240 升级，所有坐标 x2）

// ---------------------------------------------------------------- clock (§4.1)
localparam CLK_HZ        = 50_000_000;   // [manual] CLOCK_50

// ---------------------------------------------------------------- screen (§4.2, D3)
localparam SCREEN_W      = 640;          // [manual]
localparam SCREEN_H      = 480;          // [manual]
localparam X_W           = 10;           // [manual] x[9:0], 0..639
localparam Y_W           = 9;            // [manual] y[8:0], 0..479
localparam SXY_W         = 11;           // [manual] 内部 signed x/y，用来检测越界
localparam NUM_PIXELS    = SCREEN_W * SCREEN_H;  // [derived] 307,200，scene_drawer 扫屏次数

// ---------------------------------------------------------------- colour (§4.3)
// colour[8:0] = {R[2:0], G[2:0], B[2:0]}
localparam COLOUR_W      = 9;            // [manual] BITS_PER_COLOUR_CHANNEL = 3
// 配色方案：夜空（2026-11-11 选定，替换 manual §4.3 的初版配色）
localparam [COLOUR_W-1:0] C_BG     = 9'b000_001_001;  // 背景（深夜蓝，#0B132B）
localparam [COLOUR_W-1:0] C_P1     = 9'b010_101_101;  // P1 方块（青绿，#5BC0BE）
localparam [COLOUR_W-1:0] C_P2     = 9'b111_010_010;  // P2 方块（橙红，#FF5B42）
localparam [COLOUR_W-1:0] C_OBS    = 9'b010_010_011;  // 障碍物（石板灰）
localparam [COLOUR_W-1:0] C_CURVE1 = 9'b111_111_000;  // P1 曲线（Pikachu 黄）
localparam [COLOUR_W-1:0] C_CURVE2 = 9'b101_011_111;  // P2 曲线（Gengar 紫）
localparam [COLOUR_W-1:0] C_CREAM  = 9'b111_111_110;  // 开始画面的天空 / 按钮（奶白）

// ---------------------------------------------------------------- players (§4.4, §6.5)
localparam P1X           = 32;           // [manual] P1（Pikachu）sprite 中心 x
localparam P2X           = 607;          // [manual] P2（Gengar）sprite 中心 x（= 639 - 32，和 P1 对称）
localparam PR            = 16;           // [manual] sprite 半边长：33x33 = 中心 ± 16。命中 = 框里不透明的 pixel（sprite_mask）
localparam PY_MIN        = 100;          // [manual] 随机 y = PY_MIN + lfsr[7:0]
localparam PY_MAX        = PY_MIN + 255; // [derived] 355
localparam PY_RESET      = 240;          // [manual] reset 时双方的 y

// 左上角的回合标签（turn_label）：x LBL_X0..LBL_X0+LBL_W-1，y LBL_Y0..LBL_Y0+LBL_H-1
// 在障碍物区域（x >= OBS_X_MIN）左边、玩家（y >= PY_MIN - PR）上面，所以不会盖住它们；曲线不画进这个框
localparam LBL_X0        = 4;
localparam LBL_Y0        = 4;
localparam LBL_W         = 88;           // x 4..91
localparam LBL_H         = 22;           // y 4..25

// ---------------------------------------------------------------- obstacles (§4.5)
// 3 个圆，每局开始（pos_load）由 obstacle_gen 随机生成，在一局之内不变。
// 圆 i 打包在 obs[25*i +: 25] = {r[5:0], cy[8:0], cx[9:0]}，整条 bus 是 obs[74:0]
// pixel (x,y) 在圆里：(x-cx)^2 + (y-cy)^2 <= r*(r+1)   （等于半径 r+0.5，左右最边上的 pixel 正好是 cx±r）
// 生成规则：
//   - 半径 OBS_R_MIN..OBS_R_MAX
//   - 整个圆在 x OBS_X_MIN..OBS_X_MAX 之内（两侧玩家方块外各留约 60 px，永远不会盖住玩家）
//   - 圆心 y 在 0..479，圆可以被上下边切掉一部分
//   - 任意两个圆：圆心距离 >= r1 + r2 + OBS_GAP（不重叠，中间留空）
localparam OBS_N       = 3;              // [manual] 圆的个数
localparam OBS_W       = 25;             // [derived] 每个圆 6 + 9 + 10 bit
localparam OBS_BUS_W   = OBS_N * OBS_W;  // [derived] 75，端口直接写 [74:0]
localparam OBS_X_MIN   = 100;            // [manual] 圆最左边的 pixel >= 100
localparam OBS_X_MAX   = 539;            // [manual] 圆最右边的 pixel <= 539（和 100 关于屏幕中线对称）
localparam OBS_R_MIN   = 30;             // [manual]
localparam OBS_R_MAX   = 60;             // [manual]
localparam OBS_GAP     = 10;             // [manual] 两个圆边之间至少留的距离
// reset 时 obstacle_gen 的初始地图（也是 testbench 的参考地图），满足上面所有规则。
// 有开始画面以后，第一局在按 Enter 时才 pos_load，那时 obstacle_gen 早就生成好随机地图了，所以实际游戏里看不到它
localparam [74:0] OBS_DEFAULT = {6'd40, 9'd380, 10'd480,    // 圆 2：(480,380) r=40
                                 6'd45, 9'd140, 10'd390,    // 圆 1：(390,140) r=45
                                 6'd50, 9'd320, 10'd240};   // 圆 0：(240,320) r=50

// ---------------------------------------------------------------- coefficients (§4.6, D4)
// 系数 a/b/c 是 11-bit signed（two's complement），端口直接写 [10:0]
localparam COEF_MAG_W    = 10;           // [manual] mag[9:0]
localparam COEF_MAX      = 999;          // [manual] 键盘输入的最大绝对值
localparam DEBUG_SHIFT   = 2;            // [manual] debug mode：系数 = SW[7:0] <<< 2（x4）

// coef_entry 的 field 编码（§6.7）
localparam FIELD_A       = 2'd0;         // [manual]
localparam FIELD_B       = 2'd1;         // [manual]
localparam FIELD_C       = 2'd2;         // [manual] 保留给 cubic

// ---------------------------------------------------------------- evaluator 接口 (§5, §6.1)
// Q15.24 定点格式和系数缩放（ACC_W、FRAC、A/B/C_SHIFT）只在 func_eval_poly 里用，定义在那个 module 内部
// evaluator 输出的 y_int 是 16-bit signed（Y[39:24]），端口直接写 [15:0]

// ---------------------------------------------------------------- curve_walker (§6.2)
// curve_walker 的 result 编码（§6.2）
localparam [1:0] RES_OFF  = 2'b00;       // [manual] 出界
localparam [1:0] RES_WALL = 2'b01;       // [manual] 撞墙
localparam [1:0] RES_HIT  = 2'b10;       // [manual] 命中

// ---------------------------------------------------------------- timing (§6.4, §6.11)
localparam RATE_N        = 125_000;      // [manual] rate_div 默认值：每 N 个 cycle 走一列（400 列/秒，走完 640 列和原来一样 1.6 秒）
localparam SHOW_CYCLES   = 50_000_000;   // [manual] 每发之后曲线停留 1 秒
localparam BLINK_CYCLES  = 25_000_000;   // [manual] 开始画面 PRESS ENTER 每 0.5 秒亮 / 灭一次

// ---------------------------------------------------------------- game (§6.11, D7)
localparam WIN_SCORE     = 3;            // [manual] 先命中 3 次获胜
localparam SCORE_W       = 2;            // [derived] 0..3 用 2 bit

// scene_drawer 的 mode 编码（§6.8）
localparam [1:0] MODE_SCENE  = 2'd0;     // [manual] 普通场景
localparam [1:0] MODE_P1_WIN = 2'd1;     // [manual] 全屏 C_P1
localparam [1:0] MODE_P2_WIN = 2'd2;     // [manual] 全屏 C_P2

// ---------------------------------------------------------------- LFSR (§6.5)
localparam [15:0] LFSR_SEED = 16'hACE1;  // [manual] taps 16,14,13,11（写在 position_gen 里）
localparam [31:0] OBS_SEED  = 32'h2545F491;  // [manual] obstacle_gen 的 32-bit LFSR，taps 32,22,2,1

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
