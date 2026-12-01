
module pixel_mux (
    input mux_sel, input player,
    input title_sel,                       // 1 = 开始画面（这期间 mux_sel = 0）
    input [9:0] title_x, input [8:0] title_y,
    input [8:0] title_colour, input title_plot,
    input label_sel,                       // 1 = 回合标签（这期间 mux_sel = 0）
    input [9:0] label_x, input [8:0] label_y,
    input [8:0] label_colour, input label_plot,
    input win_sel,                         // 1 = 胜利画面（这期间 mux_sel = 0）
    input [9:0] win_x, input [8:0] win_y,
    input [8:0] win_colour, input win_plot,
    input [9:0] scene_x, input [8:0] scene_y,
    input [8:0] scene_colour, input scene_plot,
    input [9:0] px, input [8:0] py, input curve_plot,
    output [9:0] x, output [8:0] y,
    output [8:0] colour, output plot
);
    `include "params.vh"
    // the mux decide which one are we drawing: the start screen, the player, obsicales(scene) or the curve
wire use_scene = ~mux_sel;
wire [8:0] curve_colour;

assign curve_colour = (C_CURVE1 & {9{~player}}) | (C_CURVE2 & {9{player}});

// 开始画面、回合标签、胜利画面和 scene 不会同时需要：先在这四个里面选一个，再和曲线选
wire [9:0] s_x      = title_sel ? title_x      : label_sel ? label_x      : win_sel ? win_x      : scene_x;
wire [8:0] s_y      = title_sel ? title_y      : label_sel ? label_y      : win_sel ? win_y      : scene_y;
wire [8:0] s_colour = title_sel ? title_colour : label_sel ? label_colour : win_sel ? win_colour : scene_colour;
wire       s_plot   = title_sel ? title_plot   : label_sel ? label_plot   : win_sel ? win_plot   : scene_plot;

// 曲线不画进回合标签的框（只是不显示，命中 / 撞墙的判定不受影响）
wire in_label = (px >= LBL_X0) && (px < LBL_X0 + LBL_W) && (py >= LBL_Y0) && (py < LBL_Y0 + LBL_H);
wire c_plot   = curve_plot && !in_label;

assign x = (s_x & {10{~mux_sel}}) | (px & {10{mux_sel}});
assign y = (s_y  & {9{~mux_sel}}) | (py  & {9{mux_sel}});
assign colour = (s_colour & {9{~mux_sel}}) | (curve_colour & {9{mux_sel}});
assign plot   = (s_plot   & ~mux_sel)      | (c_plot       & mux_sel);
endmodule
