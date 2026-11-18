
module pixel_mux (
    input mux_sel, input player,
    input [8:0] scene_x, input [7:0] scene_y,
    input [8:0] scene_colour, input scene_plot,
    input [8:0] px, input [7:0] py, input curve_plot,
    output [8:0] x, output [7:0] y,
    output [8:0] colour, output plot
);
    `include "params.vh"
    // the mux decide which one are we drawing: the player, obsicales(scene) or the curve
wire use_scene = ~mux_sel;
wire [8:0] curve_colour;

assign curve_colour = (C_CURVE1 & {9{~player}}) | (C_CURVE2 & {9{player}});

assign x      = (scene_x      & {9{use_scene}}) | (px           & {9{mux_sel}});
assign y      = (scene_y      & {8{use_scene}}) | (py           & {8{mux_sel}});
assign colour = (scene_colour & {9{use_scene}}) | (curve_colour & {9{mux_sel}});
assign plot   = (scene_plot   & use_scene)      | (curve_plot   & mux_sel);
endmodule

