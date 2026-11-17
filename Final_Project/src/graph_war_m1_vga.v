// M1 integration. The scene and curve pixel streams share one course VGA adapter.
module graph_war_m1_vga (
    input CLOCK_50, input resetn,
    input signed [10:0] a, b, c,
    input eval_init, eval_step,
    output signed [15:0] y_int,
    input start_draw, input [1:0] mode,
    input [7:0] p1y, input [7:0] p2y, output draw_done,
    input mux_sel, input player,
    input [8:0] px, input [7:0] py, input curve_plot,
    output [7:0] VGA_R, VGA_G, VGA_B,
    output VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK
);
    wire [8:0] x, colour;
    wire [7:0] y;
    wire plot;
    wire [8:0] sx, sc;
    wire [7:0] sy;
    wire sp;
    scene_drawer scene (
        .clk(CLOCK_50), .resetn(resetn), .start(start_draw), .mode(mode),
        .p1y(p1y), .p2y(p2y), .x(sx), .y(sy), .colour(sc),
        .plot(sp), .done(draw_done)
    );
    pixel_mux pixels (
        .mux_sel(mux_sel), .player(player),
        .scene_x(sx), .scene_y(sy), .scene_colour(sc), .scene_plot(sp),
        .px(px), .py(py), .curve_plot(curve_plot),
        .x(x), .y(y), .colour(colour), .plot(plot)
    );

    func_eval_poly evaluator (
        .clk(CLOCK_50), .resetn(resetn),
        .eval_init(eval_init), .eval_step(eval_step),
        .a(a), .b(b), .c(c), .y_int(y_int)
    );

    vga_adapter #(
        .RESOLUTION("320x240"), .COLOR_DEPTH(9),
        .BACKGROUND_IMAGE("assets/black_320_9.mif")
    ) vga (
        .resetn(resetn), .clock(CLOCK_50), .color(colour),
        .x(x), .y(y), .write(plot),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS), .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK)
    );
endmodule
