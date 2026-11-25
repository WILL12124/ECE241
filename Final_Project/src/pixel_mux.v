
module pixel_mux (
    input mux_sel, input player,
    input [9:0] scene_x, input [8:0] scene_y,
    input [8:0] scene_colour, input scene_plot,
    input [9:0] px, input [8:0] py, input curve_plot,
    output [9:0] x, output [8:0] y,
    output [8:0] colour, output plot
);
    `include "params.vh"
    // the mux decide which one are we drawing: the player, obsicales(scene) or the curve
wire use_scene = ~mux_sel;
wire [8:0] curve_colour;

assign curve_colour = (C_CURVE1 & {9{~player}}) | (C_CURVE2 & {9{player}});

assign x = (scene_x & {10{~mux_sel}}) | (px & {10{mux_sel}});
assign y = (scene_y  & {9{~mux_sel}}) | (py  & {9{mux_sel}});
assign colour = (scene_colour & {9{~mux_sel}}) | (curve_colour & {9{mux_sel}});
assign plot   = (scene_plot   & ~mux_sel)      | (curve_plot   & mux_sel);
endmodule

