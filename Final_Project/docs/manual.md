# Graph War — Project Design Manual

ECE241 Final Project · Team：**Tony Zuo**（display & input）· **William Li**（math & game logic）
Version 0.5 · 2026-11-25 · 状态：M1 的设计已冻结，未决事项见 §11，修订记录见文末

> 这份 manual 是团队内部的 design spec。它规定每个 module **做什么**，以及 module 之间**如何连接**（port、编码、时序、FSM state、test case），让我们两个人可以并行开发，集成时不出意外。这里**故意不放完整的 Verilog**：按照课程的 AI policy，所有代码必须由我们自己编写，并且自己能讲清楚。见 §12。

---

## 目录
1. [游戏概述](#1-游戏概述)
2. [设计决定](#2-设计决定)
3. [系统架构](#3-系统架构)
4. [全局约定与编码](#4-全局约定与编码)
5. [曲线数学](#5-曲线数学)
6. [Module 规格](#6-module-规格)
7. [Top-level 引脚分配](#7-top-level-引脚分配)
8. [进度、milestone 与分工](#8-进度milestone-与分工)
9. [Verification plan](#9-verification-plan)
10. [扩展计划 cubic 与 sine](#10-扩展计划-cubic-与-sine)
11. [风险与未决事项](#11-风险与未决事项)
12. [引用与 AI policy](#12-引用与-ai-policy)
- [附录 A PS2 scan code](#附录-a-ps2-scan-code)
- [附录 B Python golden model](#附录-b-python-golden-model)
- [修订记录](#修订记录)

---

## 1. 游戏概述

两名玩家站在 640×480 屏幕的两侧，中间有 3 个圆形障碍物（每局随机摆放），双方轮流行动。轮到你时，输入两个系数 `a` 和 `b`，按 **Enter**，FPGA 就会画出函数

```
y(t) = a'·t² + b'·t        （a'、b' 是 a、b 经过固定缩放后的值，见 §5）
```

的图像。曲线从你的位置出发，每次向对手方向前进一列（`t` = 已经前进的列数）。这一发：

- **命中（hit）**：曲线碰到对手角色（33×33 的 sprite）身上真正画出来的 pixel → 射击者得 1 分，进入新的一局：双方的高度和障碍物都重新随机；
- **未命中（miss）**：曲线撞到障碍物，或者离开屏幕。

每发之后暂停 1 秒，然后轮到另一名玩家。**未命中的曲线会一直留在屏幕上**，方便双方参考上一发调整系数；直到有人命中、进入新的一局，屏幕才重画清空。**先命中 3 次的玩家获胜。**

### 操作方式

| 输入 | 作用 |
|---|---|
| `0`–`9` | 在当前选中的系数后追加一位数字（绝对值最大 999） |
| `-` | 切换当前系数的正负号 |
| `Backspace` | 把当前系数清零 |
| `Tab` | 切换选中的系数（`a` ↔ `b`） |
| `Enter` | 发射；在开始画面上 = 开始游戏；在胜利画面上 = 重新开始（比分清零，P1 先手） |
| `KEY0` | 重置整个游戏（回到开始画面） |
| `SW9` = 1 | **Debug input mode**（不需要键盘，见 §6.7） |

每个玩家的 `a`、`b` 会保留到下一回合，所以可以在上一发的基础上微调，不用重新输入。

### 玩家能看到什么

- **开始画面**：reset 后显示 “GRAPH WAR” 标题、两个玩家和一条虚线弹道，下方的 PRESS ENTER 按钮每 0.5 秒亮 / 灭一次。按 `Enter`（或 `KEY3`）开始第一局。版面见 `docs/title_screen.png`。
- **VGA**（“夜空”配色）：深夜蓝背景；P1 = Pikachu（左侧），P2 = Gengar（右侧）；石板灰圆形障碍物；P1 的曲线为黄色，P2 的为紫色。左上角显示现在轮到谁发射（黄色的 PIKACHU 或紫色的 GENGAR）。游戏结束时显示胜利画面：“PIKACHU WINS!” / “GENGAR WINS!”、放大的获胜者 sprite 和 PRESS ENTER TO RESTART（版面见 §6.15）。
- **HEX5 / HEX4**：P1 比分 / P2 比分。
- **HEX3..HEX0**：当前玩家选中的系数，显示正负号和 3 位十进制数字（例如 `- 1 2 5`）。
- **LEDR**：轮到谁、选中了哪个系数、命中闪烁（§6.9）。

---

## 2. 设计决定

| # | 项目 | 选择 | 理由 |
|---|---|---|---|
| D1 | 函数形式 | 目前是 `y = a'·t² + b'·t`；datapath 按 `+ c'·t³` 设计 | Forward difference 只需要 adder。多一个三阶差分寄存器几乎没有成本，以后加 cubic 只是小改动（§10） |
| D2 | Evaluator 接口 | Evaluator 和 curve walker 是**两个独立的 module**，通过 `init/step/y_int` 约定连接 | 以后的 `func_eval_sin` 可以直接替换进来，不用改 walker（§10） |
| D3 | 分辨率 | **640×480，9-bit colour**（每个通道 3 bit）；`vga_adapter` 原生支持（2026-11-25 从 320×240 改为 640×480，所有坐标 ×2） | 曲线更细腻；frame buffer = 307,200 × 9 = 2.76 Mbit，约占片上 M10K（约 4.07 Mbit）的 68% |
| D4 | 系数范围 | 有符号十进制 **−999…+999**（11-bit two's complement） | 3 位数字足够精细地瞄准（在远端每改 1 单位约移动 2.5–4.5 px，目标 17 px，§5.3） |
| D5 | Fixed point | 42-bit signed，**26 位小数**（Q15.26） | t²、t 以及（以后的）t³ 项共用一种格式；曲线在屏幕上时不会溢出 |
| D6 | 障碍物 | **3 个圆**，每局开始时由 `obstacle_gen` 随机摆放（规则见 §4.5）；`obstacle_map` 用组合逻辑判断 pixel 是否在圆内 | 每局地形都不一样，更耐玩。生成器一直在后台运行，`pos_load` 当拍就有一张现成的合法地图，`game_ctrl` 不用改。（2026-11-25 从 3 个固定矩形改为随机圆形） |
| D7 | 胜负规则 | 先命中 3 次获胜；每次命中后用 LFSR 重新随机位置和障碍物 | 演示时一局不会太长 |
| D8 | 信息显示 | 只用 HEX + LEDR（VGA 上不显示文字） | 省掉 font ROM，不放在关键路径上。**这一点改动了 proposal 第 12 周的“在 VGA 上画系数”**：Tony 第 12 周的任务改为胜利画面填色 + BCD 显示（§8） |
| D9 | 陡峭曲线的断点 | Walker 在相邻两点之间纵向补线（`FILL`），并对每个补出来的 pixel 做碰撞检测。**优先级低于计分和双人循环** | 圆形障碍物的上下边缘很薄，不补线时每列只查一个点，陡的曲线可能从边缘穿过去；`FILL` 对每个经过的 pixel 都做检查，判定准确，曲线也连续。M1 只画点（当时是矩形障碍物，不补线也穿不过去） |
| D10 | 备用输入 | Debug mode：系数来自 `SW[7:0]`，用 `KEY3` 发射 | M1 在接好键盘之前就能运行；演示当天键盘出问题也能救场 |
| D11 | 未命中的曲线 | **留在屏幕上**，直到下一次命中才重画清屏 | 玩家能看到上一发的轨迹来微调系数；未命中后不用重画，FSM 少一条路径。碰撞只看 `obstacle_map`，不读显存，所以旧曲线不影响判定 |
| D12 | 射击者自己的 sprite | 曲线在射击者的 33×33 框里（`|sx − x0| ≤ PR` 且 `|fy − y0| ≤ PR`）时只做检查、不画 | 否则曲线会画在自己的角色上；因为 D11，这些像素会一直留着 |

---

## 3. 系统架构

```mermaid
flowchart LR
    KB["PS/2 keyboard"] --> PS2["PS2_Controller<br/>(course IP)"]
    PS2 -->|byte, byte_en| DEC["ps2_decoder<br/>(Tony)"]
    DEC -->|key_code, key_ev| CE["coef_entry<br/>(Tony)"]
    SWK["SW, KEY"] --> CE
    CE -->|fire| GC["game_ctrl FSM<br/>(Will)"]
    CE -->|a, b, c| FE["func_eval_poly<br/>(Will)"]
    GC -->|start_shot, dir| CW["curve_walker<br/>(Will)"]
    CW -->|eval_init, eval_step| FE
    FE -->|y_int| CW
    RD["rate_div (Will)"] -->|tick| CW
    PG["position_gen<br/>LFSR (Will)"] -->|p1y, p2y| CW
    PG -->|p1y, p2y| SD
    GC -->|start_draw, mode| SD["scene_drawer<br/>(Tony)"]
    OG["obstacle_gen<br/>LFSR (Will)"] -->|obs| OM
    OM["obstacle_map (Will)"] -.->|wall| CW
    OM -.->|wall| SD
    GC -->|start_title, prompt_on| TS["title_screen<br/>ink ROM"]
    TS -->|x, y, colour, plot| MX
    GC -->|start_label, player| TL["turn_label"]
    TL -->|x, y, colour, plot| MX
    GC -->|start_win, player| WS["win_screen<br/>sprite ROM"]
    WS -->|x, y, colour, plot| MX
    SD -->|x, y, colour, plot| MX["pixel_mux<br/>(Tony)"]
    CW -->|x, y, plot| MX
    GC -->|mux_sel, title_sel, label_sel, win_sel, player| MX
    MX --> VGA["vga_adapter<br/>(course IP)"] --> MON["VGA monitor"]
    GC -->|scores, player, flags| ST["status_display<br/>(Tony)"]
    CE -->|selected coef, field| ST
    ST --> HEX["HEX5..0, LEDR"]
```

**开始画面：** reset 后 `game_ctrl` 先让 `title_screen` 画开始画面，每 0.5 秒重画一遍让 PRESS ENTER 闪烁；收到 Enter（或 `KEY3`）后进入第一局。

**一个回合的数据流：** （只在新一局开始时）`position_gen` 和 `obstacle_gen` 换一组新的位置和障碍物，`game_ctrl` 让 `scene_drawer` 重画场景，同时清掉所有旧曲线 → `turn_label` 在左上角写上射击者的名字 → 启用 `coef_entry` → 收到 `fire` 后启动 `curve_walker` → walker 每个 `tick` 让 `func_eval_poly` 前进一步，换算成屏幕 y，补线并逐 pixel 做碰撞检测，再经 `pixel_mux` 送到 VGA → 回报 `done` + `result` → `game_ctrl` 更新比分并交换回合。未命中时不重画场景，只重画左上角的名字，然后进入下一名玩家的输入。

**任何时刻只有一个模块在写 VGA。** `mux_sel` 和 `title_sel` 由 `game_ctrl` 控制，scene drawer 和 walker 不会同时运行；开始画面期间 `title_sel = 1`，VGA 只接 `title_screen`；画回合标签期间 `label_sel = 1`，VGA 只接 `turn_label`；画胜利画面期间 `win_sel = 1`，VGA 只接 `win_screen`。

---

## 4. 全局约定与编码

### 4.1 Clock、reset、handshake
- 只有一个 clock：`CLOCK_50`（50 MHz）。所有寄存器都在 `posedge clk` 更新。不使用其他 clock，不做 clock gating。
- Reset：`resetn` = `KEY[0]`，在 top level 经过 **2-flop synchroniser**；每个 module 内都是**同步、active-low** reset。
- **Pulse** = 恰好拉高 1 个 cycle（`start_*`、`done`、`fire`、`tick`、`key_ev`、`eval_init`、`eval_step`）。
- 一般的 pulse 写成寄存器输出（晚一拍）也可以，因为对方是等 `done` 的。**例外：`curve_walker` 送给 evaluator 的 `eval_init`、`eval_step` 必须是组合输出**（由当前 state 和 `tick` 直接译码），否则时序会错一拍，见 §6.2。
- **有符号运算**：只要表达式里有一个 unsigned 操作数，Verilog 就会把整个表达式当作 unsigned 计算。凡是可能出现负数的比较或减法，所有操作数都要先扩展成 signed（坐标用 `SXY_W` = 11 bit），例如 `$signed({2'b0, y0})`。
- Handshake：master 发出 `start` pulse；slave 执行，之后发出 `done` pulse。结果输出从 `done` 起保持有效，直到下一次 `start`。
- 按键（`KEY1..3`）是 active-low。每个按键先 synchronise，再做 edge detect，变成按下时 1 个 cycle 的 pulse。

### 4.2 屏幕坐标
| Signal | 位宽 | 范围 | 说明 |
|---|---|---|---|
| `x` | `[9:0]` | 0…639 | 原点在左上角 |
| `y` | `[8:0]` | 0…479 | **屏幕 y 向下增大**；数学上的 y 向上增大 |
| 内部 signed x/y | `[10:0]` signed | −1024…1023 | 需要检测越界的地方使用 |

### 4.3 颜色 — `colour[8:0] = {R[2:0], G[2:0], B[2:0]}`
| 名称 | 值 | 用途 |
|---|---|---|
| `C_BG` | `9'b000_001_001` | 背景（深夜蓝，#0B132B） |
| `C_P1` | `9'b010_101_101` | 开始画面上的 P1（青绿，#5BC0BE） |
| `C_P2` | `9'b111_010_010` | 开始画面上的 P2（橙红，#FF5B42） |
| `C_OBS` | `9'b010_010_011` | 障碍物（石板灰） |
| `C_CURVE1` | `9'b111_111_000` | P1 曲线和回合标签（Pikachu 黄） |
| `C_CURVE2` | `9'b101_011_111` | P2 曲线和回合标签（Gengar 紫） |
| `C_CREAM` | `9'b111_111_110` | 开始画面的天空和按钮（奶白） |

把这些颜色和下面的几何常量放进共用的 `params.vh`，所有文件都 `` `include `` 它。同一个常量绝不在两处硬编码。

### 4.4 几何参数
| 常量 | 值 |
|---|---|
| `P1X` / `P2X` | 32 / 607（sprite 中心） |
| 玩家 sprite | 33×33，中心 ± 16（`PR = 16`）；命中只算不透明的 pixel（`sprite_mask`） |
| 回合标签 | x 4…91、y 4…25（`LBL_X0`、`LBL_Y0`、`LBL_W = 88`、`LBL_H = 22`） |
| 玩家 y 范围 | 100…355（`100 + lfsr[7:0]`） |
| 命中判定 | `|px − tx| ≤ 8 && |py − ty| ≤ 8` |

### 4.5 障碍物（3 个圆，每局随机）
圆 `i`（0…2）打包在 `obs[25i+24 : 25i] = {r[5:0], cy[8:0], cx[9:0]}`，整条 bus 是 `obs[74:0]`。

**在圆里：** `(x − cx)² + (y − cy)² ≤ r·(r+1)`。这等于半径 r + 0.5 的圆：左右最边上的 pixel 正好是 `cx ± r`，而且比 `≤ r²` 更圆（`≤ r²` 在上下左右四个方向各凸出一个孤立的 pixel）。

**生成规则**（`obstacle_gen`，§6.12；每局开始时换一次）：

| 规则 | 值 | 常量 |
|---|---|---|
| 个数 | 3 | `OBS_N` |
| 半径 | 30…60 | `OBS_R_MIN`、`OBS_R_MAX` |
| 整个圆的 x 范围 | 100…539（两侧玩家方块外各留约 60 px；100 和 539 关于屏幕中线对称） | `OBS_X_MIN`、`OBS_X_MAX` |
| 圆心 y | 0…479（圆可以被上下边切掉一部分） | |
| 任意两个圆 | 圆心距离 ≥ r₁ + r₂ + 10（不重叠，中间留空） | `OBS_GAP` |
| 和两人之间的直线 | 不检查，纯随机 | |

Reset 后的第一局用固定地图 `OBS_DEFAULT`：(240, 320) r = 50、(390, 140) r = 45、(480, 380) r = 40。

玩家所在的列（x 24…40 和 599…615）在 100…539 之外，所以障碍物永远不会盖住玩家，随机出来的高度总是合法的。随机地图也不会把路完全堵死：在 300 组随机地图 + 随机位置上检查过，每组都有能命中的系数（附录 B）。

### 4.6 系数
- 存储方式：在 `coef_entry` 内部用 sign + magnitude 存储（`neg`，`mag[9:0]`，0…999）。对外输出为 11-bit two's complement 的 `a`、`b`、`c`。
- `c` 在各处都已经连线，但在加入 cubic 扩展（§10）之前**固定为 0**。

---

## 5. 曲线数学

### 5.1 缩放（系数 → 每列的单位，Q15.26）
| 项 | 实际值 | 寄存器值（×2²⁶） | 含义 |
|---|---|---|---|
| `A` | `a · 2⁻¹⁷` px/col² | `a <<< 9` | `a = −100` → 屏幕上一条平缓、开口向下的弧线 |
| `B` | `b · 2⁻⁷` px/col | `b <<< 19` | `b = 128` → 斜率 1（45°）；最大约 7.8 |
| `C` | `c · 2⁻²⁶` px/col³ | `c` | 保留（cubic） |

`<<<` 作用在 sign-extend 后的 42-bit 值上。11-bit 系数要**先** sign-extend 到 42 bit，**再**移位。

和 320×240 时相比：pixel 边长减半，所以一次项不变、二次项 ÷2、三次项 ÷4。同样的 `a, b, c` 在屏幕上画出的曲线形状和以前一样（误差 ≤ 1 px）。

### 5.2 Forward difference（不用乘法器）
对 `y(t) = C t³ + A t² + B t`，`y(0) = 0`：

| 寄存器 | 初值（`eval_init` 时） | 每次 `eval_step` 的更新 |
|---|---|---|
| `Y` | 0 | `Y ← Y + D1` |
| `D1` | `C + A + B` | `D1 ← D1 + D2` |
| `D2` | `6C + 2A` | `D2 ← D2 + D3` |
| `D3` | `6C` | 常数 |

三个更新在**同一个 clock edge** 发生，用的都是*旧值*（non-blocking assignment）。走了 `k` 步之后，`Y = y(k)`，在 fixed point 下是精确的。`C = 0` 时就退化为二次函数（`D3 = 0`）。`6C = (C<<2) + (C<<1)`。

整数部分：`y_int = Y[41:26]`。它等于 `Y >>> 26`（arithmetic shift，向下取整）截成 16 bit，但直接取位段不依赖 signed 声明，不容易写错。屏幕行：`ny = y0 − y_int`（signed 运算，见 §4.1）。

### 5.3 为什么这样缩放
- 在远端（`t ≈ 575`），`a` 每改 1，终点移动约 2.5 px；`b` 每改 1，终点移动约 4.5 px。目标 sprite 宽 33 px（身体部分大约 20–30 px），所以瞄准足够精细，又不会太繁琐。
- `Y` 不会溢出：一旦 `|y_int| > 480`，walker 就停止，所以 `|Y| < 2³⁵`，远在 42 bit 以内。
- 用于调试和调平衡的命中示例见附录 B。

---

## 6. Module 规格

方括号里是负责人。“comb.” = 纯组合逻辑。

### 6.1 `func_eval_poly` [Will]
每个 `eval_step` 把多项式往前算一列。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `clk`, `resetn` | in | 1 | |
| `eval_init` | in | 1 | pulse：根据 `a, b, c` 载入初始差分 |
| `eval_step` | in | 1 | pulse：`t` 加 1 |
| `a`, `b`, `c` | in | 11 signed | 系数；从 `eval_init` 到这一发结束必须保持稳定 |
| `y_int` | out | 16 signed | `Y[41:26]`（`Y` 寄存器的位段，组合输出）；在 `eval_init`/`eval_step` 那一拍的时钟沿更新 `Y`，所以**下一个 cycle** 有效 |

行为：见 §5.2，此外什么都不做，也不需要知道屏幕的任何信息。
**约定（以后的 evaluator 都要遵守）：** `eval_init` 之后 `y_int = 0`；第 n 次 `eval_step` 之后的下一个 cycle，`y_int = floor(f(n))`。

### 6.2 `curve_walker` [Will]
逐列前进，换算到屏幕坐标，补线，做碰撞检测，并输出要画的 pixel。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `clk`, `resetn` | in | 1 | |
| `start` | in | 1 | 来自 `game_ctrl` 的 pulse |
| `tick` | in | 1 | 来自 `rate_div`：每个 tick 前进一列 |
| `dir` | in | 1 | 0 = 向右（P1），1 = 向左（P2） |
| `x0`, `y0` | in | 10, 9 | 射击者中心 |
| `tx`, `ty` | in | 10, 9 | 目标中心 |
| `obs` | in | 75 | 当前这一局的障碍物（§4.5），射击期间不变 |
| `eval_init`, `eval_step` | out | 1 | 送给 evaluator；**组合输出**：`eval_init = (state==INIT)`，`eval_step = (state==WAIT_TICK) && tick` |
| `y_int` | in | 16 signed | 来自 evaluator |
| `px`, `py` | out | 10, 9 | 要画的 pixel |
| `plot` | out | 1 | 本 cycle 画 `(px, py)` |
| `done` | out | 1 | 这一发结束时的 pulse |
| `result` | out | 2 | `2'b00` 出界，`2'b01` 撞墙，`2'b10` 命中；从 `done` 起有效 |

内部寄存器：`sx`（11-bit signed 列号）、`cy`（上一次画到的行，11-bit signed）、`fy`（正在补的行，11-bit signed）、`step`（±1）。
内部 wire：`ny = $signed({3'b0, y0}) − y_int`（这一列的目标行，11-bit signed）。**`ny` 必须是 wire**：`CALC` 当拍就要用它算 `fy`；`y_int` 在下一次 `eval_step` 之前保持不变，所以 `FILL` 期间 `ny` 也稳定。
碰撞比较全部用 signed 11-bit 计算。内部自己例化一个 `obstacle_map`，把 `obs` 接过去。
**命中**：`(sx, fy)` 在目标的 33×33 框里（`|sx − tx| ≤ PR` 且 `|fy − ty| ≤ PR`），**并且** 这个 pixel 在 sprite 里是不透明的。不透明与否查 `sprite_mask`（`player = ~dir`，即对手；`row = fy − ty + PR`，`col = sx − tx + PR`）。`sprite_mask` 由 `tools/build_sprite_mask.py` 从 `player_sprites.mif` 生成（透明色 `9'h1C7` → 0），是 2 × 33 行 × 33 bit 的组合逻辑 ROM（LUT），所以和以前的方框判定一样在同一拍得出结果。换了 sprite 要重新运行这个脚本。
**自己的 sprite**：`|sx − x0| ≤ PR` 且 `|fy − y0| ≤ PR` 时不画（D12）。

| State | 动作 | 下一状态 |
|---|---|---|
| `IDLE` | 等待 | `start` → `INIT` |
| `INIT` | `eval_init=1`；`sx←x0`；`cy←y0` | `WAIT_TICK` |
| `WAIT_TICK` | 收到 `tick` 时：`eval_step=1`；`sx←sx±1` | `CALC` |
| `CALC` | `ny = y0 − y_int`；若 `sx` 不在 0…639 → result=出界；否则 `fy ← (ny==cy) ? cy : cy+step`（`step = sign(ny−cy)`） | `DONE` 或 `FILL` |
| `FILL` | **按以下顺序**检查 pixel `(sx, fy)`：出界 → `DONE`；撞墙 → `DONE`；命中 → `DONE`；否则若不在自己的 33×33 框里则 `plot=1`。若 `fy==ny`：`cy←ny` → `WAIT_TICK`；否则 `fy←fy+step`（停留在 `FILL`） | |
| `DONE` | `done=1` | `IDLE` |

说明：
- 需要 `CALC` 这个 state，是因为 `Y` 在 `WAIT_TICK` 那一拍的时钟沿才更新，`y_int` 下一个 cycle 才有效。**这要求 `eval_step` 是组合输出**：如果在 always 块里用 `<=` 把它写成寄存器，它会晚一拍、在 `CALC` 那一拍才拉高，`CALC` 读到的就是旧值，整条曲线错开一列。
- `FILL` 每个 clock 处理一个 pixel。即使一次跳 480 px，也只需要 480 个 cycle（9.6 µs），远小于一个 tick。
- **M1 简化：** 不补线，每列只检查并画 `(sx, ny)`（检查顺序同 `FILL`，自己方块内同样不画）。`FILL` 在双人循环和计分完成之后再加（§8）。golden model 用 `--nofill` 生成 M1 的期望值（附录 B）。
- 第一列是 `x0 ± 1`，所以曲线不会“命中”射击者自己。

### 6.3 `obstacle_map` [Will] — comb.
| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `x`, `y` | in | 10, 9 | |
| `obs` | in | 75 | 3 个圆（§4.5） |
| `wall` | out | 1 | `(x, y)` 在任意一个圆内时为 1 |

每个圆：`dx = |x − cx|`，`dy = |y − cy|`，`d² = dx² + dy²`（20 bit），和 `r·(r+1)`（12 bit）比较。用绝对值是为了让所有运算都是 unsigned，避免 signed / unsigned 混在一起（§4.1）。每个实例有 6 个 10-bit 平方和 3 个 6-bit 小乘法，Quartus 会用 DSP block 实现。

共两个实例：`scene_drawer` 和 `curve_walker` 里各一个。

### 6.4 `rate_div` [Will]
参数 `N`（默认 125,000 → 每秒 400 列，约 1.6 秒横穿屏幕）。输出 `tick` 每 `N` 个 cycle 发一次 pulse。仿真时用 `N = 4`。

### 6.5 `position_gen` [Will]
- 16-bit Fibonacci LFSR（taps 16, 14, 13, 11；seed `16'hACE1`），**每个 cycle 都在运行**，`pos_load` 出现的时间取决于玩家操作，所以能得到随机性。
- 收到 `pos_load` pulse 时：`p1y ← 100 + lfsr[7:0]`，`p2y ← 100 + lfsr[15:8]`。
- Reset 时：`p1y = p2y = 240`。
- 输出 `p1y`、`p2y`（9-bit）。`P1X`/`P2X` 是 `params.vh` 中的常量。

### 6.6 `ps2_decoder` [Tony]
把 `PS2_Controller` 送来的原始 byte stream 整理成干净的**按键事件**。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `byte`, `byte_en` | in | 8, 1 | 来自 `PS2_Controller`（`received_data`、`received_data_en`） |
| `key_code` | out | 8 | 按下的键的 make code |
| `key_ext` | out | 1 | 前面有 `E0` 时为 1 |
| `key_ev` | out | 1 | pulse：发生了一次**新的**按键 |

| State | 收到的 byte | 动作 / 下一状态 |
|---|---|---|
| `NORMAL` | `E0` | `ext←1` → `NORMAL` |
| | `F0` | → `BREAK` |
| | 其他 `k` | 若 `k == held`：忽略（auto-repeat）；否则 `key_ev=1`，`held←k`；`ext←0` |
| `BREAK` | 任何 byte `k` | 若 `k == held`：`held←0`。不论是否相等：`ext←0`，**一律回到 `NORMAL`** |

注意：`BREAK` 收到任何 byte 都要回到 `NORMAL`。如果只在 `k == held` 时才回去，按住 1、再按 2、然后先松开 1 时就会一直卡在 `BREAK`。

Auto-repeat 过滤：按住一个键时，键盘会重复发送它的 make code，只有第一次会产生 `key_ev`。

### 6.7 `coef_entry` [Tony]
按**玩家分别**保存系数，并实现编辑功能。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `key_code`, `key_ext`, `key_ev` | in | | 来自 `ps2_decoder` |
| `enable` | in | 1 | 来自 `game_ctrl`（只在 `S_INPUT` 时为高） |
| `player` | in | 1 | 编辑和输出哪个玩家的系数 |
| `SW[9:0]`, `key1_p`, `key2_p`, `key3_p` | in | | debug mode（见下文），按键按下 pulse |
| `a`, `b`, `c` | out | 11 signed | 当前玩家的系数（目前 `c = 0`） |
| `field` | out | 2 | 选中的字段：0 = a，1 = b（2 = c，保留） |
| `sel_neg`, `sel_mag` | out | 1, 10 | 选中字段的符号和数值，送给 `status_display` |
| `fire` | out | 1 | pulse |

寄存器：`{neg, mag}` × {a, b} × {P1, P2}（共 4 组），以及 `field`。

键盘编辑（只在 `enable && key_ev` 时生效）：

| 按键 | 对当前玩家选中字段的作用 |
|---|---|
| 数字 `d` | `m = mag·10 + d`（`mag·10 = (mag<<3)+(mag<<1)`）；只有 `m ≤ 999` 时才写入。**`m` 要用 14 bit**：最大 999·10+9 = 9999；如果只用 10 bit，9999 会回绕成 783，反而通过 `≤ 999` 的判断被错误写入 |
| `-` | `neg ← ~neg` |
| Backspace | `mag ← 0`，`neg ← 0` |
| Tab | `field ← field ^ 1` |
| Enter | `fire = 1` |

**Debug mode（`SW9 = 1`）：** 忽略键盘。`KEY1` → `a ← 4 · sign-extend(SW[7:0])`，`KEY2` → `b ← 4 · sign-extend(SW[7:0])`，`KEY3` → `fire`。范围是 −512…508，步长 4，足以打出大部分能命中的射击（附录 B）。×4 就是 `<<< 2`。

在 `enable` 的上升沿（每个回合开始时），`field` 复位为 `a`。

### 6.8 `scene_drawer` [Tony]
用 raster scan 重画整个屏幕：307,200 个 pixel，每 cycle 一个（约 6.1 ms）。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `start` | in | 1 | pulse |
| `mode` | in | 2 | 0 = 普通场景，1 = 全屏填 `C_P1`，2 = 全屏填 `C_P2`。胜利画面改由 `win_screen` 画以后，top level 固定接 `MODE_SCENE`，1 / 2 不再使用 |
| `p1y`, `p2y` | in | 9 | |
| `obs` | in | 75 | 当前这一局的障碍物（§4.5）；只在 `pos_load` 时改变，扫屏期间不变，所以不用锁存 |
| `x`, `y`, `colour`, `plot` | out | 10, 9, 9, 1 | `plot = busy` |
| `done` | out | 1 | 画完最后一个 pixel 后的 pulse |

**在 `start` 时锁存 `mode`**（以及 `p1y`、`p2y`），整个扫屏过程都用锁存的值。`game_ctrl` 给出的 `mode` 只保证在 `start` 那一拍有效。
颜色优先级：P1 / P2 sprite 不透明的 pixel（`player_sprite` ROM，同步读，所以 `x, y, plot` 晚一拍输出）→ 障碍物 → 背景。sprite 是中心 ± `PR` 的 33×33 框。
计数方式：`x` 从 0 数到 639，回绕时 `y+1`；画完 `(639, 479)` 后结束。

### 6.9 `status_display` [Tony] — comb. + 少量寄存器
| 输出 | 内容 |
|---|---|
| `HEX5` | P1 比分（0–3） |
| `HEX4` | P2 比分（0–3） |
| `HEX3` | `sel_neg` 时显示 `-`，否则不亮 |
| `HEX2..0` | `sel_mag` 的十进制值，用 **binary→BCD（double dabble）**，10-bit → 3 位数字 |
| `LEDR9` / `LEDR8` | 轮到 P1 / P2 |
| `LEDR1..0` | 选中字段 one-hot（`01` = a，`10` = b） |
| `LEDR7` | 上一发命中时，在 1 秒的暂停期间亮起 |
| 游戏结束 | `HEX3..0` 显示 `P  1` / `P  2`；所有 `LEDR` 以 2 Hz 闪烁 |

### 6.10 `pixel_mux` [Tony] — comb.
`mux_sel = 0` → 输出 `scene_drawer` 的信号（`title_sel = 1` 时换成 `title_screen` 的信号，`label_sel = 1` 时换成 `turn_label` 的信号，`win_sel = 1` 时换成 `win_screen` 的信号）。`mux_sel = 1` → 输出 walker 的 `px, py, plot`，颜色为 `player ? C_CURVE2 : C_CURVE1`；walker 的点落在回合标签的框里时不写（`plot = 0`，只是不显示，碰撞判定不受影响）。开始画面、画标签和胜利画面期间 `mux_sel` 一定是 0。

### 6.11 `game_ctrl` [Will]
| State | `mux_sel` | 输出 / 动作 | 下一状态 |
|---|---|---|---|
| `S_TITLE_DRAW` | 0 | `title_sel=1`，`start_title=1`；`count ← 1` | `S_TITLE_WAIT` |
| `S_TITLE_WAIT` | 0 | `title_sel=1`；`count++` | `start_game` → `S_NEW_ROUND`；`title_done` → `S_TITLE` |
| `S_TITLE` | 0 | `title_sel=1`；`count++` | `start_game` → `S_NEW_ROUND`；`count = BLINK_N − 1` → 翻转 `prompt_on`，`S_TITLE_DRAW` |
| `S_NEW_ROUND` | 0 | `pos_load=1`（`position_gen` 换位置，`obstacle_gen` 换地图） | `S_DRAW` |
| `S_DRAW` | 0 | `start_draw=1`，`mode=MODE_SCENE` | `S_WAIT_DRAW` |
| `S_WAIT_DRAW` | 0 | | `draw_done` → `S_LABEL` |
| `S_LABEL` | 0 | `label_sel=1`，`start_label=1` | `S_WAIT_LABEL` |
| `S_WAIT_LABEL` | 0 | `label_sel=1` | `label_done` → `S_INPUT` |
| `S_INPUT` | 1 | `input_en=1` | `fire` → `S_SHOOT` |
| `S_SHOOT` | 1 | `start_shot=1` | `S_WAIT_SHOT` |
| `S_WAIT_SHOT` | 1 | 收到 `shot_done` 时：锁存 `last_hit = (result==RES_HIT)`；命中则 `score[player]++` | `S_SHOW` |
| `S_SHOW` | 1 | 等待 1 秒（`SHOW_CYCLES`） | 命中且比分 = 3 → `S_OVER_DRAW`；命中 → 交换玩家，`S_NEW_ROUND`（重画，清掉所有曲线）；**未命中 → 交换玩家，`S_LABEL`（只重画左上角的名字，不重画场景，曲线留在屏幕上）** |
| `S_OVER_DRAW` | 0 | `win_sel=1`，`start_win=1`（`win_screen` 锁存 `player` = 获胜者） | `S_WAIT_OVER` |
| `S_WAIT_OVER` | 0 | `win_sel=1` | `win_done` → `S_OVER` |
| `S_OVER` | 0 | `game_over=1` | `start_game` → 比分清零，`player = P1`，`last_hit = 0`，`S_NEW_ROUND`（新的一局，不回开始画面） |

**`mux_sel` 是电平信号，由 state 直接译码**（上表第二列），不是只在某一拍拉高的 pulse。walker 在 `S_SHOOT`、`S_WAIT_SHOT` 期间一直在画点，`scene_drawer` 在 `S_DRAW`/`S_WAIT_DRAW` 期间、`win_screen` 在 `S_OVER_DRAW`/`S_WAIT_OVER` 期间一直在扫屏，这些 state 里 `mux_sel` 都必须保持对应的值。

Reset → `S_TITLE_DRAW`，`player = P1`，比分清零，`prompt_on = 1`。
输入：`start_game` = 键盘 Enter 的 `key_ev` 或 `KEY3` 的 pulse（top level 里产生，开始画面上没有键盘也能开始）；`title_done` 来自 `title_screen`；`label_done` 来自 `turn_label`；`win_done` 来自 `win_screen`。`start_game` 在开始画面和胜利画面（`S_OVER`）上有效。
输出：`player`、`score1`、`score2`、`mux_sel`、`title_sel`、`label_sel`、`win_sel`、`input_en`、`start_draw`、`start_shot`、`start_title`、`start_label`、`start_win`、`prompt_on`、`pos_load`、`last_hit`、`game_over`。
每次进入 `S_INPUT` 之前一定经过 `S_LABEL`，而且那时 `player` 已经是这一回合的射击者，所以左上角永远显示当前的射击者。

**开始画面的闪烁：** `S_TITLE_DRAW` 到下一次 `S_TITLE_DRAW` 正好 `BLINK_N` 个 cycle（`BLINK_CYCLES` = 25,000,000，0.5 秒，包括重画的 6 ms），每次翻转 `prompt_on` 并整屏重画一遍。`count` 和 `S_SHOW` 共用。重画期间（`S_TITLE_WAIT`）按 Enter 也会直接开始：`scene_drawer` 会重画整个屏幕，`title_screen` 剩下的 pixel 因为 `title_sel = 0` 不会写进 VGA。
开始游戏的那次 Enter 不会同时发射：那一拍 `input_en = 0`，`coef_entry` 不理它。
第一局的 `pos_load` 在玩家按 Enter 时才发生，所以第一局的位置和障碍物也是随机的（`OBS_DEFAULT`、`PY_RESET` 只是 reset 时的初值，实际游戏里看不到）。
`dir = player`；walker 的 `x0/y0 = player ? (P2X, p2y) : (P1X, p1y)`；`tx/ty` 取另一方。

### 6.12 `obstacle_gen` [Will]
每局开始时给出一张新的随机障碍物地图（§4.5）。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `clk`, `resetn` | in | 1 | |
| `pos_load` | in | 1 | 来自 `game_ctrl` 的 pulse（和 `position_gen` 用同一个） |
| `obs` | out | 75 | 当前这一局的地图，只在 `pos_load` 之后改变 |

**一直在后台生成。** 内部有两份地图：`ready` 是最近一次生成完的合法地图，`obs` 是这一局正在用的。收到 `pos_load` 时 `obs ← ready`。Reset 时两份都是 `OBS_DEFAULT`，所以任何时刻 `ready` 都是合法的，`game_ctrl` 不用等它。和 `position_gen` 一样，`pos_load` 什么时候来取决于玩家，所以拿到哪张地图是随机的。

**生成方法（rejection sampling，一次放一个圆）：**
- 32-bit Fibonacci LFSR（taps 32, 22, 2, 1；seed `32'h2545F491`），每个 cycle 走一步。
- 每 32 个 cycle 取一次候选：`r = 30 + lfsr[4:0]`（30…61），`cx = 100 + lfsr[13:5]`（100…611），`cy = lfsr[22:14]`（0…511）。隔 32 拍取一次，LFSR 的 bit 全部换过一遍，前后两个候选不相关。
- 候选先存进寄存器，下一拍再判断（判断用的乘法不直接接在 LFSR 后面）。合法的条件：`r ≤ 60`，`cx − r ≥ 100`，`cx + r ≤ 539`，`cy ≤ 479`，并且和这张地图里已经放好的每个圆都满足 `(Δx)² + (Δy)² ≥ (r₁ + r₂ + 10)²`。
- 合法就放进第 `idx` 个位置，`idx + 1`；不合法就丢掉，等下一个候选。3 个都放好后写进 `ready`，`idx` 回到 0，开始生成下一张。

**速度：** 仿真 10 万张地图，平均 185 个 cycle（3.7 µs）一张，最长 832 个 cycle。两次 `pos_load` 之间至少要画一屏（307,200 个 cycle），所以每局一定拿到新地图。不会卡住：圆心的 x 范围至少 320 px 宽，而一个圆“禁止别的圆心进入”的范围直径最多 260 px（(60 + 60 + 10) × 2），放好 2 个圆以后一定还有地方放第 3 个。


### 6.13 `title_screen` — 开始画面
用 raster scan 画开始画面：307,200 个 pixel，每 cycle 一个（约 6.1 ms），和 `scene_drawer` 一样。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `start` | in | 1 | pulse |
| `prompt_on` | in | 1 | 在 `start` 时锁存：1 = 画 PRESS ENTER 按钮，0 = 按钮区域画成地面颜色 |
| `x`, `y`, `colour`, `plot` | out | 10, 9, 9, 1 | |
| `done` | out | 1 | 最后一个 pixel 写完之后的那一拍 pulse |
| 参数 `INK_FILE` | | | 墨水 ROM 的 `$readmemh` 路径；Quartus 用默认的 `title_ink.mem`（相对 `quartus/`），仿真传 `quartus/title_ink.mem` |

画面分两层，这样不用存一整张 640×480 的彩色图（那要 2.76 Mbit，放不下）：

- **形状层**（比较器）：`y >= 300` 是深蓝地面，以上是 `C_CREAM`；P1 半圆圆心 (150, 300) r = 100（`C_P1`），P2 半圆 (490, 300) r = 80（`C_P2`）；P1 方块 x 139–160、y 280–299（`C_BG`），P2 方块 x 479–500（`C_CREAM`）；按钮 x 215–424、y 400–435。
- **墨水层**（ROM）：标题、虚线弹道、P1/P2 标签、按钮上的字。1 bit/pixel，38,400 × 8 bit = 307,200 bit（约 38 个 M10K）。byte `k = y·80 + x/8`，bit `x mod 8`。由 `tools/build_title_screen.py` 生成 `quartus/title_ink.mem`，同时生成预览 `docs/title_screen.png`、`docs/title_screen_off.png`。

墨水的颜色由位置决定：地面以上 → `C_BG`；按钮里 → `C_BG`（按钮灭的时候整个按钮区域都是 `C_BG`）；地面上其他地方 → `x < 320` 为 `C_P1`，否则 `C_P2`。

ROM 是同步读（这样 Quartus 才会放进 M10K），所以多一级 pipeline：计数器 `(cx, cy)` 发出地址，下一拍 `x, y, plot` 和 ROM 输出一起有效，`colour` 由组合逻辑算出。改版面时 `title_screen.v` 和 `build_title_screen.py` 里的常量要一起改。

### 6.14 `turn_label` — 左上角的回合标签
在左上角写现在轮到谁发射：P1 = 黄色（`C_CURVE1`）的 “PIKACHU”，P2 = 紫色（`C_CURVE2`）的 “GENGAR”。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `start` | in | 1 | 来自 `game_ctrl` 的 pulse（`S_LABEL`） |
| `player` | in | 1 | 在 `start` 时锁存 |
| `x`, `y`, `colour`, `plot` | out | 10, 9, 9, 1 | |
| `done` | out | 1 | 最后一个 pixel 写完之后的那一拍 pulse |

- 每次画整个 88×22 的框（x 4…91、y 4…25，1,936 个 pixel，约 39 µs），框里不是字的地方画 `C_BG`，所以会擦掉上一个名字。框在障碍物区域（x ≥ 100）左边、玩家（y ≥ 84）上面，不会盖住它们；曲线不会画进这个框（§6.10）。
- 字体 5×7，每个字 6 列（含 1 列间隔），放大 2 倍；两个名字的 bitmap 是写在 `turn_label.v` 里的常量（每行 41 bit），不占 memory。常量由 `tools/font5x7.py "PIKACHU" 6` 生成。
- 输出和 `title_screen` 一样晚计数器一拍（寄存器输出）。

### 6.15 `win_screen` — 胜利画面
用 raster scan 画满整个屏幕（307,200 个 pixel，约 6.1 ms），和 `title_screen` 一样。预览：`tb_win_screen` 生成 `sim/win_p1.ppm`、`sim/win_p2.ppm`。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `start` | in | 1 | 来自 `game_ctrl` 的 pulse（`S_OVER_DRAW`） |
| `winner` | in | 1 | 在 `start` 时锁存：0 = P1 Pikachu，1 = P2 Gengar（`game_ctrl` 接 `player`，游戏结束时没有交换） |
| `x`, `y`, `colour`, `plot` | out | 10, 9, 9, 1 | |
| `done` | out | 1 | 最后一个 pixel 写完之后的那一拍 pulse |

版面（颜色优先级从上到下）：

- **标题** y 36–63：“PIKACHU WINS!” / “GENGAR WINS!”，5×7 字体放大 4 倍，每个字 8 列（找列只要移位），颜色 = 获胜者曲线的颜色（`C_CURVE1` 黄 / `C_CURVE2` 紫），水平居中。
- **PRESS ENTER TO RESTART** y 424–437：放大 2 倍，`C_CREAM`。
- **获胜者的 sprite**：放大 8 倍（264×264），左上角 (188, 118)，只画不透明的 pixel。用自己的 `player_sprite` ROM（和 `scene_drawer` 的内容一样，再多约 3 个 M10K）。
- **圆**：圆心 (320, 250)，r = 150，Pikachu 是天蓝 `9'b011_101_111`，Gengar 是浅紫 `9'b110_101_111`。
- **背景** `C_BG`。

字的 bitmap 是 `tools/font5x7.py` 生成的常量（`python3 tools/font5x7.py "PIKACHU WINS!" 8`）。sprite ROM 是同步读，所以和 `title_screen` 一样多一级 pipeline：计数器发出地址，下一拍 `x, y, plot` 和 ROM 输出一起有效，`colour` 由组合逻辑算出。

---

## 7. Top-level 引脚分配

`graph_war_top` 例化上面所有 module，以及 `vga_adapter` 和 `PS2_Controller`。引脚分配使用 lab 里的 DE1-SoC 文件（`DE1_SoC.qsf`）。

| Pin | 用途 |
|---|---|
| `CLOCK_50` | 系统 clock |
| `KEY[0]` | reset（active-low） |
| `KEY[1..3]` | debug：载入 a / 载入 b / 发射；开始画面上 `KEY3` = 开始游戏 |
| `SW[9]` | 开启 debug mode；`SW[7:0]` 为 debug 输入值 |
| `PS2_CLK`, `PS2_DAT` | 键盘（inout） |
| `HEX5..HEX0`, `LEDR[9:0]` | 见 §6.9 |
| `VGA_R/G/B[7:0]`, `VGA_HS`, `VGA_VS`, `VGA_BLANK_N`, `VGA_SYNC_N`, `VGA_CLK` | `vga_adapter` |

`vga_adapter` 参数：`RESOLUTION = "640x480"`，`MONOCHROME = "FALSE"`，`BITS_PER_COLOUR_CHANNEL = 3`，`BACKGROUND_IMAGE` = 一个全黑的 640×480 `.mif`（`quartus/black_640_9.mif`）。2026-11-25 从 320×240 改为 640×480。参数名和 port 名以课程实际提供的 adapter 文件为准。

---

## 8. 进度、milestone 与分工

周数按课程日历（第 8 周 = 11 月 2 日那一周）。每个 milestone 的 PDF 要在我们 lab **之前**交到 Quercus，内容包括每个人完成的工作、要演示的代码及其说明，以及 **ModelSim 波形**。

| 周 | Tony Zuo — display & input | William Li — math & game logic |
|---|---|---|
| **8**（11/2） | 在 DESim 里以 320×240 跑 VGA demo；确认 adapter 的 port 和参数；建立 `params.vh` | 跑 PS/2 demo；Python golden model（附录 B） |
| **9**（11/9） | `scene_drawer` + `pixel_mux` + testbench；场景在板上显示 | `func_eval_poly` + `curve_walker`（不补线）+ `obstacle_map` + `rate_div` + 各自的 testbench；`m1_ctrl`（见下文） |
| **10 — M1**（11/16） | **Board：** 画出场景；集成 walker 和 `m1_ctrl`，让 P1 的曲线用 **SW 系数**动画显示，并在障碍物或屏幕边缘停下。**Sim：** `scene_drawer`，开始做 `ps2_decoder` | **Sim：** evaluator 与 golden model 对比；walker 的出界、撞墙、命中三种情况（期望值用 `--nofill`）；`obstacle_map`；`m1_ctrl` |
| **11 — M2**（11/23） | `ps2_decoder` + `coef_entry`（键盘 + debug）、带 BCD 的 `status_display`。**Board：** 打字时 HEX 跟着显示。**Sim：** decoder（make/break/E0/repeat）、系数编辑、BCD | 先做 `game_ctrl`、`position_gen`、P2 向左发射、计分，**完成双人循环后**再加 `FILL` 补线。**Board：** 完整的双人循环。**Sim：** `game_ctrl` 完整一回合、walker 补线 |
| **12 — Final**（11/30） | 胜利画面的填色模式、LEDR 效果、slides、照片 | 集成、debug、调整 `N` 和缩放；`FILL` 如果 M2 没做完就在这周补上；备用视频 |
| stretch | — | cubic 的 `c` 字段（§10），然后是 sine evaluator |

集成方式是 **build-up**：每周的板上演示都是上一周的版本再加新 module。每个 milestone 打一个 git tag（`m1`、`m2`）作为退路。

**M1 的临时控制 `m1_ctrl`**：M1 要用 SW 系数发射曲线，但 `coef_entry` 和 `game_ctrl` 都排在 M2，所以 M1 需要一个临时的小 FSM。它的功能：`KEY1`/`KEY2` 把 `4·SW[7:0]` 载入 a/b（同 §6.7 的 debug mode）；`KEY3` 先启动 `scene_drawer` 重画，等 `draw_done` 后再启动 `curve_walker`；按 state 输出 `mux_sel`（重画时 0，射击时 1）。只支持 P1。M2 之后它保留为退路。**负责人待定**（建议 Will，因为它就是 `game_ctrl` 的雏形；见 §11）。

**工作量平衡检查（每人 ≥ 1.5 个 lab）：** Tony：scene raster + mux + PS/2 decoder FSM + 系数编辑器 + BCD/HEX 显示。Will：fixed-point evaluator + 带补线和碰撞检测的 walker FSM + game FSM + LFSR/rate divider。两人共同负责：top level 和集成。

---

## 9. Verification plan

每个 module 都有自己的 testbench（`tb_<module>.v`），在 ModelSim 中运行。计时很长的 module 用小参数仿真（`rate_div N=4`，`SHOW_CYCLES=10`）。

| Module | Test case（必须通过） |
|---|---|
| `func_eval_poly` | `a=b=0` → `y_int` 始终为 0；`b=128, a=0` → `y_int = t`；`a=−100, b=300`，走 300 步 → 每个 `t` 都和 golden model 一致；负系数；运行中途 reset |
| `curve_walker` | 测试地图里圆 0 = (250, 240) r = 50：从 (32,240) 水平射击 → 画了 151 个 pixel 后在第 200 列 `wall`（第 33–48 列在自己的 sprite 框里，不画）；从 (32,200) 水平射击 → 打在圆弧上，第 220 列 `wall`，171 个 pixel；擦过 Pikachu 第 0 行（只有第 3、4 列不透明）→ 在 x = 20 `hit`；擦过 Gengar 第 32 行 → 在 x = 612 `hit`（证明透明的地方不算命中）；陡峭射击 → 从顶部 `off-screen`；已知命中的系数组合（附录 B）→ `hit`，pixel 数与表中对应的 fill / nofill 列一致；`dir=1` 的镜像情况；`eval_step` 和 `y_int` 的时序：`CALC` 读到的是这一步的新值；补线时：相邻两个画出的 pixel 之间纵向间隔不超过 1 px |
| `m1_ctrl` | `KEY1`/`KEY2` 正确载入 `4·SW`；`KEY3` → 先 `start_draw`，`draw_done` 之后才 `start_shot`；`mux_sel` 在重画期间为 0、射击期间为 1 |
| `obstacle_map` | 每个圆的圆心和上下左右最边上的 pixel → 1，再往外一个 pixel → 0；全屏逐点和公式比较；pixel 总数 = 三个圆的面积之和（不重叠）；被屏幕上下边切掉的圆 |
| `obstacle_gen` | reset 后是 `OBS_DEFAULT`；连续 2000 局的随机地图都满足 §4.5 的所有规则；`obs` 只在 `pos_load` 之后改变；半径用到 30 和 60，圆心覆盖整个 x、y 范围；相邻两局的地图不同；再次 reset 后，同样的时间点得到同样的地图 |
| `scene_drawer` | `plot` 恰好 307,200 个 cycle；`done` 只出现一次；两张地图（默认地图、被上下边切掉的圆）逐 pixel 颜色正确；mode 1/2 是纯色填充；`mode` 只在 `start` 那一拍有效时仍然整屏都按该 mode 画 |
| `ps2_decoder` | `1C` → 一个事件；`1C 1C 1C` → 只有一个事件；`F0 1C` → 没有事件，之后 `1C` → 一个事件；`E0 75` → `ext=1`；按住 1 再按 2 后先松开 1（`16 1E F0 16`）→ 回到 `NORMAL`，之后 `1E` 的重复仍被过滤 |
| `coef_entry` | 输入 `1 2 5` → 125；`9 9 9 9` → 保持 999（不会回绕成 783）；`-` 切换符号；Backspace → 0；Tab 切换字段；P1、P2 的值互不影响；`enable=0` 时忽略按键；debug mode 能载入 `SW` |
| `status_display` | 0、9、10、99、100、999 的 BCD；符号位不亮 / 显示负号 |
| `turn_label` | 在 `tb_graph_war_top` 里测：第一局画完后框里正好是黄色 PIKACHU（428 个字的 pixel，其余是 `C_BG`）；P1 未命中后变成紫色 GENGAR；P2 之后变回 PIKACHU；曲线没有画进框里；画场景 + 标签正好 307,200 + 1,936 次写入，未命中时只写曲线 + 1,936 |
| `win_screen` | 两个获胜者各画一张：`plot` 恰好 307,200 次，每个 pixel 写一次，`done` 在最后一次写入后一拍；放大 8 倍的 sprite 和 sprite ROM 逐 pixel 一致（透明的地方是圆或背景）；标题是获胜者颜色的字，PRESS ENTER TO RESTART 在；忙的时候 `start` 被忽略。`tb_graph_war_top` 里再把 `result` 强制成命中打完一整局：胜利画面正确，按 Enter 之后比分清零、P1 先手、画出新场景 |
| `title_screen` | `plot` 恰好 307,200 次，每个 pixel 写一次，`done` 在最后一次写入后一拍；天空、地面、半圆、方块、按钮的颜色；标题 / 弹道 / 标签 / 按钮文字的墨水都在；`prompt_on = 0` 时按钮区域全是 `C_BG`，其他 pixel 和 `prompt_on = 1` 完全一样；忙的时候 `start` 被忽略 |
| `game_ctrl` | reset → 开始画面，不 `pos_load`、不画场景；`prompt_on` 每 `BLINK_N` 个 cycle 翻转一次并重画；开始画面上 `fire` 被忽略；重画期间按 `start_game` 也能开始；每次进入 `S_INPUT` 之前都为当前玩家画了回合标签；未命中 → 交换玩家，**不重画场景**，只画标签；命中 → 比分 +1，`pos_load`，重画；第三次命中 → 进入 `S_OVER_DRAW`，`start_win` 时 `player` 是获胜者，等 `win_done` 后进入 `S_OVER`；胜利画面上按 `start_game` → 比分清零、P1 先手、`pos_load` + 重画，不回开始画面；`mux_sel` 在每个 state 都等于 §6.11 表中的值 |

板上 / DESim 检查：VGA 场景和曲线先在 DESim（Windows）上验证；键盘只能在真实的板子上测。

---

## 10. 扩展计划 cubic 与 sine

### Cubic 项（小改动）
1. `coef_entry`：每个玩家增加一组 `c` 的 `{neg, mag}`；`Tab` 循环 `a → b → c → a`；用 `LEDR2` 表示选中了 `c`。
2. 不再把 `c` 固定为 0。`func_eval_poly` 已经实现了 `D2`/`D3`（§5.2）。
3. 调整缩放（`c · 2⁻²⁶`：`c = 1` 在 `t = 600` 时约为 3.2 px）。

### Sine（独立的 evaluator，遵守同一约定）
- `func_eval_sin`：`y = amp · sin(θ)`，每步 `θ ← θ + ω`（phase accumulator），256 项的 sine ROM（`.mif`，Q1.15）乘以 `amp`（一个 DSP multiplier），输出 `y_int`，时序约定与 §6.1 相同。
- 在 `coef_entry` 中加入 `ftype`（polynomial / sine，比如用 `F` 键切换），在 top level 对 `y_int` 加一个 2:1 mux。**Walker 不用改。**

---

## 11. 风险与未决事项

| 风险 / 未决事项 | 应对 | 负责人 |
|---|---|---|
| ~~2026 版 `vga_adapter` 不支持 320×240 × 9-bit~~ | **已关闭（2026-11-11）：已确认支持** | Tony |
| 640×480 的背景 `.mif` | 已生成全 0 的 `quartus/black_640_9.mif` | Tony |
| 640×480 的 frame buffer 约占 68% 的 M10K；开始画面的墨水 ROM 再加 307,200 bit（约 38 个 M10K）；两份 sprite ROM（`scene_drawer`、`win_screen`）各约 3 个 | 还没在 Quartus 里编译确认；如果放不下，先让 `win_screen` 和 `scene_drawer` 共用一份 sprite ROM（两者不会同时扫屏），再把墨水 ROM 改成只存有字的行，再不行退回 320×240（`git` 里有改动前的版本） | 两人 |
| 圆形碰撞检测用了乘法（两个 `obstacle_map` 各 6 个平方，`obstacle_gen` 6 个） | 还没在 Quartus 里确认 timing。最长的组合路径是：坐标寄存器 → 减法 → 平方 → 加法 → 比较 → `colour` / `wall`，预计在 20 ns 以内；如果不过，把 `wall` 打一拍 | Will |
| 演示当天键盘不可靠 | Debug mode（SW + KEY）可以完全替代 | Tony |
| 集成太晚 | 每周 build-up；milestone 版本打 tag | 两人 |
| 截止前 lab 里的板子不够用 | VGA 相关工作用 DESim | 两人 |
| 游戏平衡（太难瞄或太容易） | 缩放常量集中在一处；用 golden model 调整 | Will |
| `m1_ctrl` 的负责人还没定 | 团队商量；建议 Will（§8） | 两人 |
| 很多发未命中后，屏幕上的曲线会比较乱（D11） | 每次命中都会重画清屏；如果演示时觉得太乱，可以改成每 N 发清一次 | Will |

`vga_adapter` 支持 320×240、9-bit 颜色已经确认（2026-11-11）；2026-11-25 改为 640×480，还没有上板确认。DESim 上是否也能以这个设置运行还没有记录；如果已经试过，可以删掉这一句。

需要和 TA 确认的事项：只用 HEX 显示信息（决定 D8，相对 proposal 的改动）是否可以；M1 用 SW 系数加 `m1_ctrl` 演示是否可以接受。

---

## 12. 引用与 AI policy

- `vga_adapter` 及其 demo：课程提供的 VGA Adapter 包（Prof. Brown，ECE241）。在文件开头注明出处，并列出所做的修改。
- `PS2_Controller`：课程页面上的 DE1-SoC IP cores（最初来自 Altera University Program）。同样注明出处。
- 这份 manual 在 AI 助手（Claude）的协助下起草，并经过团队审阅。按照课程的 AI policy，**项目中所有 Verilog 都由我们自己编写**，每个人都必须能向 TA 解释自己 module 的每一行代码。

---

## 附录 A PS2 scan code

Set 2 make code：

| 按键 | Make | 按键 | Make |
|---|---|---|---|
| `0` | `45` | `5` | `2E` |
| `1` | `16` | `6` | `36` |
| `2` | `1E` | `7` | `3D` |
| `3` | `26` | `8` | `3E` |
| `4` | `25` | `9` | `46` |
| `-` | `4E` | Backspace | `66` |
| Tab | `0D` | Enter | `5A` |
| Break prefix | `F0` | Extended prefix | `E0` |

小键盘的 Enter 是 `E0 5A`，`coef_entry` 可以把它也当作 Enter。

## 附录 B Python golden model

用它生成 testbench 的期望值，以及调整游戏平衡。它和 §5、§6.2 的行为逐 bit 一致（Python 整数；`>>` 和 Verilog 的 `>>>` 一样向下取整）。

```python
FRAC, W, H, PR = 26, 640, 480, 8
OBS = [(240, 320, 50), (390, 140, 45), (480, 380, 40)]   # (cx, cy, r)，OBS_DEFAULT

def wall(x, y):
    return any((x - cx) ** 2 + (y - cy) ** 2 <= r * (r + 1) for cx, cy, r in OBS)

def shoot(a, b, c, x0, y0, tx, ty, dirn, fill=True):
    """返回 (result, pixels_plotted)，result 为 'off'、'wall' 或 'hit'。
    fill=False 对应 M1 的 walker（不补线，每列只检查 (sx, ny)）。"""
    A, B, C = a << 9, b << 19, c
    Y, D1, D2, D3 = 0, C + A + B, 6 * C + 2 * A, 6 * C
    sx, cy, n = x0, y0, 0
    while True:
        sx += -1 if dirn else 1                       # WAIT_TICK
        Y, D1, D2 = Y + D1, D1 + D2, D2 + D3
        ny = y0 - (Y >> FRAC)                         # CALC（ny 是 wire）
        if not 0 <= sx < W:
            return 'off', n
        if fill:
            step = 1 if ny > cy else -1
            rows = [cy] if ny == cy else range(cy + step, ny + step, step)
        else:
            rows = [ny]
        for fy in rows:                               # FILL（M1：只查一个点）
            if not 0 <= fy < H:      return 'off', n
            if wall(sx, fy):         return 'wall', n
            if abs(sx - tx) <= PR and abs(fy - ty) <= PR:
                return 'hit', n
            if abs(sx - x0) > PR:                     # 自己方块内不画（D12）
                n += 1
        cy = ny

print(shoot(0, 0, 0, 32, 300, 607, 300, 0))   # ('wall', 153)：在 y = 300 碰到圆 0 的弧（x = 194）
```

命中示例（P1 在 (32, y1) → P2 在 (607, y2)，地图 = `OBS_DEFAULT`）：

| y1 | y2 | a | b | 结果 | pixel 数（fill，M2） | pixel 数（nofill，M1） |
|---|---|---|---|---|---|---|
| 300 | 300 | −162 | 91 | hit | 558 | 558 |
| 300 | 300 | −425 | 241 | hit，高抛越过圆 1 | 677 | 567 |
| 160 | 360 | −114 | 20 | hit | 558 | 558 |
| 340 | 120 | −282 | 209 | hit | 607 | 565 |
| 120 | 120 | −111 | 63 | hit | 558 | 558 |
| 120 | 120 | 153 | −88 | hit，先下沉再向上弯回 | 569 | 569 |

pixel 数已经扣掉自己方块内不画的 8 列（D12）。第一行的 `a` 在 320×240 时是 −161，改成 640×480 后换成了 −162（取整差 1 px 会擦到当时矩形障碍物的角）。改成圆形障碍物以后，这 6 组在默认地图上仍然全部命中。补线只在陡的地方多画点，所以两列只在曲线较陡的射击上不同。

随机地图下能不能打中（2026-11-25，圆形障碍物；地图按 §4.5 的规则随机，双方位置和射击方向也随机；只在“终点落在目标附近”的系数附近搜索）：
- Debug mode（步长 4，§6.7）：300 组里**每组都能打中**，能命中的 `(a, b)` 最少 59 组，中位数 155 组。
- 键盘输入（步长 1）：60 组里能命中的 `(a, b)` 最少 1365 组，中位数约 2600 组。

所以“不检查直线、纯随机”的地图不会出现打不中的局面。

补线与否对结果的影响（随机地图上随机 2 万发，双方位置和系数都随机）：20 发结果不同，全部是补线时撞到圆、不补线时从圆的薄边缘穿过去然后出界（都算 miss），没有一发影响是否命中。

这个 model 也做成了命令行工具 `tools/golden.py`，可以直接生成 testbench 的期望值：

```bash
python3 tools/golden.py eval -a -100 -b 300 -n 300 -o sim/expected/eval_a-100_b300.hex
python3 tools/golden.py shoot -a -162 -b 91 --y1 300 --y2 300 --nofill
python3 tools/golden.py shoot -a 0 -b 0 --y1 240 --obs 250,240,50/400,400,40/480,150,30   # 换一张地图
```

---

## 修订记录

| 版本 | 日期 | 改动 |
|---|---|---|
| 0.1 | 2026-11-06 | 初版（英文） |
| 0.2 | 2026-11-09 | 改为中文描述，术语保持英文 |
| 0.3 | 2026-11-11 | 根据审阅修改：`mux_sel` 改为按 state 译码的电平，`scene_drawer` 在 `start` 时锁存 `mode`，新增 `S_WAIT_OVER`（§6.11）；`eval_init`/`eval_step` 规定为组合输出，`ny` 改为 wire（§4.1、§6.2）；补充 signed 运算规则，`y_int = Y[39:24]`，`m` 用 14 bit（§4.1、§5.2、§6.7）；`ps2_decoder` 的 `BREAK` 一律回到 `NORMAL`（§6.6）；新增 D11 未命中曲线留在屏幕上、D12 自己方块内不画；`FILL` 改在双人循环之后做（D9、§8）；新增 M1 临时控制 `m1_ctrl`（§8）；golden model 加 `fill` 开关，附录 B 数字按 D12 重算 |
| 0.3.1 | 2026-11-11 | 确认 `vga_adapter` 支持 320×240、9-bit colour，关闭 §11 对应风险（D3、§7、§11） |
| 0.3.2 | 2026-11-11 | 颜色改为“夜空”配色（§1、§4.3） |
| 0.4 | 2026-11-25 | 分辨率改为 640×480：坐标位宽 x `[9:0]`、y `[8:0]`；所有几何常量 ×2（`PR = 8`）；LFSR 取 8 bit；`RATE_N = 125,000`；evaluator 改为 Q15.26，曲线形状不变；附录 B 重算（D3–D5、D9、D12、§4、§5、§6、§7、§9–§11、附录 B） |
| 0.5 | 2026-11-25 | 障碍物改为 3 个随机圆形：每局开始时由新 module `obstacle_gen` 生成（半径 30–60，整个圆在 x 100–539，互不重叠且间隔 ≥ 10 px）；`obstacle_map` 改为判断是否在圆内；`scene_drawer`、`curve_walker` 增加 `obs` 输入；附录 B 改用默认地图重算（§1、D6、D7、D9、§3、§4.5、§6.2、§6.3、§6.8、§6.11、§6.12、§9、§11、附录 B） |
| 0.6 | 2026-12-01 | 新增开始画面：`title_screen`（形状层 + 1-bit 墨水 ROM）、`game_ctrl` 新增 `S_TITLE_DRAW` / `S_TITLE_WAIT` / `S_TITLE`，PRESS ENTER 每 0.5 秒闪烁，Enter 或 `KEY3` 开始；`pixel_mux` 增加 `title_sel`；新增 `C_CREAM`、`BLINK_CYCLES`；第一局的地图和位置因此也是随机的（§1、§3、§4.3、§6.10、§6.11、§6.13、§7、§9、§11） |
| 0.7 | 2026-12-01 | 玩家换成 33×33 的 sprite（P1 Pikachu、P2 Gengar）后，命中判定改为 sprite 上不透明的 pixel：`PR = 16`，新增 `sprite_mask`（由 `tools/build_sprite_mask.py` 生成）；自己的 33×33 框里不画曲线；P1 曲线改为黄色、P2 改为紫色；新增 `turn_label`（左上角显示当前射击者），`game_ctrl` 新增 `S_LABEL` / `S_WAIT_LABEL`，`pixel_mux` 增加 `label_sel` 并且不让曲线画进标签框（§1、D12、§3、§4.3、§4.4、§5.3、§6.2、§6.8、§6.10、§6.11、§6.14、§9） |
| 0.8 | 2026-12-01 | 胜利画面改为新 module `win_screen`：获胜者的 sprite 放大 8 倍放在亮色圆上，标题 “PIKACHU WINS!” / “GENGAR WINS!”，下方 PRESS ENTER TO RESTART；`game_ctrl` 去掉 `mode` 输出，新增 `win_sel` / `start_win` / `win_done`，`S_OVER` 上按 Enter 或 `KEY3` 重新开始（比分清零，P1 先手）；`pixel_mux` 增加 `win_sel`；新增 `tools/font5x7.py`（§1、§3、§4.3、§6.8、§6.10、§6.11、§6.14、§6.15、§9） |
