// Calculates the y value at next column
// Note; we are using forward difference instead of directly calculating the y output using multiplication (make sure (gate) delay doesn't exceed 20ns)
// User input scaled down
module func_eval_poly
(
    input  clk, resetn,
    input  eval_init, eval_step,
    input  signed [10:0] a, b, c, // signed: read as two’s complement
    output signed [15:0] y_int
);
    // 定点格式和系数缩放（§5, D5），只有这个 module 用，所以不放在 params.vh 里
    localparam ACC_W   = 40;   // Y、D1、D2、D3 的位宽（Q15.24）
    localparam FRAC    = 24;   // 小数位数；y_int = Y[ACC_W-1:FRAC]
    localparam A_SHIFT = 8;    // A = a <<< 8   （a * 2^-16 px/col^2）
    localparam B_SHIFT = 17;   // B = b <<< 17  （b * 2^-7  px/col）
    localparam C_SHIFT = 0;    // C = c         （c * 2^-24 px/col^3）

    reg signed [ACC_W-1:0] Y, D1, D2, D3; //D are forward differences
    wire signed [ACC_W-1:0] A = a <<< A_SHIFT; //when declared as signed, verilog auto extend the sign
    wire signed [ACC_W-1:0] B = b <<< B_SHIFT;
    wire signed [ACC_W-1:0] C = c <<< C_SHIFT;
    wire signed [ACC_W-1:0] C6 = (C <<< 2) + (C <<< 1); // 6C = 4C + 2C, shifts and an add, no multiplier

    always @(posedge clk) begin
        if (!resetn) begin
            Y  <= 0;
            D1 <= 0;
            D2 <= 0;
            D3 <= 0;
        end else if (eval_init) begin
            Y  <= 0;
            D1 <= C + A + B;
            D2 <= C6 + (A <<< 1);
            D3 <= C6;
        end else if (eval_step) begin
            // non-blocking: every right-hand side uses the old values
            Y  <= Y + D1;
            D1 <= D1 + D2;
            D2 <= D2 + D3;
        end
    end

    assign y_int = Y[ACC_W-1:FRAC]; // integer part only, floor
endmodule

//算function, 画function, 算overlap, fsm, 算命中, 生成位置