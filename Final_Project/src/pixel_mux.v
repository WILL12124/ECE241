module pixel_mux (
    input mux_sel, input player,
    input [8:0] scene_x, input [7:0] scene_y,
    input [8:0] scene_colour, input scene_plot,
    input [8:0] px, input [7:0] py, input curve_plot,
    output [8:0] x, output [7:0] y,
    output [8:0] colour, output plot
);
    `include "params.vh"
    assign x = mux_sel ? px : scene_x;
    assign y = mux_sel ? py : scene_y;
    assign colour = mux_sel ? (player ? C_CURVE2 : C_CURVE1) : scene_colour;
    assign plot = mux_sel ? curve_plot : scene_plot;
endmodule
