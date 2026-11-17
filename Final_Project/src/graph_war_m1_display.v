// Tony/Will integration boundary. resetn must already be synchronized.
// Keep mux_sel=0 from start_draw until draw_done; select 1 for the entire shot.
module graph_war_m1_display (
    input clk, input resetn,
    input start_draw, input [1:0] mode,
    input [7:0] p1y, input [7:0] p2y,
    output draw_done,
    input mux_sel, input player,
    input [8:0] px, input [7:0] py, input curve_plot,
    output [8:0] x, output [7:0] y,
    output [8:0] colour, output plot
);
    wire [8:0] sx, sc;
    wire [7:0] sy;
    wire sp;
    scene_drawer scene (
        .clk(clk), .resetn(resetn), .start(start_draw), .mode(mode),
        .p1y(p1y), .p2y(p2y), .x(sx), .y(sy), .colour(sc),
        .plot(sp), .done(draw_done)
    );
    pixel_mux pixels (
        .mux_sel(mux_sel), .player(player),
        .scene_x(sx), .scene_y(sy), .scene_colour(sc), .scene_plot(sp),
        .px(px), .py(py), .curve_plot(curve_plot),
        .x(x), .y(y), .colour(colour), .plot(plot)
    );
endmodule
