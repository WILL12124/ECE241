# ModelSim 批处理脚本：编译并运行所有 testbench，在控制台打印 PASS / FAILED
#
# 用法：先 cd 到 Final_Project/（$readmemh 的路径是相对这个目录的），然后
#   vsim -c -do sim/run_all.do
#
# 想看波形：在 ModelSim GUI 的 transcript 里
#   do sim/run_all.do        （先编译）
#   vsim work.tb_curve_walker
#   add wave -r /*
#   run -all

if {[file exists sim/work]} { vdel -lib sim/work -all }
vlib sim/work
vmap work sim/work

# tb/top_stubs.v 是 vga_adapter / PS2_Controller 的仿真替身（只给 tb_graph_war_top 用）
# +incdir+src 让 `include "params.vh" 能找到文件
vlog +incdir+src \
    src/rate_div.v src/obstacle_map.v src/obstacle_gen.v src/func_eval_poly.v src/curve_walker.v src/sprite_mask.v \
    src/position_gen.v src/game_ctrl.v \
    src/ps2_decoder.v src/coef_entry.v src/scene_drawer.v src/player_sprite.v src/title_screen.v src/turn_label.v src/win_screen.v src/pixel_mux.v src/status_display.v \
    src/graph_war_top.v tb/top_stubs.v \
    tb/tb_rate_div.v tb/tb_obstacle_map.v tb/tb_obstacle_gen.v tb/tb_func_eval_poly.v tb/tb_curve_walker.v \
    tb/tb_position_gen.v tb/tb_game_ctrl.v tb/tb_title_screen.v tb/tb_win_screen.v tb/tb_graph_war_top.v
# tb_ps2_decoder 用了 .* 端口连接，要按 SystemVerilog 编译
vlog -sv +incdir+src tb/tb_ps2_decoder.v

foreach tb {tb_ps2_decoder tb_rate_div tb_obstacle_map tb_obstacle_gen tb_func_eval_poly tb_curve_walker tb_position_gen tb_game_ctrl tb_title_screen tb_win_screen tb_graph_war_top} {
    echo "==================== $tb ===================="
    vsim -c -quiet work.$tb -do "run -all; quit -sim"
}
quit -f
