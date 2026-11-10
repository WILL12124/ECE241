# Graph War — Project Design Manual

ECE241 Final Project · Team：**Tony Zuo**（display & input）· **William Li**（math & game logic）
Version 0.2 · 2026-11-09 · 状态：M1 的设计已冻结，未决事项见 §11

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

---

## 1. 游戏概述

两名玩家站在 320×240 屏幕的两侧，中间有固定的障碍物，双方轮流行动。轮到你时，输入两个系数 `a` 和 `b`，按 **Enter**，FPGA 就会画出函数

```
y(t) = a'·t² + b'·t        （a'、b' 是 a、b 经过固定缩放后的值，见 §5）
```

的图像。曲线从你的位置出发，每次向对手方向前进一列（`t` = 已经前进的列数）。这一发：

- **命中（hit）**：曲线碰到对手的 9×9 方块 → 射击者得 1 分，双方的高度重新随机；
- **未命中（miss）**：曲线撞到障碍物，或者离开屏幕。

曲线在屏幕上停留 1 秒，然后轮到另一名玩家。**先命中 3 次的玩家获胜。**

### 操作方式

| 输入 | 作用 |
|---|---|
| `0`–`9` | 在当前选中的系数后追加一位数字（绝对值最大 999） |
| `-` | 切换当前系数的正负号 |
| `Backspace` | 把当前系数清零 |
| `Tab` | 切换选中的系数（`a` ↔ `b`） |
| `Enter` | 发射 |
| `KEY0` | 重置整个游戏 |
| `SW9` = 1 | **Debug input mode**（不需要键盘，见 §6.7） |

每个玩家的 `a`、`b` 会保留到下一回合，所以可以在上一发的基础上微调，不用重新输入。

### 玩家能看到什么

- **VGA**：黑色背景；P1 = 蓝色方块（左侧），P2 = 红色方块（右侧）；灰色障碍物；P1 的曲线为青色，P2 的为黄色。游戏结束时，整个屏幕填满获胜者的颜色。
- **HEX5 / HEX4**：P1 比分 / P2 比分。
- **HEX3..HEX0**：当前玩家选中的系数，显示正负号和 3 位十进制数字（例如 `- 1 2 5`）。
- **LEDR**：轮到谁、选中了哪个系数、命中闪烁（§6.9）。

---

## 2. 设计决定

| # | 项目 | 选择 | 理由 |
|---|---|---|---|
| D1 | 函数形式 | 目前是 `y = a'·t² + b'·t`；datapath 按 `+ c'·t³` 设计 | Forward difference 只需要 adder。多一个三阶差分寄存器几乎没有成本，以后加 cubic 只是小改动（§10） |
| D2 | Evaluator 接口 | Evaluator 和 curve walker 是**两个独立的 module**，通过 `init/step/y_int` 约定连接 | 以后的 `func_eval_sin` 可以直接替换进来，不用改 walker（§10） |
| D3 | 分辨率 | **320×240，9-bit colour**（每个通道 3 bit） | 曲线更细腻；frame buffer = 76,800 × 9 = 691 Kbit，约占片上 M10K 的 17% |
| D4 | 系数范围 | 有符号十进制 **−999…+999**（11-bit two's complement） | 3 位数字足够精细地瞄准（在远端每改 1 单位约移动 1–2 px，§5.3） |
| D5 | Fixed point | 40-bit signed，**24 位小数**（Q15.24） | t²、t 以及（以后的）t³ 项共用一种格式；曲线在屏幕上时不会溢出 |
| D6 | 障碍物 | 3 个固定矩形，用组合逻辑 `obstacle_map` 实现 | 简单，测试结果确定；ROM 地图作为 stretch goal |
| D7 | 胜负规则 | 先命中 3 次获胜；每次命中后用 LFSR 重新随机位置 | 演示时一局不会太长 |
| D8 | 信息显示 | 只用 HEX + LEDR（VGA 上不显示文字） | 省掉 font ROM，不放在关键路径上。**这一点改动了 proposal 第 12 周的“在 VGA 上画系数”**：Tony 第 12 周的任务改为胜利画面填色 + BCD 显示（§8） |
| D9 | 陡峭曲线的断点 | Walker 在相邻两点之间纵向补线，并对每个补出来的 pixel 做碰撞检测 | 不补的话，陡峭的曲线可能直接跳过障碍物或目标。M1 只画点也可以 |
| D10 | 备用输入 | Debug mode：系数来自 `SW[7:0]`，用 `KEY3` 发射 | M1 在接好键盘之前就能运行；演示当天键盘出问题也能救场 |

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
    OM["obstacle_map (Will)"] -.->|wall| CW
    OM -.->|wall| SD
    SD -->|x, y, colour, plot| MX["pixel_mux<br/>(Tony)"]
    CW -->|x, y, plot| MX
    GC -->|mux_sel, player| MX
    MX --> VGA["vga_adapter<br/>(course IP)"] --> MON["VGA monitor"]
    GC -->|scores, player, flags| ST["status_display<br/>(Tony)"]
    CE -->|selected coef, field| ST
    ST --> HEX["HEX5..0, LEDR"]
```

**一个回合的数据流：** `game_ctrl` 让 `scene_drawer` 重画场景（同时擦掉旧曲线）→ 启用 `coef_entry` → 收到 `fire` 后启动 `curve_walker` → walker 每个 `tick` 让 `func_eval_poly` 前进一步，换算成屏幕 y，补线并逐 pixel 做碰撞检测，再经 `pixel_mux` 送到 VGA → 回报 `done` + `result` → `game_ctrl` 更新比分并交换回合。

**任何时刻只有一个模块在写 VGA。** `mux_sel` 由 `game_ctrl` 控制，scene drawer 和 walker 不会同时运行。

---

## 4. 全局约定与编码

### 4.1 Clock、reset、handshake
- 只有一个 clock：`CLOCK_50`（50 MHz）。所有寄存器都在 `posedge clk` 更新。不使用其他 clock，不做 clock gating。
- Reset：`resetn` = `KEY[0]`，在 top level 经过 **2-flop synchroniser**；每个 module 内都是**同步、active-low** reset。
- **Pulse** = 恰好拉高 1 个 cycle（`start_*`、`done`、`fire`、`tick`、`key_ev`、`eval_init`、`eval_step`）。
- Handshake：master 发出 `start` pulse；slave 执行，之后发出 `done` pulse。结果输出从 `done` 起保持有效，直到下一次 `start`。
- 按键（`KEY1..3`）是 active-low。每个按键先 synchronise，再做 edge detect，变成按下时 1 个 cycle 的 pulse。

### 4.2 屏幕坐标
| Signal | 位宽 | 范围 | 说明 |
|---|---|---|---|
| `x` | `[8:0]` | 0…319 | 原点在左上角 |
| `y` | `[7:0]` | 0…239 | **屏幕 y 向下增大**；数学上的 y 向上增大 |
| 内部 signed x/y | `[10:0]` signed | −1024…1023 | 需要检测越界的地方使用 |

### 4.3 颜色 — `colour[8:0] = {R[2:0], G[2:0], B[2:0]}`
| 名称 | 值 | 用途 |
|---|---|---|
| `C_BG` | `9'b000_000_000` | 背景 |
| `C_P1` | `9'b000_000_111` | P1 方块（蓝） |
| `C_P2` | `9'b111_000_000` | P2 方块（红） |
| `C_OBS` | `9'b100_100_100` | 障碍物（灰） |
| `C_CURVE1` | `9'b000_111_111` | P1 曲线（青） |
| `C_CURVE2` | `9'b111_111_000` | P2 曲线（黄） |

把这些颜色和下面的几何常量放进共用的 `params.vh`，所有文件都 `` `include `` 它。同一个常量绝不在两处硬编码。

### 4.4 几何参数
| 常量 | 值 |
|---|---|
| `P1X` / `P2X` | 16 / 303（方块中心） |
| 玩家方块 | 9×9，中心 ± 4（`PR = 4`） |
| 玩家 y 范围 | 50…177（`50 + lfsr[6:0]`） |
| 命中判定 | `|px − tx| ≤ 4 && |py − ty| ≤ 4` |

### 4.5 障碍物（half-open 区间 `[x0, x1) × [y0, y1)`）
| # | x | y |
|---|---|---|
| O1 | 100…139 | 120…199 |
| O2 | 180…209 | 40…99 |
| O3 | 230…259 | 150…239 |

玩家所在的列（x 12…20 和 299…307）不会和任何障碍物重叠，所以随机出来的高度总是合法的。

### 4.6 系数
- 存储方式：在 `coef_entry` 内部用 sign + magnitude 存储（`neg`，`mag[9:0]`，0…999）。对外输出为 11-bit two's complement 的 `a`、`b`、`c`。
- `c` 在各处都已经连线，但在加入 cubic 扩展（§10）之前**固定为 0**。

---

## 5. 曲线数学

### 5.1 缩放（系数 → 每列的单位，Q15.24）
| 项 | 实际值 | 寄存器值（×2²⁴） | 含义 |
|---|---|---|---|
| `A` | `a · 2⁻¹⁶` px/col² | `a <<< 8` | `a = −100` → 屏幕上一条平缓、开口向下的弧线 |
| `B` | `b · 2⁻⁷` px/col | `b <<< 17` | `b = 128` → 斜率 1（45°）；最大约 7.8 |
| `C` | `c · 2⁻²⁴` px/col³ | `c` | 保留（cubic） |

`<<<` 作用在 sign-extend 后的 40-bit 值上。11-bit 系数要**先** sign-extend 到 40 bit，**再**移位。

### 5.2 Forward difference（不用乘法器）
对 `y(t) = C t³ + A t² + B t`，`y(0) = 0`：

| 寄存器 | 初值（`eval_init` 时） | 每次 `eval_step` 的更新 |
|---|---|---|
| `Y` | 0 | `Y ← Y + D1` |
| `D1` | `C + A + B` | `D1 ← D1 + D2` |
| `D2` | `6C + 2A` | `D2 ← D2 + D3` |
| `D3` | `6C` | 常数 |

三个更新在**同一个 clock edge** 发生，用的都是*旧值*（non-blocking assignment）。走了 `k` 步之后，`Y = y(k)`，在 fixed point 下是精确的。`C = 0` 时就退化为二次函数（`D3 = 0`）。`6C = (C<<2) + (C<<1)`。

整数部分：`y_int = Y >>> 24`（arithmetic shift，即向下取整）。屏幕行：`ny = y0 − y_int`。

### 5.3 为什么这样缩放
- 在远端（`t ≈ 287`），`a` 每改 1，终点移动约 1.3 px；`b` 每改 1，终点移动约 2.2 px。目标方块是 9 px，所以瞄准足够精细，又不会太繁琐。
- `Y` 不会溢出：一旦 `|y_int| > 240`，walker 就停止，所以 `|Y| < 2³³`，远在 40 bit 以内。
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
| `y_int` | out | 16 signed | `Y >>> 24`；在 `eval_init`/`eval_step` 的**下一个 cycle** 有效 |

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
| `x0`, `y0` | in | 9, 8 | 射击者中心 |
| `tx`, `ty` | in | 9, 8 | 目标中心 |
| `eval_init`, `eval_step` | out | 1 | 送给 evaluator |
| `y_int` | in | 16 signed | 来自 evaluator |
| `px`, `py` | out | 9, 8 | 要画的 pixel |
| `plot` | out | 1 | 本 cycle 画 `(px, py)` |
| `done` | out | 1 | 这一发结束时的 pulse |
| `result` | out | 2 | `2'b00` 出界，`2'b01` 撞墙，`2'b10` 命中；从 `done` 起有效 |

内部寄存器：`sx`（11-bit signed 列号）、`cy`（上一次画到的行，signed）、`ny`（这一列的目标行）、`fy`（正在补的行）、`step`（±1）。内部自己例化一个 `obstacle_map`。

| State | 动作 | 下一状态 |
|---|---|---|
| `IDLE` | 等待 | `start` → `INIT` |
| `INIT` | `eval_init=1`；`sx←x0`；`cy←y0` | `WAIT_TICK` |
| `WAIT_TICK` | 收到 `tick` 时：`eval_step=1`；`sx←sx±1` | `CALC` |
| `CALC` | `ny = y0 − y_int`；若 `sx` 不在 0…319 → result=出界；否则 `fy ← (ny==cy) ? cy : cy+step`（`step = sign(ny−cy)`） | `DONE` 或 `FILL` |
| `FILL` | **按以下顺序**检查 pixel `(sx, fy)`：出界 → `DONE`；撞墙 → `DONE`；命中 → `DONE`；否则 `plot=1`。若 `fy==ny`：`cy←ny` → `WAIT_TICK`；否则 `fy←fy+step`（停留在 `FILL`） | |
| `DONE` | `done=1` | `IDLE` |

说明：
- 需要 `CALC` 这个 state，是因为 `y_int` 是寄存器输出，在 `eval_step` 之后一个 cycle 才有效。
- `FILL` 每个 clock 处理一个 pixel。即使一次跳 240 px，也只需要 240 个 cycle（4.8 µs），远小于一个 tick。
- **M1 可以简化：** 不补线（只检查并画 `(sx, ny)`），M2 再加入 `FILL`。
- 第一列是 `x0 ± 1`，所以曲线不会“命中”射击者自己。

### 6.3 `obstacle_map` [Will] — comb.
| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `x`, `y` | in | 9, 8 | |
| `wall` | out | 1 | `(x, y)` 在 O1、O2 或 O3 内时为 1（§4.5） |

共两个实例：`scene_drawer` 和 `curve_walker` 里各一个。

### 6.4 `rate_div` [Will]
参数 `N`（默认 250,000 → 每秒 200 列，约 1.5 秒横穿屏幕）。输出 `tick` 每 `N` 个 cycle 发一次 pulse。仿真时用 `N = 4`。

### 6.5 `position_gen` [Will]
- 16-bit Fibonacci LFSR（taps 16, 14, 13, 11；seed `16'hACE1`），**每个 cycle 都在运行**，`pos_load` 出现的时间取决于玩家操作，所以能得到随机性。
- 收到 `pos_load` pulse 时：`p1y ← 50 + lfsr[6:0]`，`p2y ← 50 + lfsr[14:8]`。
- Reset 时：`p1y = p2y = 120`。
- 输出 `p1y`、`p2y`（8-bit）。`P1X`/`P2X` 是 `params.vh` 中的常量。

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
| `BREAK` | `k` | 若 `k == held`：`held←0`；`ext←0` → `NORMAL` |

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
| 数字 `d` | `m = mag·10 + d`（`mag·10 = (mag<<3)+(mag<<1)`）；只有 `m ≤ 999` 时才写入 |
| `-` | `neg ← ~neg` |
| Backspace | `mag ← 0`，`neg ← 0` |
| Tab | `field ← field ^ 1` |
| Enter | `fire = 1` |

**Debug mode（`SW9 = 1`）：** 忽略键盘。`KEY1` → `a ← 4 · sign-extend(SW[7:0])`，`KEY2` → `b ← 4 · sign-extend(SW[7:0])`，`KEY3` → `fire`。范围是 −512…508，步长 4，足以打出大部分能命中的射击（附录 B）。×4 就是 `<<< 2`。

在 `enable` 的上升沿（每个回合开始时），`field` 复位为 `a`。

### 6.8 `scene_drawer` [Tony]
用 raster scan 重画整个屏幕：76,800 个 pixel，每 cycle 一个（约 1.54 ms）。

| Port | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `start` | in | 1 | pulse |
| `mode` | in | 2 | 0 = 普通场景，1 = 全屏填 `C_P1`（P1 获胜），2 = 全屏填 `C_P2`（P2 获胜） |
| `p1y`, `p2y` | in | 8 | |
| `x`, `y`, `colour`, `plot` | out | 9, 8, 9, 1 | `plot = busy` |
| `done` | out | 1 | 画完最后一个 pixel 后的 pulse |

颜色优先级（由当前 `x, y` 组合逻辑得出）：P1 方块 → P2 方块 → 障碍物 → 背景。
计数方式：`x` 从 0 数到 319，回绕时 `y+1`；画完 `(319, 239)` 后结束。

### 6.9 `status_display` [Tony] — comb. + 少量寄存器
| 输出 | 内容 |
|---|---|
| `HEX5` | P1 比分（0–3） |
| `HEX4` | P2 比分（0–3） |
| `HEX3` | `sel_neg` 时显示 `-`，否则不亮 |
| `HEX2..0` | `sel_mag` 的十进制值，用 **binary→BCD（double dabble）**，10-bit → 3 位数字 |
| `LEDR9` / `LEDR8` | 轮到 P1 / P2 |
| `LEDR1..0` | 选中字段 one-hot（`01` = a，`10` = b） |
| `LEDR7` | 上一发命中时，在 1 秒的展示期间亮起 |
| 游戏结束 | `HEX3..0` 显示 `P  1` / `P  2`；所有 `LEDR` 以 2 Hz 闪烁 |

### 6.10 `pixel_mux` [Tony] — comb.
`mux_sel = 0` → 输出 `scene_drawer` 的信号。`mux_sel = 1` → 输出 walker 的 `px, py, plot`，颜色为 `player ? C_CURVE2 : C_CURVE1`。

### 6.11 `game_ctrl` [Will]
| State | 输出 / 动作 | 下一状态 |
|---|---|---|
| `S_NEW_ROUND` | `pos_load=1` | `S_DRAW` |
| `S_DRAW` | `start_draw=1`，`mode=0`，`mux_sel=0` | `S_WAIT_DRAW` |
| `S_WAIT_DRAW` | | `draw_done` → `S_INPUT` |
| `S_INPUT` | `input_en=1` | `fire` → `S_SHOOT` |
| `S_SHOOT` | `start_shot=1`，`mux_sel=1` | `S_WAIT_SHOT` |
| `S_WAIT_SHOT` | 收到 `shot_done` 时：锁存 `last_hit = (result==hit)`；命中则 `score[player]++` | `S_SHOW` |
| `S_SHOW` | 等待 1 秒（50,000,000 个 cycle；可作为参数） | 命中且比分 = 3 → `S_OVER_DRAW`；命中 → 交换玩家，`S_NEW_ROUND`；未命中 → 交换玩家，`S_DRAW` |
| `S_OVER_DRAW` | `start_draw=1`，`mode = 1 + winner`，`mux_sel=0` | `S_OVER` |
| `S_OVER` | `game_over=1` | 保持，直到 reset |

Reset → `S_NEW_ROUND`，`player = P1`，比分清零。
输出：`player`、`score1`、`score2`、`mux_sel`、`mode`、`input_en`、`start_draw`、`start_shot`、`pos_load`、`last_hit`、`game_over`。
`dir = player`；walker 的 `x0/y0 = player ? (P2X, p2y) : (P1X, p1y)`；`tx/ty` 取另一方。

---

## 7. Top-level 引脚分配

`graph_war_top` 例化上面所有 module，以及 `vga_adapter` 和 `PS2_Controller`。引脚分配使用 lab 里的 DE1-SoC 文件（`DE1_SoC.qsf`）。

| Pin | 用途 |
|---|---|
| `CLOCK_50` | 系统 clock |
| `KEY[0]` | reset（active-low） |
| `KEY[1..3]` | debug：载入 a / 载入 b / 发射 |
| `SW[9]` | 开启 debug mode；`SW[7:0]` 为 debug 输入值 |
| `PS2_CLK`, `PS2_DAT` | 键盘（inout） |
| `HEX5..HEX0`, `LEDR[9:0]` | 见 §6.9 |
| `VGA_R/G/B[7:0]`, `VGA_HS`, `VGA_VS`, `VGA_BLANK_N`, `VGA_SYNC_N`, `VGA_CLK` | `vga_adapter` |

`vga_adapter` 参数：`RESOLUTION = "320x240"`，`MONOCHROME = "FALSE"`，`BITS_PER_COLOUR_CHANNEL = 3`，`BACKGROUND_IMAGE` = 一个全黑的 320×240 `.mif`。**这些名称要对照 2026 版 adapter 文档确认（§11）。**

---

## 8. 进度、milestone 与分工

周数按课程日历（第 8 周 = 11 月 2 日那一周）。每个 milestone 的 PDF 要在我们 lab **之前**交到 Quercus，内容包括每个人完成的工作、要演示的代码及其说明，以及 **ModelSim 波形**。

| 周 | Tony Zuo — display & input | William Li — math & game logic |
|---|---|---|
| **8**（11/2） | 在 DESim 里以 320×240 跑 VGA demo；确认 adapter 的 port 和参数；建立 `params.vh` | 跑 PS/2 demo；Python golden model（附录 B） |
| **9**（11/9） | `scene_drawer` + `pixel_mux` + testbench；场景在板上显示 | `func_eval_poly` + `curve_walker`（不补线）+ `obstacle_map` + `rate_div` + 各自的 testbench |
| **10 — M1**（11/16） | **Board：** 画出场景；集成 walker，让 P1 的曲线用 **debug mode 的 SW 系数**动画显示，并在障碍物或屏幕边缘停下。**Sim：** `scene_drawer`，开始做 `ps2_decoder` | **Sim：** evaluator 与 golden model 对比；walker 的出界、撞墙、命中三种情况；`obstacle_map` |
| **11 — M2**（11/23） | `ps2_decoder` + `coef_entry`（键盘 + debug）、带 BCD 的 `status_display`。**Board：** 打字时 HEX 跟着显示。**Sim：** decoder（make/break/E0/repeat）、系数编辑、BCD | `game_ctrl`、`position_gen`、P2 向左发射、`FILL` 补线、计分。**Board：** 完整的双人循环。**Sim：** `game_ctrl` 完整一回合、walker 补线 |
| **12 — Final**（11/30） | 胜利画面的填色模式、LEDR 效果、slides、照片 | 集成、debug、调整 `N` 和缩放；备用视频 |
| stretch | — | cubic 的 `c` 字段（§10），然后是 sine evaluator |

集成方式是 **build-up**：每周的板上演示都是上一周的版本再加新 module。每个 milestone 打一个 git tag（`m1`、`m2`）作为退路。

**工作量平衡检查（每人 ≥ 1.5 个 lab）：** Tony：scene raster + mux + PS/2 decoder FSM + 系数编辑器 + BCD/HEX 显示。Will：fixed-point evaluator + 带补线和碰撞检测的 walker FSM + game FSM + LFSR/rate divider。两人共同负责：top level 和集成。

---

## 9. Verification plan

每个 module 都有自己的 testbench（`tb_<module>.v`），在 ModelSim 中运行。计时很长的 module 用小参数仿真（`rate_div N=4`，`SHOW_CYCLES=10`）。

| Module | Test case（必须通过） |
|---|---|
| `func_eval_poly` | `a=b=0` → `y_int` 始终为 0；`b=128, a=0` → `y_int = t`；`a=−100, b=300`，走 300 步 → 每个 `t` 都和 golden model 一致；负系数；运行中途 reset |
| `curve_walker` | 从 (16,150) 水平射击 → 画了 83 个 pixel 后在第 100 列 `wall`；陡峭射击 → 从顶部 `off-screen`；已知命中的系数组合（附录 B）→ `hit`；`dir=1` 的镜像情况；补线时：相邻两个画出的 pixel 之间纵向间隔不超过 1 px |
| `obstacle_map` | 每个矩形的角和边（内侧 / 外侧一个 pixel） |
| `scene_drawer` | `plot` 恰好 76,800 个 cycle；`done` 只出现一次；方块和障碍物边缘的颜色正确；mode 1/2 是纯色填充 |
| `ps2_decoder` | `1C` → 一个事件；`1C 1C 1C` → 只有一个事件；`F0 1C` → 没有事件，之后 `1C` → 一个事件；`E0 75` → `ext=1` |
| `coef_entry` | 输入 `1 2 5` → 125；`9 9 9 9` → 保持 999；`-` 切换符号；Backspace → 0；Tab 切换字段；P1、P2 的值互不影响；`enable=0` 时忽略按键；debug mode 能载入 `SW` |
| `status_display` | 0、9、10、99、100、999 的 BCD；符号位不亮 / 显示负号 |
| `game_ctrl` | 未命中 → 交换玩家并重画场景；命中 → 比分 +1，`pos_load`；第三次命中 → 以正确的获胜者 mode 进入 `S_OVER_DRAW` |

板上 / DESim 检查：VGA 场景和曲线先在 DESim（Windows）上验证；键盘只能在真实的板子上测。

---

## 10. 扩展计划 cubic 与 sine

### Cubic 项（小改动）
1. `coef_entry`：每个玩家增加一组 `c` 的 `{neg, mag}`；`Tab` 循环 `a → b → c → a`；用 `LEDR2` 表示选中了 `c`。
2. 不再把 `c` 固定为 0。`func_eval_poly` 已经实现了 `D2`/`D3`（§5.2）。
3. 调整缩放（`c · 2⁻²⁴`：`c = 1` 在 `t = 300` 时约为 1.6 px）。

### Sine（独立的 evaluator，遵守同一约定）
- `func_eval_sin`：`y = amp · sin(θ)`，每步 `θ ← θ + ω`（phase accumulator），256 项的 sine ROM（`.mif`，Q1.15）乘以 `amp`（一个 DSP multiplier），输出 `y_int`，时序约定与 §6.1 相同。
- 在 `coef_entry` 中加入 `ftype`（polynomial / sine，比如用 `F` 键切换），在 top level 对 `y_int` 加一个 2:1 mux。**Walker 不用改。**

---

## 11. 风险与未决事项

| 风险 / 未决事项 | 应对 | 负责人 |
|---|---|---|
| 2026 版 `vga_adapter` 的参数名或 port 名可能不同，或者不支持 320×240 × 9-bit | 第 8 周查看课程的 VGA Adapter 页面；如果不支持，退回 160×120（`params.vh` 里的几何常量减半，坐标位宽各减 1） | Tony |
| 320×240 的背景 `.mif` | 用脚本生成全 0 的 `.mif`，或者用 adapter 自带的默认文件 | Tony |
| 演示当天键盘不可靠 | Debug mode（SW + KEY）可以完全替代 | Tony |
| 集成太晚 | 每周 build-up；milestone 版本打 tag | 两人 |
| 截止前 lab 里的板子不够用 | VGA 相关工作用 DESim | 两人 |
| 游戏平衡（太难瞄或太容易） | 缩放常量集中在一处；用 golden model 调整 | Will |

需要和 TA 确认的事项：只用 HEX 显示信息（决定 D8，相对 proposal 的改动）是否可以；M1 用 debug mode 演示是否可以接受。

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
FRAC, W, H, PR = 24, 320, 240, 4
OBS = [(100, 140, 120, 200), (180, 210, 40, 100), (230, 260, 150, 240)]

def wall(x, y):
    return any(x0 <= x < x1 and y0 <= y < y1 for x0, x1, y0, y1 in OBS)

def shoot(a, b, c, x0, y0, tx, ty, dirn):
    """返回 (result, pixels_plotted)，result 为 'off'、'wall' 或 'hit'。"""
    A, B, C = a << 8, b << 17, c
    Y, D1, D2, D3 = 0, C + A + B, 6 * C + 2 * A, 6 * C
    sx, cy, n = x0, y0, 0
    while True:
        sx += -1 if dirn else 1                       # WAIT_TICK
        Y, D1, D2 = Y + D1, D1 + D2, D2 + D3
        ny = y0 - (Y >> FRAC)                         # CALC
        if not 0 <= sx < W:
            return 'off', n
        step = 1 if ny > cy else -1
        rows = [cy] if ny == cy else range(cy + step, ny + step, step)
        for fy in rows:                               # FILL
            if not 0 <= fy < H:      return 'off', n
            if wall(sx, fy):         return 'wall', n
            if abs(sx - tx) <= PR and abs(fy - ty) <= PR:
                return 'hit', n
            n += 1
        cy = ny

print(shoot(0, 0, 0, 16, 150, 303, 150, 0))   # ('wall', 83)
```

命中示例（P1 在 (16, y1) → P2 在 (303, y2)）：

| y1 | y2 | a | b | 结果（画出的 pixel 数） |
|---|---|---|---|---|
| 150 | 150 | −161 | 91 | hit（282） |
| 150 | 150 | −425 | 241 | hit（345），高抛越过 O2 |
| 80 | 180 | −114 | 20 | hit（282） |
| 170 | 60 | −282 | 209 | hit（309） |
| 60 | 60 | −111 | 63 | hit（282） |
| 60 | 60 | 153 | −88 | hit（288），先下沉再向上弯回 |

Model 给出的调参统计（只在“终点落在目标附近”的系数附近搜索）：试过的每组位置都至少有约 300–1000 组能命中的 `(a, b)`，`a` 大多在 −500…+300，`b` 在 −100…+300。即使用 debug mode 的 ×4 步长（§6.7），包括 y = 50 / 177 这样的极端位置在内，每组位置仍有 9–79 组可以打中。
