// DE1-SoC scene demo. Press and release KEY[0] to redraw.
module scene_demo_top (
    input CLOCK_50,
    input [3:0] KEY,
    output [7:0] VGA_R, VGA_G, VGA_B,
    output VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK
);
    reg reset_meta, resetn, resetn_previous;
    always @(posedge CLOCK_50) begin
        reset_meta <= KEY[0];
        resetn <= reset_meta;
        resetn_previous <= resetn;
    end

    wire start_draw = resetn && !resetn_previous;
    graph_war_m1_vga display (
        .CLOCK_50(CLOCK_50), .resetn(resetn),
        .a(11'sd0), .b(11'sd0), .c(11'sd0),
        .eval_init(1'b0), .eval_step(1'b0), .y_int(),
        .start_draw(start_draw), .mode(2'd0),
        .p1y(8'd150), .p2y(8'd150), .draw_done(),
        .mux_sel(1'b0), .player(1'b0),
        .px(9'd0), .py(8'd0), .curve_plot(1'b0),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N), .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK)
    );
endmodule
