// obstacle_map: check if (x,y) is inside one of the 3 circles (comb.)
//
// obs[25*i +: 25] = {r[5:0], cy[8:0], cx[9:0]}（见 params.vh，由 obstacle_gen 产生）
// 在圆里：dx^2 + dy^2 <= r*(r+1)，dx = |x - cx|，dy = |y - cy|
//   用绝对值，所有运算都是 unsigned，不用担心 signed / unsigned 混在一起
//   dx <= 639, dy <= 479 -> dx^2 + dy^2 < 2^20；r <= 63 -> r*(r+1) < 2^12
module obstacle_map (
    input [9:0] x,
    input [8:0] y,
    input [74:0] obs,
    output wall
);
    `include "params.vh"

    function in_circle(input [9:0] qx, input [8:0] qy, input [24:0] c);
        reg [9:0]  cx, dx;
        reg [8:0]  cy, dy;
        reg [5:0]  r;
        reg [19:0] d2, rr;
        begin
            cx = c[9:0];
            cy = c[18:10];
            r  = c[24:19];
            dx = (qx >= cx) ? qx - cx : cx - qx;
            dy = (qy >= cy) ? qy - cy : cy - qy;
            d2 = dx * dx + dy * dy;
            rr = r * (r + 6'd1);
            in_circle = (d2 <= rr);
        end
    endfunction

    assign wall = in_circle(x, y, obs[24:0])
               || in_circle(x, y, obs[49:25])
               || in_circle(x, y, obs[74:50]);
endmodule
