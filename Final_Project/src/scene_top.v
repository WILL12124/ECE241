// DE1-SoC M1 demo: KEY0 resets, KEY1/KEY2 load a/b, KEY3 redraws and fires.
module scene_demo_top (
    input CLOCK_50,
    input [3:0] KEY,
    input [9:0] SW,
    output [7:0] VGA_R, VGA_G, VGA_B,
    output VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK
);
    `include "params.vh"
    localparam [7:0] PLAYER_Y = 8'd150;
    localparam [2:0] BOOT_DRAW = 0, BOOT_WAIT = 1, READY = 2,
                     SHOT_DRAW = 3, SHOT_WAIT = 4, INIT = 5,
                     WAIT_TICK = 6, CHECK_POINT = 7;
    reg [2:0] state;

    reg reset_meta, resetn;
    reg [3:1] key_meta, key_sync, key_previous;
    reg [7:0] switch_meta, switch_sync;
    always @(posedge CLOCK_50) begin
        reset_meta <= KEY[0];
        resetn <= reset_meta;
        key_meta <= KEY[3:1];
        key_sync <= key_meta;
        key_previous <= key_sync;
        switch_meta <= SW[7:0];
        switch_sync <= switch_meta;
    end
    wire [3:1] pressed = key_previous & ~key_sync;
    wire signed [10:0] switch_value = $signed({{3{switch_sync[7]}}, switch_sync});
    wire signed [10:0] coefficient = switch_value <<< DEBUG_SHIFT;
    reg signed [10:0] a, b;

    wire tick, draw_done;
    rate_div #(.N(RATE_N)) pace (.clk(CLOCK_50), .resetn(resetn), .tick(tick));

    wire start_draw = (state == BOOT_DRAW) || (state == SHOT_DRAW);
    wire eval_init = (state == INIT);
    wire eval_step = (state == WAIT_TICK) && tick;
    wire select_curve = eval_init || (state == WAIT_TICK) || (state == CHECK_POINT);

    reg [8:0] column;
    wire signed [15:0] y_int;
    // Widen the subtraction before checking bounds; clip before narrowing to VGA y.
    wire signed [16:0] screen_y = $signed({9'd0, PLAYER_Y}) - $signed({y_int[15], y_int});
    wire on_screen = (column < SCREEN_W) && (screen_y >= 0) && (screen_y < SCREEN_H);
    wire [7:0] row = screen_y[7:0];
    wire wall;
    obstacle_map collision (.x(column), .y(row), .wall(wall));
    wire hit_target = (column >= P2X-PR) && (column <= P2X+PR) &&
                      (screen_y >= PLAYER_Y-PR) && (screen_y <= PLAYER_Y+PR);
    wire stop_shot = !on_screen || wall || hit_target;
    wire curve_plot = (state == CHECK_POINT) && !stop_shot && (column > P1X+PR);

    always @(posedge CLOCK_50) begin
        if (!resetn) begin
            state <= BOOT_DRAW;
            a <= 0;
            b <= 0;
            column <= P1X;
        end else begin
            case (state)
                BOOT_DRAW: state <= BOOT_WAIT;
                BOOT_WAIT: if (draw_done) state <= READY;
                READY: begin
                    if (pressed[1]) a <= coefficient;
                    if (pressed[2]) b <= coefficient;
                    if (pressed[3]) state <= SHOT_DRAW;
                end
                SHOT_DRAW: state <= SHOT_WAIT;
                SHOT_WAIT: if (draw_done) state <= INIT;
                INIT: begin
                    column <= P1X;
                    state <= WAIT_TICK;
                end
                WAIT_TICK: if (tick) begin
                    column <= column + 1'b1;
                    state <= CHECK_POINT;
                end
                // At this point y_int and column both correspond to the new step.
                CHECK_POINT: if (stop_shot) state <= READY;
                             else state <= WAIT_TICK;
                default: state <= BOOT_DRAW;
            endcase
        end
    end

    graph_war_m1_vga display (
        .CLOCK_50(CLOCK_50), .resetn(resetn),
        .a(a), .b(b), .c(11'sd0),
        .eval_init(eval_init), .eval_step(eval_step), .y_int(y_int),
        .start_draw(start_draw), .mode(MODE_SCENE),
        .p1y(PLAYER_Y), .p2y(PLAYER_Y), .draw_done(draw_done),
        .mux_sel(select_curve), .player(1'b0),
        .px(column), .py(row), .curve_plot(curve_plot),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS), .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK)
    );
endmodule
