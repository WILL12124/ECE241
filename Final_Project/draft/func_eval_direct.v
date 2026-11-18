// 测试用：不用 forward difference，每一列直接算 Y = C*x^3 + A*x^2 + B*x
// 接口和 func_eval_poly 一样，可以直接替换进去对比
// 不依赖 params.vh，单独加这一个 .v 就能编译
// 在 Quartus 里把 func_eval_direct_top 设为 top-level，加上 func_eval_direct.sdc，
// 编译后看 Timing Analyzer 的 setup slack 是否为负（负 = 50 MHz 跑不了）
module func_eval_direct
(
    input  clk, resetn,
    input  eval_init, eval_step,
    input  signed [10:0] a, b, c,
    output signed [15:0] y_int
);
    // 从 params.vh 抄过来的，这样这个文件可以独立编译，不需要 include 路径
    localparam ACC_W   = 40;   // Q15.24
    localparam FRAC    = 24;
    localparam A_SHIFT = 8;
    localparam B_SHIFT = 17;
    localparam C_SHIFT = 0;

    reg  [9:0] x;   // 当前列 0..319（eval_step 之后为 x+1）
    reg  signed [ACC_W-1:0] Y;

    wire signed [ACC_W-1:0] A = a <<< A_SHIFT;
    wire signed [ACC_W-1:0] B = b <<< B_SHIFT;
    wire signed [ACC_W-1:0] C = c <<< C_SHIFT;

    // 下一列的 x，直接用乘法器算（这就是要测的组合路径）
    wire        [9:0]  xn  = x + 10'd1;
    wire signed [ACC_W-1:0] X1 = $signed({30'd0, xn});
    wire signed [ACC_W-1:0] X2 = X1 * X1;
    wire signed [ACC_W-1:0] X3 = X2 * X1;
    wire signed [ACC_W-1:0] Y_next = C * X3 + A * X2 + B * X1;

    always @(posedge clk) begin
        if (!resetn) begin
            x <= 0;
            Y <= 0;
        end else if (eval_init) begin
            x <= 0;
            Y <= 0;
        end else if (eval_step) begin
            x <= xn;
            Y <= Y_next;
        end
    end

    assign y_int = Y[ACC_W-1:FRAC];
endmodule


// 顶层 wrapper：输入输出都打一拍寄存器，
// 这样 Timing Analyzer 测到的是纯内部 reg->reg 路径，不受管脚延迟影响
module func_eval_direct_top
(
    input  clk, resetn,
    input  eval_init, eval_step,
    input  signed [10:0] a, b, c,
    output reg signed [15:0] y_out
);
    reg signed [10:0] a_r, b_r, c_r;
    reg init_r, step_r;
    wire signed [15:0] y_int;

    always @(posedge clk) begin
        a_r <= a; b_r <= b; c_r <= c;
        init_r <= eval_init; step_r <= eval_step;
        y_out <= y_int;
    end

    func_eval_direct u0 (
        .clk(clk), .resetn(resetn),
        .eval_init(init_r), .eval_step(step_r),
        .a(a_r), .b(b_r), .c(c_r),
        .y_int(y_int)
    );
endmodule
