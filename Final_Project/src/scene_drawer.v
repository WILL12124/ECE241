// Graph War, Tony M1: one framebuffer write per cycle, synchronous active-low reset.
module scene_drawer (
    input clk, input resetn, input start,
    input [1:0] mode,
    input [8:0] p1y, input [8:0] p2y,
    input [74:0] obs,                  // 圆形障碍物（obstacle_gen），一局之内不变
    output reg [9:0] x, output reg [8:0] y,
    output reg [8:0] colour, output plot, output reg done
);
    `include "params.vh"
    reg busy;
    reg [1:0] mode_q;
    reg [8:0] p1y_q, p2y_q;
    wire wall;
    // Signed, widened coordinates prevent wraparound at the top/bottom edge.
    wire signed [10:0] sy = $signed({2'b00, y});
    wire signed [10:0] p1_sy = $signed({2'b00, p1y_q});
    wire signed [10:0] p2_sy = $signed({2'b00, p2y_q});
    wire in_p1 = (x >= P1X-PR) && (x <= P1X+PR) &&
                 (sy >= p1_sy-PR) && (sy <= p1_sy+PR);
    wire in_p2 = (x >= P2X-PR) && (x <= P2X+PR) &&
                 (sy >= p2_sy-PR) && (sy <= p2_sy+PR);
    obstacle_map obstacles (.x(x), .y(y), .obs(obs), .wall(wall));
    assign plot = busy;

    always @(*) begin
        colour = C_BG;
        case (mode_q)
            MODE_P1_WIN: colour = C_P1;
            MODE_P2_WIN: colour = C_P2;
            default: begin
                if (in_p1) colour = C_P1;
                else if (in_p2) colour = C_P2;
                else if (wall) colour = C_OBS;
            end
        endcase
    end

    always @(posedge clk) begin
        if (!resetn) begin
            busy <= 1'b0;
            done <= 1'b0;
            x <= 0;
            y <= 0;
            mode_q <= MODE_SCENE;
            p1y_q <= PY_RESET;
            p2y_q <= PY_RESET;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                if (start) begin
                    busy <= 1'b1;
                    x <= 0;
                    y <= 0;
                    mode_q <= mode;
                    p1y_q <= p1y;
                    p2y_q <= p2y;
                end
            end else if (x == SCREEN_W-1) begin
                if (y == SCREEN_H-1) begin
                    // The VGA adapter consumes the final pixel at this edge.
                    busy <= 1'b0;
                    done <= 1'b1;
                end else begin
                    x <= 0;
                    y <= y + 1'b1;
                end
            end else begin
                x <= x + 1'b1;
            end
            // start during busy is ignored, never truncates a frame.
        end
    end
endmodule
