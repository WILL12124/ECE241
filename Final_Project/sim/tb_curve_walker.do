# ModelSim 脚本：编译并运行 tb_curve_walker，打开波形
#
# 用法：ModelSim 里先 cd 到 Final_Project/，然后在 Transcript 输入
#   do sim/tb_curve_walker.do

# 1. 建库（每次重建，避免旧的编译结果）
#    库放在 sim/work，和 run_all.do 一样
if {[file exists sim/work]} { vdel -lib sim/work -all }
vlib sim/work
vmap work sim/work

# 2. 编译（+incdir+src 让 `include "params.vh" 能找到）
vlog +incdir+src src/rate_div.v src/obstacle_map.v src/func_eval_poly.v src/curve_walker.v src/sprite_mask.v tb/tb_curve_walker.v

# 3. 开始仿真（+acc 保留内部信号，$finish 时停住而不是关掉 ModelSim）
vsim -voptargs=+acc -onfinish stop work.tb_curve_walker

# 4. 加波形
add wave -divider "input"
add wave sim:/tb_curve_walker/clk
add wave sim:/tb_curve_walker/resetn
add wave sim:/tb_curve_walker/start
add wave sim:/tb_curve_walker/tick
add wave sim:/tb_curve_walker/dir
add wave -radix decimal  sim:/tb_curve_walker/b
add wave -divider "walker <-> evaluator"
add wave sim:/tb_curve_walker/ei
add wave sim:/tb_curve_walker/es
add wave -radix decimal  sim:/tb_curve_walker/y_int
add wave -divider "walker"
add wave -radix unsigned sim:/tb_curve_walker/dut/state
add wave -radix unsigned sim:/tb_curve_walker/px
add wave -radix unsigned sim:/tb_curve_walker/py
add wave sim:/tb_curve_walker/plot
add wave sim:/tb_curve_walker/done
add wave -radix binary   sim:/tb_curve_walker/result

# 5. 跑完，整个波形缩放到窗口
run -all
wave zoom full
