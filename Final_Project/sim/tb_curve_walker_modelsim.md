# 用 ModelSim 跑 tb_curve_walker

这个 testbench 把 `curve_walker`、`func_eval_poly`、`rate_div`、`obstacle_map` 连在一起，测 4 种关键情况：

| Test | 情况 | 期望结果 |
|---|---|---|
| 1 | P1 在 (16,120) 水平射击 | 撞 O1，`result = 01`（WALL），最后一个点 (99,120)，共 79 个点 |
| 2 | P2 在 (303,20) 向左射 P1 | `result = 10`（HIT），最后一个点 x = 21 |
| 3 | b = 64 的直线（斜率 0.5） | 每个点都在 y = 60 − (x−16)/2 上，从顶边出界，`result = 00`（OFF） |
| 4 | b = 999，很陡 | 点上下左右连续（补线正确），从顶边出界，`result = 00` |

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
# Test 1: horizontal shot into O1
# Test 2: P2 shoots left and hits P1
# Test 3: b=64 line, every point on y = 60 - (x-16)/2
# Test 4: steep b=999, curve is continuous
# PASS: all tests passed
# ** Note: $finish    : tb/tb_curve_walker.v(...)
```

如果有错误，会出现 `FAIL @时间: 原因` 这样的行，最后一行是 `FAILED: n error(s)`。

结束时 ModelSim 可能会弹窗问 "Are you sure you want to finish?"，选 **No**。选 No 会停在仿真里，还能继续看波形；选 Yes 会退出仿真。

### 第 5 步：看波形

Wave 窗口里的信号分成三组：

| 组 | 信号 | 看什么 |
|---|---|---|
| input | `clk` `resetn` `start` `tick` `dir` `b` | 每一发开始时 `start` 有一个 1 cycle 的脉冲，`b` 是这一发的系数 |
| walker ↔ evaluator | `ei` `es` `y_int` | `es`（eval_step）拉高后的**下一拍** `y_int` 才变 |
| walker | `state` `px` `py` `plot` `done` `result` | `plot = 1` 的那一拍，(`px`,`py`) 就是要画的点 |

`state` 的数字对应：0 IDLE，1 INIT，2 WAIT，3 CALC，4 FILL，5 DONE。

常用的看波形操作：
- 放大或缩小：工具栏的放大镜，或者在波形上滚鼠标滚轮
- 看完整波形：`wave zoom full`
- 看某一段时间：`wave zoom range 0ns 2000ns`
- 改显示进制：右键信号 → **Radix** → Decimal / Unsigned

一共 4 发，在 `done` 上能看到 4 个脉冲。Test 4 时 `px` 停在同一列、`py` 一格一格变的那几段，就是补线。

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
