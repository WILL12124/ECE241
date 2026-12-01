// Scene with player sprites, obstacles, and the existing win screens.
// The start screen is drawn by title_screen, not here.
module scene_drawer (
    input clk, input resetn, input start,
    input [1:0] mode,
    input [8:0] p1y, input [8:0] p2y,
    input [74:0] obs,
    output reg [9:0] x, output reg [8:0] y,
    output reg [8:0] colour, output reg plot, output reg done
);
    `include "params.vh"
    reg busy;
    reg [1:0] mode_q;
    reg [8:0] p1y_q, p2y_q;
    reg [9:0] scan_x;
    reg [8:0] scan_y;
    reg last_pixel;

    wire wall;
    // Translate each pixel to coordinates relative to its player's top left corner.
    // 33x33 = 中心 ± PR（curve_walker 的命中判定用同一个框 + sprite_mask）
    wire in_p1 = scan_x >= P1X-PR && scan_x <= P1X+PR && scan_y+PR >= p1y_q && scan_y <= p1y_q+PR;
    wire in_p2 = scan_x >= P2X-PR && scan_x <= P2X+PR && scan_y+PR >= p2y_q && scan_y <= p2y_q+PR;
    wire [5:0] sprite_col = in_p2 ? scan_x+PR-P2X : scan_x+PR-P1X;
    wire [5:0] sprite_row = in_p2 ? scan_y+PR-p2y_q : scan_y+PR-p1y_q;
    wire sprite_opaque;
    wire [8:0] sprite_colour;
    player_sprite icon (.clk(clk), .visible(in_p1 || in_p2), .player(in_p2), .col(sprite_col), .row(sprite_row),
                        .opaque(sprite_opaque), .colour(sprite_colour));
    obstacle_map obstacles (.x(x), .y(y), .obs(obs), .wall(wall));

    always @(*) begin
        colour = C_BG;
        case (mode_q)
            MODE_P1_WIN: colour = C_P1;
            MODE_P2_WIN: colour = C_P2;
            default: begin
                if (sprite_opaque) colour = sprite_colour;
                else if (wall) colour = C_OBS;
            end
        endcase
    end

    always @(posedge clk) begin
        if (!resetn) begin
            busy <= 0;
            plot <= 0;
            done <= 0;
            last_pixel <= 0;
            scan_x <= 0;
            scan_y <= 0;
            x <= 0;
            y <= 0;
            mode_q <= MODE_SCENE;
            p1y_q <= PY_RESET;
            p2y_q <= PY_RESET;
        end else begin
            // Delay coordinates and write enable by the ROM's one-clock latency.
            x <= scan_x;
            y <= scan_y;
            plot <= busy;
            last_pixel <= busy && (scan_x == SCREEN_W-1) &&
                                  (scan_y == SCREEN_H-1);
            // The VGA adapter consumes the final pixel on this clock edge.
            done <= last_pixel;

            if (!busy) begin
                if (start) begin
                    busy <= 1;
                    scan_x <= 0;
                    scan_y <= 0;
                    mode_q <= mode;
                    p1y_q <= p1y;
                    p2y_q <= p2y;
                end
            end else if (scan_x == SCREEN_W-1) begin
                if (scan_y == SCREEN_H-1)
                    busy <= 0;
                else begin
                    scan_x <= 0;
                    scan_y <= scan_y + 1'b1;
                end
            end else
                scan_x <= scan_x + 1'b1;
        end
    end
endmodule
