// graph_war_top: Graph War 的 top level（manual §3、§7）
//
//   PS2_Controller -> ps2_decoder -> coef_entry --a,b,c--> func_eval_poly <-> curve_walker <- rate_div
//                                        |fire                                   |done,result
//                                        v                                       v
//                                     game_ctrl ---- start_shot / start_draw / mux_sel / player ----
//                                        |  pos_load -> position_gen -> p1y,p2y -> scene_drawer, walker
//                                        |  pos_load -> obstacle_gen -> obs     -> scene_drawer, walker
//   scene_drawer --+
//                  +--> pixel_mux --> vga_adapter --> VGA
//   curve_walker --+
//   game_ctrl / coef_entry --> status_display --> HEX5..0, LEDR
//
// 引脚：KEY0 = reset（active-low），KEY1/KEY2/KEY3 = debug 载入 a / 载入 b(c) / 发射，
//       SW9 = debug mode，SW8 = KEY2 载入 c，SW7..0 = debug 输入值
//
// 参数 RATE / SHOW 只是为了仿真能改小：上板用默认值（manual 里的 RATE_N、SHOW_CYCLES）
module graph_war_top #(
    parameter RATE = 125_000,           // rate_div：每 RATE 个 cycle 走一列
    parameter SHOW = 50_000_000         // game_ctrl：每发之后暂停 1 秒
) (
    input CLOCK_50,
    input [3:0] KEY,
    input [9:0] SW,
    inout PS2_CLK, PS2_DAT,
    output [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0,
    output [9:0] LEDR,
    output [7:0] VGA_R, VGA_G, VGA_B,
    output VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK
);
    `include "params.vh"

    wire clk = CLOCK_50;

    // ---------------------------------------------------------------- reset：2-flop synchroniser (§4.1)
    reg reset_meta, resetn;
    always @(posedge clk) begin
        reset_meta <= KEY[0];
        resetn     <= reset_meta;
    end

    // ---------------------------------------------------------------- KEY1..3：synchronise + 按下时的 1-cycle pulse
    reg [3:1] key_meta, key_sync, key_prev;
    always @(posedge clk) begin
        key_meta <= KEY[3:1];
        key_sync <= key_meta;
        key_prev <= key_sync;
    end
    wire [3:1] key_p = key_prev & ~key_sync;    // active-low：1 -> 0 就是按下

    // ---------------------------------------------------------------- 键盘
    wire [7:0] ps2_byte;
    wire       ps2_byte_en;
    PS2_Controller #(.INITIALIZE_MOUSE(0)) ps2 (
        .CLOCK_50(clk), .reset(~resetn),
        .the_command(8'h00), .send_command(1'b0),
        .PS2_CLK(PS2_CLK), .PS2_DAT(PS2_DAT),
        .command_was_sent(), .error_communication_timed_out(),
        .received_data(ps2_byte), .received_data_en(ps2_byte_en)
    );

    wire [7:0] key_code;
    wire       key_ext, key_ev;
    ps2_decoder decoder (
        .clk(clk), .resetn(resetn),
        .byte_in(ps2_byte), .byte_en(ps2_byte_en),
        .key_code(key_code), .key_ext(key_ext), .key_ev(key_ev)
    );

    // ---------------------------------------------------------------- game_ctrl
    wire fire, draw_done, shot_done;
    wire [1:0] result, score1, score2, mode;
    wire player, last_hit, mux_sel, input_en, start_draw, start_shot, pos_load, show_result, game_over;

    game_ctrl #(.SHOW_N(SHOW)) ctrl (
        .clk(clk), .resetn(resetn), .fire(fire),
        .draw_done(draw_done), .shot_done(shot_done), .result(result),
        .player(player), .score1(score1), .score2(score2), .last_hit(last_hit),
        .mux_sel(mux_sel), .mode(mode), .input_en(input_en),
        .start_draw(start_draw), .start_shot(start_shot), .pos_load(pos_load),
        .show_result(show_result), .game_over(game_over)
    );

    // ---------------------------------------------------------------- 系数输入
    wire signed [10:0] a, b, c;
    wire [1:0] field;
    wire       sel_neg;
    wire [9:0] sel_mag;
    coef_entry coefs (
        .clk(clk), .resetn(resetn), .enable(input_en), .player(player),
        .key_code(key_code), .key_ext(key_ext), .key_ev(key_ev),
        .SW(SW), .key1_p(key_p[1]), .key2_p(key_p[2]), .key3_p(key_p[3]),
        .a(a), .b(b), .c(c),
        .field(field), .sel_neg(sel_neg), .sel_mag(sel_mag),
        .fire(fire)
    );

    // ---------------------------------------------------------------- 玩家位置
    wire [8:0] p1y, p2y;
    position_gen positions (.clk(clk), .resetn(resetn), .pos_load(pos_load), .p1y(p1y), .p2y(p2y));

    // ---------------------------------------------------------------- 障碍物：每局随机 3 个圆
    wire [74:0] obs;
    obstacle_gen obstacles (.clk(clk), .resetn(resetn), .pos_load(pos_load), .obs(obs));

    // 射击者 / 目标：player = 0 时 P1 向右射 P2，player = 1 时 P2 向左射 P1
    wire [9:0] p1x = P1X, p2x = P2X;
    wire [9:0] x0 = player ? p2x : p1x;
    wire [8:0] y0 = player ? p2y : p1y;
    wire [9:0] tx = player ? p1x : p2x;
    wire [8:0] ty = player ? p1y : p2y;

    // ---------------------------------------------------------------- 曲线
    wire tick;
    rate_div #(.N(RATE)) rate (.clk(clk), .resetn(resetn), .tick(tick));

    wire eval_init, eval_step;
    wire signed [15:0] y_int;
    func_eval_poly evaluator (
        .clk(clk), .resetn(resetn),
        .eval_init(eval_init), .eval_step(eval_step),
        .a(a), .b(b), .c(c), .y_int(y_int)
    );

    wire [9:0] cpx;
    wire [8:0] cpy;
    wire       cplot;
    curve_walker walker (
        .clk(clk), .resetn(resetn), .start(start_shot), .tick(tick), .dir(player),
        .x0(x0), .y0(y0), .tx(tx), .ty(ty), .obs(obs),
        .y_int(y_int), .eval_init(eval_init), .eval_step(eval_step),
        .px(cpx), .py(cpy), .plot(cplot),
        .done(shot_done), .result(result)
    );

    // ---------------------------------------------------------------- 场景
    wire [9:0] sx;
    wire [8:0] sy, scolour;
    wire       splot;
    scene_drawer scene (
        .clk(clk), .resetn(resetn), .start(start_draw), .mode(mode),
        .p1y(p1y), .p2y(p2y), .obs(obs),
        .x(sx), .y(sy), .colour(scolour), .plot(splot), .done(draw_done)
    );

    // ---------------------------------------------------------------- VGA
    wire [9:0] vx;
    wire [8:0] vy, vcolour;
    wire       vplot;
    pixel_mux mux (
        .mux_sel(mux_sel), .player(player),
        .scene_x(sx), .scene_y(sy), .scene_colour(scolour), .scene_plot(splot),
        .px(cpx), .py(cpy), .curve_plot(cplot),
        .x(vx), .y(vy), .colour(vcolour), .plot(vplot)
    );

    vga_adapter #(
        .RESOLUTION("640x480"), .COLOR_DEPTH(9),
        .BACKGROUND_IMAGE("black_640_9.mif")
    ) vga (
        .resetn(resetn), .clock(clk), .color(vcolour),
        .x(vx), .y(vy), .write(vplot),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS), .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK)
    );

    // ---------------------------------------------------------------- HEX / LEDR
    status_display status (
        .clk(clk), .resetn(resetn),
        .score1(score1), .score2(score2), .player(player),
        .field(field), .sel_neg(sel_neg), .sel_mag(sel_mag),
        .last_hit(last_hit), .show_result(show_result), .game_over(game_over),
        .HEX5(HEX5), .HEX4(HEX4), .HEX3(HEX3), .HEX2(HEX2), .HEX1(HEX1), .HEX0(HEX0),
        .LEDR(LEDR)
    );
endmodule
