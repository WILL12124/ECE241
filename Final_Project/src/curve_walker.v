module curve_walker (
    input  clk, resetn,
    input  start,                         // pulse from game_ctrl
    input  tick,                          // from rate_div
    input  dir,                           // 0 = 向右 (P1), 1 = 向左 (P2)
    input  [9:0] x0, input [8:0] y0,      // center of shooter
    input  [9:0] tx, input [8:0] ty,      // center of target
    input  [74:0] obs,                    // circular obstacles (obstacle_gen)
    input  signed [15:0] y_int,           // from func_eval poly
    output eval_init, eval_step,          // COMBINATIONAL output
    output [9:0] px, output [8:0] py,
    output plot,
    output done,
    output reg [1:0] result
);
    `include "params.vh"

    localparam S_IDLE = 3'd0, S_INIT = 3'd1, S_WAIT = 3'd2,
               S_CALC = 3'd3, S_FILL = 3'd4, S_DONE = 3'd5;

    //registers
    reg [2:0] state;

    reg signed [10:0] sx;      // current x
    reg signed [10:0] cy;      // prev y 
    reg signed [10:0] fy;      // current y
    reg               up;      // delta y

    //expand coordinates to signed 11-bit
    wire signed [10:0] sx0 = $signed({1'b0, x0});
    wire signed [10:0] sy0 = $signed({2'b0, y0});
    wire signed [10:0] stx = $signed({1'b0, tx});
    wire signed [10:0] sty = $signed({2'b0, ty});

    // y_int is calculated from shooting position, ny is the actual coordinate on the vga
    wire signed [16:0] ny = $signed({8'b0, y0}) - y_int; //combination logic so it is sync

    // checking current pixel
    wire off  = (sx < 0) || (sx > SCREEN_W-1) || (fy < 0) || (fy > SCREEN_H-1);  //off boundary of the vga

    wire wall;
    obstacle_map om (.x(sx[9:0]), .y(fy[8:0]), .obs(obs), .wall(wall)); // collision of a wall

    wire signed [10:0] dxt = sx - stx, dyt = fy - sty;  // 相对目标中心
    wire signed [10:0] dxo = sx - sx0, dyo = fy - sy0;  // 相对射击者中心

    // 命中：在目标的 33x33 sprite 框里（中心 ± PR），而且那个 pixel 是不透明的（sprite_mask）。
    // 目标是对手：dir = 0（P1 射）-> 目标 P2 = Gengar，dir = 1 -> 目标 P1 = Pikachu
    wire in_tbox = (dxt >= -PR) && (dxt <= PR) && (dyt >= -PR) && (dyt <= PR);
    wire signed [10:0] tc = dxt + PR, tr = dyt + PR;    // sprite 里的列 / 行：0..32（只在 in_tbox 时有意义）
    wire [5:0]  t_col = tc[5:0];
    wire [5:0]  t_row = tr[5:0];
    wire [32:0] t_bits;
    sprite_mask target_mask (.player(~dir), .row(t_row), .bits(t_bits));
    wire hit  = in_tbox && t_bits[t_col];

    // 射击者自己的 33x33 框里不画（曲线从 sprite 外面开始出现）
    wire own  = (dxo >= -PR) && (dxo <= PR) && (dyo >= -PR) && (dyo <= PR);
    wire last = (fy == ny); //is the line between evaluated dots finished connecting

    //combinational output
    assign eval_init = (state == S_INIT);
    assign eval_step = (state == S_WAIT) && tick;
    assign plot      = (state == S_FILL) && !off && !wall && !hit && !own;
    assign px        = sx[9:0];
    assign py        = fy[8:0];
    assign done      = (state == S_DONE);

    // ---------- FSM ----------
    always @(posedge clk) begin
        if (!resetn) begin
            state  <= S_IDLE;
            sx <= 0; cy <= 0; fy <= 0; up <= 0;
            result <= RES_OFF;
        end else case (state)
            S_IDLE: if (start) state <= S_INIT;

            S_INIT: begin                         // evaluator 同一拍清零
                sx    <= sx0;
                cy    <= sy0;
                state <= S_WAIT;
            end

            S_WAIT: if (tick) begin               // eval_step 同一拍拉高
                sx    <= dir ? sx - 1 : sx + 1;
                state <= S_CALC;
            end

            S_CALC: begin                         // y_int 这一拍才是新值
                if (sx < 0 || sx > SCREEN_W-1) begin
                    result <= RES_OFF;
                    state  <= S_DONE;
                end else begin
                    up <= (ny > cy);
                    if (ny == cy) 
                        fy <= ny[10:0];
                    else 
                        fy <= (ny > cy) ? cy + 1 : cy - 1;
                    state <= S_FILL;
                end
            end

            S_FILL: begin                         // 顺序：出界 > 撞墙 > 命中
                if      (off)  begin result <= RES_OFF;  state <= S_DONE; end
                else if (wall) begin result <= RES_WALL; state <= S_DONE; end
                else if (hit)  begin result <= RES_HIT;  state <= S_DONE; end
                else if (last) begin cy <= fy;           state <= S_WAIT; end
                else           fy <= up ? fy + 1 : fy - 1;
            end

            S_DONE: state <= S_IDLE;
            default: state <= S_IDLE;
        endcase
    end
endmodule
