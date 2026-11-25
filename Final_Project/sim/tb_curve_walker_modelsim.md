# 用 ModelSim 跑 tb_curve_walker

这个 testbench 把 `curve_walker`、`func_eval_poly`、`rate_div`、`obstacle_map` 连在一起，测 5 种关键情况。障碍物用 testbench 里固定的测试地图 `OBS_TB`（圆 0 = (250,240) r=50，另外两个圆不挡路线）：

| Test | 情况 | 期望结果 |
|---|---|---|
| 1 | P1 在 (32,240) 水平射击 | 撞圆 0 最左边的 pixel（x = 200），`result = 01`（WALL），最后一个点 (199,240)，共 159 个点 |
| 2 | P2 在 (607,40) 向左射 P1 | `result = 10`（HIT），最后一个点 x = 41 |
| 3 | b = 64 的直线（斜率 0.5） | 每个点都在 y = 120 − (x−32)/2 上，从顶边出界，`result = 00`（OFF） |
| 4 | b = 999，很陡 | 点上下左右连续（补线正确），从顶边出界，`result = 00` |
| 5 | P1 在 (32,200) 水平射击 | 打在圆 0 的弧上（x = 220），`result = 01`，最后一个点 (219,200)，共 179 个点 |

> **注意（2026-11-25）：** 屏幕已经从 320×240 改成 640×480。上面的表是新值；下面“逐个测试看波形”里的时间戳和 `px`/`py` 数值还是 320×240、矩形障碍物（O1）时录的，坐标大约是现在的一半，时间也会不同，也没有 Test 5。看波形的方法不变，具体数值请以自己跑出来的波形为准。

每一发还会检查两点：射击者自己的列里不画点；`done` 只高 1 个 cycle。

用到的文件：

```
Final_Project/
├── src/params.vh  rate_div.v  obstacle_map.v  func_eval_poly.v  curve_walker.v
├── tb/tb_curve_walker.v
└── sim/tb_curve_walker.do      ← 一键脚本
```

---

## 方法 A：一键脚本（推荐）

### 第 1 步：打开 ModelSim

打开 ModelSim（Intel FPGA Starter Edition 或 Questa 都可以），窗口下方有 **Transcript**，后面的命令都输入在这里。

### 第 2 步：进入 `Final_Project` 目录

在 Transcript 输入下面的命令，路径换成你电脑上的实际位置。Windows 的路径也要用 `/`，有空格就加引号：

```tcl
cd C:/Users/你的用户名/ECE241/Final_Project
```

或者用菜单 **File → Change Directory…**，选择 `Final_Project` 文件夹。

确认一下当前目录对不对：

```tcl
pwd
ls
```

`ls` 的结果里应该能看到 `src`、`tb`、`sim` 三个文件夹。

> 一定要在 `Final_Project/` 这一层运行。脚本里的路径（`src/...`、`tb/...`）都是相对这个目录写的。

### 第 3 步：运行脚本

```tcl
do sim/tb_curve_walker.do
```

脚本会依次做这几件事：
1. 删掉旧的 `sim/work` 库，重新建一个
2. 编译 5 个 `.v` 文件
3. 开始仿真
4. 把关键信号加到 Wave 窗口
5. 跑到结束，并把波形缩放到整个窗口

### 第 4 步：看 Transcript 的结果

正确的话会看到：

```
# Test 1: horizontal shot into circle 0
# Test 2: P2 shoots left and hits P1
# Test 3: b=64 line, every point on y = 120 - (x-32)/2
# Test 4: steep b=999, curve is continuous
# Test 5: horizontal shot hits the side of circle 0
# PASS: all tests passed
# ** Note: $finish    : tb/tb_curve_walker.v(...)
```

如果有错误，会出现 `FAIL @时间: 原因` 这样的行，最后一行是 `FAILED: n error(s)`。

结束时 ModelSim 可能会弹窗问 "Are you sure you want to finish?"，选 **No**。选 No 会停在仿真里，还能继续看波形；选 Yes 会退出仿真。

### 第 5 步：看波形

具体每个 Test 怎么看，见下一节「四个测试的波形怎么看」。

---

## 四个测试的波形怎么看

### 先认识几个信号

Wave 窗口里的信号分成三组：

| 组 | 信号 | 看什么 |
|---|---|---|
| input | `clk` `resetn` `start` `tick` `dir` `b` | 每一发开始时 `start` 有一个 1 cycle 的脉冲，`b` 是这一发的系数 |
| walker ↔ evaluator | `ei` `es` `y_int` | `es`（eval_step）拉高后的**下一拍** `y_int` 才变 |
| walker | `state` `px` `py` `plot` `done` `result` | `plot = 1` 的那一拍，(`px`,`py`) 就是要画的点 |

`state` 的数字对应：0 IDLE，1 INIT，2 WAIT，3 CALC，4 FILL，5 DONE。

每一发开始时 `start` 有一个窄脉冲，结束时 `done` 有一个窄脉冲。四发的大致时间段：

| Test | 时间段 | 放大命令 |
|---|---|---|
| 1 | 0.13 – 6.87 µs | `wave zoom range 0ns 7000ns` |
| 2 | 6.91 – 29.59 µs | `wave zoom range 6900ns 29600ns` |
| 3 | 29.63 – 39.43 µs | `wave zoom range 29600ns 39500ns` |
| 4 | 39.47 – 43.2 µs | `wave zoom range 39400ns 43300ns` |

**每一列都是同一个节奏**。`tick` 每 4 个 cycle 来一次，所以每一列占 4 个 cycle，也就是 80 ns，`state` 按 `2 → 2 → 3 → 4` 循环：

```
state : 2   2   3   4   2   2   3   4 ...
tick  :     ‾           ‾
es    :     ‾           ‾        ← 和 tick 同一拍（组合输出）
y_int :         新值             ← es 的下一拍才变
plot  :             ‾            ← FILL 这一拍画点
```

时序对不对，主要看 **`es` 拉高的下一拍，`y_int` 才变成新值**。

### Test 1：水平射击撞 O1（看撞墙）

放大命令：`wave zoom range 0ns 7000ns`

- `b = 0`，`y_int` 一直是 0，`py` 一直是 120。
- `px` 从 21 开始，每 80 ns 加 1，`plot` 每 80 ns 一个脉冲。
- 刚开始 x=17~20 这几列 `plot` 没有拉高，因为这几列在射击者自己的列里，不画。
- 最后一个点是 `px = 99`。下一列 x=100 碰到 O1，这一拍 `plot` 不拉高，`state` 走 `4 → 5`，`done` 出一个脉冲，`result = 01`（WALL）。

### Test 2：P2 向左射 P1（看 dir 和命中）

放大命令：`wave zoom range 6900ns 29600ns`

- `dir = 1`，所以 `px` 是**递减**的，从 298 一直减到 21。这一发飞了整个屏幕，所以最长，大约 22 µs。
- `py` 一直是 20。
- 走到 x=20 时进入 P1 的方块（16±4），这一拍判定为命中，不画点，`done` 拉高，`result = 10`（HIT）。所以最后一个画出来的点是 `px = 21`。

### Test 3：b=64 直线（看时序，最关键）

放大命令：`wave zoom range 29600ns 30450ns`

下面是这一段的波形数据，每行是一拍：

| 时间 (ns) | state | es | y_int | dut/sx | dut/fy | plot |
|---|---|---|---|---|---|---|
| 29770 | 2 WAIT | **1** | 0 | 17 | 60 | 0 |
| 29790 | 3 CALC | 0 | **1** | 18 | 60 | 0 |
| 29810 | 4 FILL | 0 | 1 | 18 | **59** | 0 |
| … | | | | | | |
| 30030 | 3 CALC | 0 | 2 | 21 | 58 | 0 |
| 30050 | 4 FILL | 0 | 2 | 21 | 58 | **1** |
| 30130 | 4 FILL | 0 | 3 | 22 | 57 | **1** |

（`sx`、`fy` 是 walker 内部信号，想看的话：`add wave -radix decimal sim:/tb_curve_walker/dut/sx sim:/tb_curve_walker/dut/fy`）

要看三件事：

1. **`es` 拉高后的下一拍 `y_int` 才变**。29770 ns 时 `es=1`，29790 ns 时 `y_int` 才从 0 变成 1。
2. CALC 那一拍算出 `fy = y0 − y_int`：60 − 1 = 59。
3. 画出的点都在直线上：(21,58)、(22,57)、(23,57)、(24,56)……检查一下，例如 x=22 时 60 − (22−16)/2 = 57，对得上。
   - `y_int` 每 2 列加 1，所以 `py` 每 2 列减 1，看起来像台阶。
   - 如果 `eval_step` 晚了一拍，整条线会向右错开一列。比如 x=22 处会画 58，Transcript 里会报 "off by a column?"。

一直往后看：`py` 减到 0 以后再往上就出界了，`result = 00`（OFF）。

### Test 4：b=999 很陡（看补线）

放大命令：`wave zoom range 40500ns 40850ns`

这里和前三个测试明显不同：**`state` 会连续好几拍停在 4（FILL）**，这几拍 `plot` 一直是高的。

| 时间 (ns) | px | py |
|---|---|---|
| 40530 | 21 | 88 |
| 40550 | 21 | 87 |
| … | 21 | … |
| 40670 | 21 | 81 |
| *(WAIT/CALC 空几拍)* | | |
| 40770 | 22 | 80 |
| 40790 | 22 | 79 |

- 在同一列里，`px` 不变，`py` 每拍减 1，这是在补竖线。
- 换到下一列时，`py` 接着上一列往下走（81 → 80），没有断开。
- 曲线很陡，每列要补 8 个左右的点，所以这一发只走了十几列 `py` 就到 0 了。`result = 00`（OFF）。

如果没有补线，每列只会出现一个 `plot` 脉冲，`py` 每列跳 8 左右，Transcript 会报 "curve is not continuous"。

### 看波形的常用操作

- **放大或缩小**：工具栏的放大镜，或者在波形上滚鼠标滚轮；看完整波形用 `wave zoom full`。
- **改显示进制**：右键信号 → **Radix** → Decimal / Unsigned。
- **加光标看数值**：在波形上单击会放一根黄色光标，左边信号名旁边的数值就是光标那一刻的值。再加一根光标（工具栏 **Insert Cursor**），下面会显示两根光标的时间差，可以用来量每列 80 ns。
- **跳到下一个 done**：选中 `done` 信号，按 **Tab** 键（或工具栏的 Find Next Transition），光标会跳到这个信号的下一次变化，可以直接从一发跳到下一发。
- **只看真正画出来的点**：只看 `plot=1` 那几拍的 `px`、`py`，就是屏幕上画出来的点。

---

## 方法 B：手动一条一条输入

和方法 A 做的事一样，只是把每一步分开，方便理解或排错。先完成方法 A 的第 1、2 步，然后依次输入：

```tcl
# 建库
vlib sim/work
vmap work sim/work
```

```tcl
# 编译（+incdir+src 让 `include "params.vh" 能找到文件）
vlog +incdir+src src/rate_div.v src/obstacle_map.v src/func_eval_poly.v src/curve_walker.v tb/tb_curve_walker.v
```

每个文件编译完都应该显示 `Errors: 0`。

```tcl
# 开始仿真
vsim -voptargs=+acc -onfinish stop work.tb_curve_walker
```

```tcl
# 加波形：最简单是把 testbench 这一层的信号全部加进来
add wave sim:/tb_curve_walker/*
add wave -radix unsigned sim:/tb_curve_walker/dut/state
```

```tcl
# 跑完
run -all
wave zoom full
```

---

## 改了代码以后重新跑

改了 `.v` 文件之后，只要再执行一次：

```tcl
quit -sim
do sim/tb_curve_walker.do
```

只想从头重跑、代码没有改时：

```tcl
restart -f
run -all
```

---

## 不开图形界面，只看 PASS / FAIL

在系统终端（不是 ModelSim 的 Transcript）里，进入 `Final_Project/` 后运行：

```bash
vsim -c -do sim/run_all.do
```

这条命令会一次跑完所有 testbench（`tb_rate_div`、`tb_obstacle_map`、`tb_func_eval_poly`、`tb_curve_walker`），每个都会打印 PASS 或 FAILED。

---

## 常见错误

| 现象 | 原因和解决 |
|---|---|
| `Cannot open include file "params.vh"` | `vlog` 少了 `+incdir+src`，或者当前目录不是 `Final_Project/` |
| `Cannot open file "src/..."` | 当前目录不对，回到第 2 步 |
| `Module 'obstacle_map' is not defined` | 编译时漏了某个 `.v` 文件，5 个都要编译 |
| 仿真一直不结束 | walker 的 FSM 卡住了，没有发出 `done`。按 **Break**（或输入 `stop`），在波形里看 `state` 停在哪 |
| Wave 窗口里 `dut/state` 显示 `No data` | `vsim` 少了 `-voptargs=+acc`，内部信号被优化掉了 |
| `FAIL ... off by a column?` | `eval_step` 写成了寄存器输出，晚了一拍。它必须是组合输出：`assign eval_step = (state == S_WAIT) && tick;` |
