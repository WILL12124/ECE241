//check if input is in the range of obstacle
module obstacle_map (
    input [8:0] x,
    input [7:0] y,
    output wall
);
    `include "params.vh"
    // check if in rectangle
    wire in_o1 = (x >= O1_X0) && (x < O1_X1) && (y >= O1_Y0) && (y < O1_Y1);
    wire in_o2 = (x >= O2_X0) && (x < O2_X1) && (y >= O2_Y0) && (y < O2_Y1);
    wire in_o3 = (x >= O3_X0) && (x < O3_X1) && (y >= O3_Y0) && (y < O3_Y1);

    assign wall = in_o1 || in_o2 || in_o3;
endmodule