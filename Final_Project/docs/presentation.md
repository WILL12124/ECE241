# Graph War Final Presentation：演讲准备手册

这份手册配合 slides 使用。slides 只放关键词，**细节、要讲的话、TA 可能问的问题都在这里**。

- 时间：一共 10 分钟，包括上板 demo
- 分工：两人讲的内容要差不多（课程要求）
- slides 的语言是英文，下面"要说的话"也用英文写，可以直接照着练

---

## 0. 时间安排

| 部分 | Slides | 谁讲 | 时间 |
|---|---|---|---|
| 开场 | 1 Cover | 两人 | 0:20 |
| 游戏和整体架构 | 2 Overview、3 Block diagram | Tony | 1:30 |
| 控制和曲线 | 4 game_ctrl、6 func_eval_poly、7 curve_walker、8 Random | Will | 2:30 |
| 输入和显示 | 5 Keyboard、9 Drawing、10 status_display | Tony | 1:30 |
| 结果 | 11 Pictures、12 Verification | Tony | 0:40 |
| 收尾 | 13 Bugs、14 Future work | Will | 0:50 |
| 分工 | 15 Work distribution | 两人 | 0:10 |
| **Demo** | 上板 | 两人 | 2:30 |

> Slides 编号以 deck 现在的顺序为准。Keyboard（5）在 game_ctrl（4）后面，由 Tony 讲，所以中间要换一次人；如果觉得来回换人太乱，可以把 Keyboard 移到 Block diagram 后面。

---

## 1. Cover（两人）

**要说的话**
> We are Tony and Will. Our project is Graph War: a two-player artillery game where you aim with a polynomial. You type the coefficients, and the FPGA draws the curve as your shot.

---

## 2. What is Graph War?（Tony）

**要说的话**
> Each player stands on one side of the screen, with three random circular obstacles in between. On your turn you type a, b and c on the PS/2 keyboard and press Enter. The FPGA draws y = a x² + b x + c x³ starting from your character. If the curve reaches the other player before hitting an obstacle or leaving the screen, you score. First to three hits wins.

**细节（slides 上删掉了的）**
- 系数范围 −999 到 999
- 键盘操作：数字输入，`−` 改符号，`Tab` 切到下一个系数，`Backspace` 清零，`Enter` 发射；正在输入的系数显示在 HEX 上
- 曲线每秒走 400 列（`rate_div`，N = 125,000）
- 每个 pixel 的检查顺序：出界 → 障碍物 → 目标，都没有才画
- 命中：+1 分，换人，新的一局（新位置、新地图，清屏）
- 未命中：曲线留在屏幕上，换人继续瞄准
- **Debug mode**：`SW9` 打开后，`SW7–0` 是数值（×4），`KEY1` 载入 a，`KEY2` 载入 b（`SW8` = 1 时载入 c），`KEY3` 发射。没有键盘也能玩
- 灵感来源：PC 游戏 Graphwar（如果 TA 问链接，提前查好）

---

## 3. High-level block diagram（Tony）

**要说的话**
> Read it from top to bottom. The keyboard goes through the PS/2 IP into our decoder and coefficient entry. game_ctrl is the main FSM: it starts each module and waits for its done signal. In the drawing layer, func_eval_poly computes the curve and curve_walker draws it. pixel_mux picks one of five pixel sources and sends it to the VGA adapter IP. status_display drives the HEX and LEDs.

**细节**
- 箭头上的信号（slides 上简化了）：
  - Inputs → input logic：`PS2_CLK`、`PS2_DAT`；`KEY0` = reset，`KEY1–3` = debug 载入 / 发射；`SW9` = debug mode
  - Input logic → control：`a, b, c`、`fire`、`start_game`
  - Control → drawing：`start_shot`、`start_draw`、`start_title`、`start_label`、`start_win`、`player`、`p1y`、`p2y`、`obs`、`tick`
  - Drawing → control（红色向上的箭头）：`done`、`result`、`draw_done`、`title_done`、`label_done`、`win_done`
  - Drawing → outputs：五组 `x, y, colour, plot`
  - slide 上 `title_screen · turn_label · win_screen` 合成了一个框，因为一行放不下
  - `score1/2`、`field`、`sel_mag` → `status_display`
- `KEY` 先过两级 flip-flop 同步，再做下降沿检测，变成 1-cycle pulse
- 灰色虚线框是课程 IP（`PS2_Controller`、`vga_adapter`），按要求当 black box，只标进出的信号

---

## 4. game_ctrl: the turn FSM（Will）

**要说的话**
> After reset we show the title screen. Enter starts a round: we load new positions and a new map, draw the scene, and wait for input. When the player fires, the walker draws the shot, then we pause one second. Before every turn we draw the player's name in the top-left corner. A miss keeps the curve on screen and gives the turn to the other player. A hit scores a point and starts a new round. The third hit goes to the win screen, and Enter starts a new game.

**细节**
- 一共 15 个 state，slides 上把一组 state 合成一个框，`×N` 表示几个：
  - `TITLE ×3` = `S_TITLE_DRAW`、`S_TITLE_WAIT`、`S_TITLE`（每 0.5 秒重画一次，让 PRESS ENTER 闪烁）
  - `DRAW ×2` = `S_DRAW` + `S_WAIT_DRAW`
  - `LABEL ×2` = `S_LABEL` + `S_WAIT_LABEL`：`turn_label` 在左上角画 PIKACHU / GENGAR。新一局画完场景后、每次 miss 换人后都会画一次
  - `SHOOT ×2` = `S_SHOOT` + `S_WAIT_SHOT`
  - `OVER ×3` = `S_OVER_DRAW` + `S_WAIT_OVER` + `S_OVER`：`win_screen` 画胜利画面，然后在 `S_OVER` 等 Enter（或 `KEY3`）：比分清零、P1 先手、回到 `NEW_ROUND`，不用按 reset
- **Moore FSM**：`mux_sel`、`input_en`、`start_draw`、`start_shot`、`pos_load`、`title_sel`、`label_sel`、`win_sel` 全部由 state 直接译码。`S_DRAW`、`S_SHOOT`、`S_NEW_ROUND` 只停 1 个 cycle，所以对应的 start 信号正好是 1-cycle pulse
- `S_SHOW` 用一个计数器数 `SHOW_N` = 50,000,000 个 cycle（1 秒）；和开始画面的闪烁共用同一个计数器
- 第 3 次命中时**不交换** `player`，所以 `player` 就是赢家，直接作为 `win_screen` 的 `winner` 输入
- 在重画开始画面期间按 Enter 也能直接开始

**TA 可能问**
- *为什么用 Moore 而不是 Mealy？* 输出只取决于 state，没有组合路径从输入直接到输出，时序简单，pulse 宽度固定是 1 cycle。
- *mux_sel 为什么是电平不是 pulse？* 曲线绘制要持续很多 cycle，整个期间 VGA 都要接 `curve_walker`。

---

## 5. Keyboard path（Tony）

**要说的话**
> This is our logic around the PS/2 IP. The IP gives us one byte and a valid strobe. ps2_decoder turns that into one clean key event per press. coef_entry builds the three coefficients from the digits and sends fire when Enter is pressed.

**细节**
- 我们只用 IP 的 `received_data[7:0]` 和 `received_data_en`，`send_command` 接 0
- PS/2 按下发 make code，松开发 `F0` + make code
- `ps2_decoder`：
  - 看到 `F0` → `breaking` flag，下一个 byte 当作松开
  - `held` flag：一个键按住时的自动重复（typematic repeat）会被忽略，松开后才接受下一个键
  - 只有数字、`−`、`Tab`、`Backspace`、`Enter` 会产生 1-cycle 的 `key_ev`
- `coef_entry`：
  - 6 个 slot：P1 的 a、b、c 和 P2 的 a、b、c，每个存成 sign + magnitude
  - 新数字：`m ← (m<<3) + (m<<1) + d`（就是 10m + d，用移位和加法，没有乘法器）；超过 999 就不接受
  - 只在 `game_ctrl` 的 `input_en` 为高时响应；每回合开始自动回到 field a
  - 输出 `a, b, c` 是 11-bit signed，给 `func_eval_poly`；`field`、`sel_neg`、`sel_mag` 给 `status_display`

---

## 6. func_eval_poly（Will）

**要说的话**
> func_eval_poly is a server for curve_walker. When game_ctrl sends start_shot, the walker raises eval_init for one cycle, and the evaluator loads a, b and c from coef_entry. After that, every tick from rate_div, the walker raises eval_step and the evaluator moves one column. On the next cycle, in CALC, the walker reads the new y_int. Both control signals come straight from the walker's state, so the two modules always change on the same clock edge. Inside, we use forward differences: three running sums, no multiplier, and the result is exact.

**接口**（slide 的重点）
- 输入：`a, b, c`（`[10:0]` signed，来自 `coef_entry`，按 Enter 之后就不变）；`eval_init`、`eval_step`（来自 `curve_walker`）
- 输出：`y_int[15:0]` signed，给 `curve_walker`，它算 `ny = y0 − y_int`
- 谁控制节奏：`game_ctrl` 的 `start_shot` 启动 walker；`rate_div` 的 `tick` 决定每秒 400 列；evaluator 自己没有 FSM，只听 walker 的
- 时序：`WAIT` 状态收到 `tick` → `eval_step` = 1 → 这个 edge 上 `Y` 更新 → 下一拍 `CALC` 读到新的 `y_int`
- 为什么是组合输出：如果 `eval_step` 是寄存器输出，会晚一拍，walker 读到的是上一列的 y（bugs 表第一行）

**数学细节**（slide 上只说一句，被问到再讲）
- 为什么成立：三次多项式的三阶差分是常数
- 初始化（`eval_init`）：`Y ← 0`，`D1 ← A + B + C`，`D2 ← 2A + 6C`，`D3 ← 6C`
- `6C = (C<<2) + (C<<1)`，也不用乘法
- 每步（`eval_step`）：`Y ← Y + D1`，`D1 ← D1 + D2`，`D2 ← D2 + D3`，都是 non-blocking，同一个 clock edge 用旧值
- 定点格式：42-bit，Q15.26（低 26 bit 是小数）
- 缩放：`A = a <<< 9`，`B = b <<< 19`，`C = c`，所以每列 a·2⁻¹⁷、b·2⁻⁷、c·2⁻²⁶ 像素
- 系数声明为 signed，左移前先做 sign extension，所以负数也对
- `y_int = Y[41:26]`，整数部分，向下取整
- 640×480 时像素变成原来一半大，所以从 320×240 改过来时，二次项 /2、三次项 /4，曲线形状不变

**TA 可能问**
- *为什么不直接算 a·x² + b·x + c·x³？* 要好几个乘法器，组合路径长，可能超过 20 ns 的 clock period；forward difference 只要三个 42-bit 加法器。
- *会不会累积误差？* 不会，全是整数加法，结果和直接算完全一样。

---

## 7. curve_walker（Will）

**要说的话**
> The walker moves one column per tick. It asks the evaluator for the next y, converts it to a screen row, and checks every pixel: off-screen first, then wall, then target. A hit only counts on a pixel the target's sprite really covers. If the curve jumps several rows between two columns, the FILL state draws every row in between, so steep curves have no gaps.

**和其他 block 的交互**（slide 下方两张卡）
> game_ctrl starts the walker with start_shot and tells it which way to shoot. rate_div paces it at 400 columns per second, and func_eval_poly feeds it y. Inside, it asks obstacle_map whether a pixel is a wall and sprite_mask whether it hits the target. It draws through pixel_mux, and when the shot ends it sends done and result back to game_ctrl.
- 输入来自谁：`game_ctrl` → `start`（= `start_shot`）、`dir`（= `player`）；`rate_div` → `tick`；`func_eval_poly` → `y_int`；`position_gen` → `y0`、`ty`（`x0`、`tx` 是常数 `P1X` / `P2X`，按 `dir` 选）；`obstacle_gen` → `obs[74:0]`
- 输出给谁：`eval_init`、`eval_step` → `func_eval_poly`；`px`、`py`、`plot` → `pixel_mux` → VGA；`done`、`result[1:0]` → `game_ctrl`
- 内部实例化：`obstacle_map`（撞墙）、`sprite_mask`（命中），都是组合逻辑，同一个 cycle 出结果

**细节**
- 接口：
  - 输入：`start`、`tick`、`dir`（0 向右 / 1 向左）、射击者中心 `x0, y0`、目标中心 `tx, ty`、`obs`、`y_int`
  - 输出：`eval_init`、`eval_step`、`px`、`py`、`plot`、`done`、`result`（00 出界、01 撞墙、10 命中）
- 屏幕坐标：`ny = y0 − y_int`（数学 y 向上，屏幕 y 向下）
- `eval_init`、`eval_step` 是**组合输出**（由 state 直接译码），所以 evaluator 和 walker 在同一个 edge 更新，`CALC` 读到的是新的 `y_int`，不会错一列
- 为什么要 `CALC` 这个 state：`Y` 在 `WAIT` 的 edge 才更新，要等一拍才能读
- 所有坐标运算用 signed 11-bit，因为 `fy` 可能是负数（曲线从顶部出去）
- 命中判断分两步：
  1. 在目标的 33×33 框里：`|sx − tx| ≤ 16` 且 `|fy − ty| ≤ 16`（`PR = 16`）
  2. `sprite_mask` 查这个位置是不是 sprite 上不透明的 pixel，透明的角不算命中
- `sprite_mask` 是组合逻辑（LUT），由 `tools/build_sprite_mask.py` 从 `player_sprites.mif` 生成，所以和曲线 pixel 同一个 cycle 就能判断；sprite ROM 是同步读，会晚一拍，所以不用它
- 射击者自己的 33×33 框里只检查、不画，曲线不会盖住自己

---

## 8. Random positions and obstacles（Will）

**要说的话**
> Positions and obstacles come from LFSRs that run every clock. We sample them when a round starts, so the result depends on when the players press keys. The obstacle generator only keeps circles that do not overlap, and the same circle test is used to draw the obstacles and to detect walls, so what you see is exactly what you hit.

**细节**
- `position_gen`：16-bit LFSR，taps 16, 14, 13, 11，seed `ACE1`；`p1y = 100 + lfsr[7:0]`，`p2y = 100 + lfsr[15:8]`，范围 100–355
- `obstacle_gen`：32-bit LFSR，taps 32, 22, 2, 1
  - 每 32 个 cycle 取一个候选圆：r = 30–61，圆心 x、y
  - 合法才留下：r ≤ 60，整个圆在 x 100–539 之内，和已放好的圆距离 ≥ r1 + r2 + 10
  - 平均约 200 个 cycle（4 µs）生成一张地图；`ready` 里一直有一张合法地图，`pos_load` 时直接拿
  - reset 后第一局用固定地图
- `obstacle_map`：组合逻辑，`dx² + dy² ≤ r(r+1)`，`dx = |x − cx|`、`dy = |y − cy|`，全部 unsigned
- 地图格式：`obs[74:0]` = 3 × `{r[5:0], cy[8:0], cx[9:0]}`，一条 bus 送给 `scene_drawer` 和 `curve_walker`

---

## 9. Drawing and the VGA interface（Tony）

**要说的话**
> Five modules can write pixels: the title screen, the scene drawer, the turn label, the curve walker and the win screen. pixel_mux lets exactly one of them reach the VGA adapter, chosen by game_ctrl. The adapter IP only needs x, y, a colour and a write strobe.

**细节**
- 给 IP 的信号：`x[9:0]`、`y[8:0]`、`color[8:0]`、`write`，加上 `CLOCK_50`、`resetn`；IP 输出 `VGA_R/G/B`、`HS`、`VS`、`BLANK_N`、`SYNC_N`、`CLK`
- 颜色 9-bit：`{R[2:0], G[2:0], B[2:0]}`
- `title_screen`（Will）：形状层用比较器算（天空、地面、半圆、方块、按钮），文字用 1-bit/pixel 的 ink ROM（38,400 byte，放进 M10K）
- `scene_drawer`（Tony）：`start` 时锁存位置和 mode，然后扫整个屏幕；玩家 sprite 来自 `player_sprite`（33×33 ROM，品红色是透明色），圆来自 `obstacle_map`
- `turn_label`（Will）：左上角 88×22 的框，5×7 字体放大 2 倍；框里不是字的地方画背景色，所以会擦掉上一个名字；字的颜色 = 这个玩家曲线的颜色
- `win_screen`（Will）：扫整个屏幕；标题 "PIKACHU WINS!" / "GENGAR WINS!"（5×7 字体放大 4 倍），赢家 sprite 放大 8 倍（264×264，地址右移 3 位，不用除法）放在亮色圆上，下面 PRESS ENTER TO RESTART
- raster scan：每个 clock 写 1 个 pixel，307,200 次写入，约 6.1 ms 画完一屏
- ROM 是同步读，有 1 个 cycle 延迟，所以 `x`、`y`、`plot` 也要晚一拍，才能和颜色对齐
- `pixel_mux`：先按优先级选全屏来源 `title_sel` → `label_sel` → `win_sel` → scene，再和曲线选（`mux_sel`）；曲线颜色由 `player` 决定（P1 Pikachu 黄、P2 Gengar 紫）；曲线不画进左上角的标签框
- `curve_walker` 只写曲线的 pixel，叠在 frame buffer 现有的画面上

---

## 10. status_display（Tony）

**要说的话**
> The HEX displays show both scores and the coefficient being typed. The LEDs show whose turn it is, which coefficient is selected, and a hit.

**细节**
- HEX5 = P1 分数，HEX4 = P2 分数，HEX3 = 符号，HEX2–0 = 系数绝对值
- LEDR9 = 轮到 P1，LEDR8 = 轮到 P2，LEDR7 = 命中（1 秒暂停期间），LEDR2–0 = 正在编辑 c / b / a
- 游戏结束：HEX3 显示 P，HEX0 显示赢家（1 或 2），所有 LED 每秒闪两次
- **Double dabble**：10-bit 二进制 → 3 位 BCD；每次移入 1 bit 之前，把 ≥ 5 的 BCD 位加 3；全部组合逻辑
- 七段码是 active-low，顺序 `{g,f,e,d,c,b,a}`，用一个 function 把数字映射成段码

---

## 11. The game running（Tony）

**要说的话**
> On the left is a frame from our full-system simulation after three missed shots; the corner label shows it is Gengar's turn. On the top right is the win screen, and below it a photo from the board.

**细节**
- 左图来自 `tb_graph_war_top`：testbench 把 frame buffer 存成 `sim/top_frame.ppm`。第一发撞到圆，另外两发从屏幕边上出去，三条曲线都留在屏幕上
- 右上来自 `tb_win_screen`（`sim/win_p1.ppm`）
- **待办**：右下换成上板照片；有板上胜利画面的照片也可以替换右上那张

---

## 12. How we verified it（Tony）

**要说的话**
> Every module has its own self-checking testbench that prints PASS or FAIL. The top-level testbench runs the whole game in simulation.

**细节**
- 每个 testbench 检查什么：
  - `func_eval_poly`：300 步序列，包括负的 a、b 和三次项 c；中途 reset
  - `curve_walker`：水平射击撞墙的停止点、P2 向左命中、斜线不错列、陡线不断开；擦边命中（只碰到 sprite 最上 / 最下一行）
  - `obstacle_map`：整个屏幕逐点和参考答案比较，包括被屏幕上下边切掉的圆
  - `obstacle_gen`：2000 局随机地图全部合法；地图只在 `pos_load` 之后改变
  - `game_ctrl`：开始画面闪烁、未命中 / 命中的回合顺序、计分、3 分获胜、Enter 重新开始、reset
  - `title_screen`：正好 307,200 次写入、各区域颜色、按钮闪烁
  - `win_screen`：正好 307,200 次写入；放大的 sprite 和 ROM 逐 pixel 一致；P1 / P2 标题颜色；忙的时候忽略 start（slide 上和 title_screen 合成一行）
  - `graph_war_top`：完整游戏，键盘输入和 debug mode
- top-level 测试把 VGA 和 PS/2 IP 换成简单的仿真模型（`tb/top_stubs.v`），整个游戏能在仿真里跑
- 仿真工具：lab 里用 ModelSim，自己电脑上用 Icarus Verilog
- 两张波形图：`curve_walker` 水平射击撞墙（result = 01）；`ps2_decoder` 每次按键只出一个 `key_ev`

---

## 13. Bugs and how we fixed them（Will）

**要说的话**：每个 bug 按 "what we saw → why → fix" 讲，挑 2–3 个讲就够。

| 现象 | 原因 | 修法 |
|---|---|---|
| 曲线整体晚了一列 | `eval_step` 是寄存器输出，晚一拍，`CALC` 读到的是上一步的 `y_int` | `eval_init` / `eval_step` 改成由 state 直接译码的组合输出，再加一个 `CALC` 等待周期 |
| 陡的曲线有断点 | 每列只画一个点，但相邻两列的 y 可能差好几行 | 加 `FILL` state，每个 cycle 画一行，从上一个 y 画到新的 y |
| 顶边附近命中 / 出界判断错 | signed 和 unsigned 混在一起比较，负的 y 被当成很大的正数 | 所有坐标先补 0 扩展成 signed 11-bit 再相减 |
| 按住一个键会输入很多次 | PS/2 键盘按住时会重复发 make code | `ps2_decoder` 加 `held` flag，松开（收到 `F0`）后才接受下一个键 |
| 改成 640×480 后曲线形状变了 | 像素变成原来一半大 | evaluator 改成 Q15.26：二次项 /2，三次项 /4 |
| 换成 33×33 sprite 后，擦过 sprite 透明的角也算命中 | 命中判断还是一个方框 | 加 `sprite_mask`，只有不透明的 pixel 才算命中 |
| Quartus 编译失败：找不到 `title_ink.mem`（Error 10054，见 `docs/daddy/error.txt`） | `$readmemh` 的相对路径是从 Quartus 工程目录算的 | **待确认**：怎么修的 / 是否已解决 |

> **待确认**：哪些 bug 真的遇到过；如果上板时遇到过别的问题（timing、M10K 不够、VGA 显示不对、键盘），优先换成那些。

---

## 14. Future work（Will）

**要说的话**
> The easiest extension is sine curves: curve_walker does not care how y is computed, so a new evaluator only needs the same eval_init / eval_step interface.

**细节**
- Sine：用 lookup table + phase accumulator，接口和 `func_eval_poly` 一样
- 屏幕上显示分数和系数：现在只有 HEX 上有；`turn_label` / `win_screen` 已经有 5×7 字体，可以直接复用
- 命中特效和声音：命中时闪烁或爆炸；用 DE1-SoC 的 audio codec 放音效
- 可破坏的障碍物：子弹打到圆上挖一个洞
- 单人模式：电脑对手不断尝试系数，直到它模拟的那一发能命中

---

## 15. Work distribution（两人）

- Tony：`ps2_decoder`、`coef_entry`、`scene_drawer`、`player_sprite`、`pixel_mux`、`status_display`
- Will：`func_eval_poly`、`curve_walker`、`obstacle_map`、`obstacle_gen`、`game_ctrl`、`position_gen`、`rate_div`、`title_screen`、`sprite_mask`、`turn_label`、`win_screen`、`graph_war_top`
- 分工按 git 记录写的；如果实际分工不一样，直接改 slide 15
- 一起：设计规格、ModelSim testbench、上板调试、slides
- 引用：`PS2_Controller`（Altera University Program）、`vga_adapter`（ECE241 VGA 包）。**待补：player sprite 的来源**

---

## 16. Demo 脚本（约 2:30）

1. 板子已经烧好、接好显示器和键盘，开着开始画面（PRESS ENTER 在闪）
2. 按 Enter → 场景出现：Pikachu、Gengar、三个随机圆，左上角显示 PIKACHU
3. P1 用键盘输入一发**准备好的命中参数**（提前在板上试好几组，写在下面）
4. 演示一发未命中：曲线留在屏幕上，LEDR8 亮，左上角变成 GENGAR
5. P2 用 debug mode（SW9 + KEY）发射一发，说明没有键盘也能玩
6. 打到 3 分 → 胜利画面（放大的赢家 sprite、"PIKACHU WINS!"），HEX 显示赢家，LED 闪
7. 按 Enter 重新开始一局，比分清零（不用 reset）

**准备好的参数**（上板后填）：

| 位置情况 | a | b | c | 结果 |
|---|---|---|---|---|
| | | | | |

**Backup**
- 键盘不工作 → 全程用 debug mode
- 板子出问题 → 播放提前录好的 demo 视频，用 slide 11 的图

---

## 17. 演讲前 checklist

- [ ] Slides 在 final lab 之前上传 Quercus
- [ ] Demo 视频上传 Quercus 作为备份
- [ ] 用最新的 main 重新编译（Tony 之前的 error log 是找不到 `title_ink.mem`），`.sof` 带上，提前确认能烧
- [ ] 带键盘
- [ ] 换上板照片（slide 11）
- [ ] 确认 bugs 表（slide 13）
- [ ] 补 sprite 来源（slide 15）
- [ ] 两人各练一遍，掐时间（slides 部分 ≤ 7:30）
- [ ] 每个人都能解释自己 module 的每一行代码（AI policy）
