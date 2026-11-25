// obstacle_gen: randomly generate the 3 circular obstacles (manual §4.5, §6.12)
//
// 一直在后台生成合法的地图，收到 pos_load 时把最新一张完整的地图放到 obs。
//   - ready：最近一次生成完的合法地图（reset 时是 OBS_DEFAULT，所以任何时候都合法）
//   - obs  ：当前这一局用的地图，只在 pos_load 那一拍改变
// 和 position_gen 一样，pos_load 什么时候来取决于玩家，所以拿到哪张地图是随机的。
// game_ctrl 不用等它：pos_load 当拍就有一张现成的地图。
//
// 生成方法（rejection sampling，一次放一个圆）：
//   32-bit Fibonacci LFSR（taps 32,22,2,1）每个 cycle 走一步，每 32 个 cycle 取一次候选：
//     r  = 30 + lfsr[4:0]      （30..61）
//     cx = 100 + lfsr[13:5]    （100..611）
//     cy = lfsr[22:14]         （0..511）
//   隔 32 拍取一次，32 个 bit 全部换过一遍，前后两个候选不相关。
//   候选不合法就丢掉，等下一个候选；合法就放进第 idx 个位置。3 个都放好就写进 ready。
//   合法：r <= 60，cx-r >= 100，cx+r <= 539，cy <= 479，并且和已经放好的圆距离够远
//   （圆心距离^2 >= (r1 + r2 + OBS_GAP)^2）
//   平均大约 6 个候选、200 个 cycle（4 us）生成一张地图。
//   在 x 100..539 里放 2 个圆以后一定还有地方放第 3 个，所以不会卡住；就算慢，ready 也一直是合法的。
//
// 时序：cnt == 0 时把候选存进寄存器，cnt == 1 时用寄存器里的值判断，
//       判断用的乘法不直接接在 LFSR 后面。
module obstacle_gen (
    input clk, resetn,
    input pos_load,               // pulse from game_ctrl
    output reg [74:0] obs
);
    `include "params.vh"

    reg [31:0] lfsr;
    // taps 32,22,2,1 -> bit 31,21,1,0
    wire feedback = lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0];

    reg [4:0]  cnt;                // 每 32 个 cycle 取一次候选
    reg [1:0]  idx;                // 正在放第几个圆（0..2）
    reg [24:0] w0, w1;             // 这张地图已经放好的圆
    reg [74:0] ready;              // 最近一张完整的合法地图

    // 候选（cnt == 0 时从 LFSR 存下来）
    reg [4:0] c_r;
    reg [8:0] c_x, c_y;
    wire [5:0] cr  = OBS_R_MIN + c_r;
    wire [9:0] ccx = OBS_X_MIN + c_x;
    wire [8:0] ccy = c_y;
    wire [24:0] cand = {cr, ccy, ccx};

    // 在 x 范围内：cx - r >= 100 <=> c_x >= r；cx + r <= 539 <=> c_x + r <= 439
    wire in_range = (cr <= OBS_R_MAX)
                 && ({1'b0, c_x} >= cr)
                 && ({1'b0, c_x} + cr <= OBS_X_MAX - OBS_X_MIN)
                 && (c_y <= SCREEN_H - 1);

    // 两个圆够不够远：圆心距离^2 >= (ra + rb + OBS_GAP)^2，全部 unsigned
    function apart(input [24:0] a, input [24:0] b);
        reg [9:0]  dx;
        reg [8:0]  dy;
        reg [7:0]  rs;
        reg [19:0] d2, need;
        begin
            dx   = (a[9:0]   >= b[9:0])   ? a[9:0]   - b[9:0]   : b[9:0]   - a[9:0];
            dy   = (a[18:10] >= b[18:10]) ? a[18:10] - b[18:10] : b[18:10] - a[18:10];
            rs   = a[24:19] + b[24:19] + OBS_GAP;
            d2   = dx * dx + dy * dy;
            need = rs * rs;
            apart = (d2 >= need);
        end
    endfunction

    wire ok = in_range
           && (idx < 2'd1 || apart(cand, w0))
           && (idx < 2'd2 || apart(cand, w1));

    always @(posedge clk) begin
        if (!resetn) begin
            lfsr  <= OBS_SEED;
            cnt   <= 0;
            idx   <= 0;
            w0    <= 0;
            w1    <= 0;
            c_r   <= 0;
            c_x   <= 0;
            c_y   <= 0;
            ready <= OBS_DEFAULT;
            obs   <= OBS_DEFAULT;
        end else begin
            lfsr <= {lfsr[30:0], feedback};
            cnt  <= cnt + 1'b1;

            if (cnt == 5'd0) begin
                c_r <= lfsr[4:0];
                c_x <= lfsr[13:5];
                c_y <= lfsr[22:14];
            end

            if (cnt == 5'd1 && ok) begin
                case (idx)
                    2'd0:    begin w0 <= cand; idx <= 2'd1; end
                    2'd1:    begin w1 <= cand; idx <= 2'd2; end
                    default: begin ready <= {cand, w1, w0}; idx <= 2'd0; end
                endcase
            end

            if (pos_load) obs <= ready;
        end
    end
endmodule
