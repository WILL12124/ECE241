// Calculates the y value at next column
// Note; we are using forward difference instead of directly calculating the y output using multiplication (make sure (gate) delay doesn't exceed 20ns)
// User input scaled down
// 640x480：pixel 是 320x240 时的一半大，所以同样的 a,b,c 要画出同样形状的曲线：
//   一次项不变，二次项 /2，三次项 /4（多 2 bit 小数，Q15.26）
module func_eval_poly
(
    input  clk, resetn,
    input  eval_init, eval_step,
    input  signed [10:0] a, b, c, // signed: read as two’s complement
    output signed [15:0] y_int
);
    localparam ACC_W   = 42;   // Y、D1、D2、D3 bit width（Q15.26）
    localparam FRAC    = 26;   // F, y_int = Y[ACC_W-1:FRAC]
    localparam A_SHIFT = 9;    // A = a <<< 9   （a * 2^-17 px/col^2）
    localparam B_SHIFT = 19;   // B = b <<< 19  （b * 2^-7  px/col）
    localparam C_SHIFT = 0;    // C = c         （c * 2^-26 px/col^3）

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