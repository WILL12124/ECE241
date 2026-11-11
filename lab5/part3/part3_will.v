// Lab 5 Part III: Morse-code transmitter (letters A-H)
//
//   SW[2:0] : 选择字母 (000 = A, 001 = B, ... 111 = H)
//   KEY[1]  : 按下 (=0) 开始发送
//   KEY[0]  : 同步复位，低电平有效
//   LEDR[0] : 摩尔斯码输出 (点 0.5 s, 划 1.5 s, 符号间隔 0.5 s)
//
// 端口顺序与 top.v / testbench.v 中的  part3 U1 (SW, CLOCK_50, KEY, LEDR)  一致，
// wave.do 里用到的内部信号 y_Q、go、half_sec_enable 都在本模块中。

module part3 (SW, CLOCK_50, KEY, LEDR);
    input  [2:0] SW;
    input        CLOCK_50;
    input  [1:0] KEY;
    output [9:0] LEDR;

    // ------------------------------------------------------------------
    // 半秒计数器周期 (时钟周期数)
    //   ModelSim 仿真 (testbench 假设每 3 个时钟一个 half_sec_enable) : 3
    //   DE1-SoC 板上 50 MHz 时钟                                      : 25_000_000
    // !!! 下板前把这里改成 25000000 !!!
    // ------------------------------------------------------------------
    parameter HALF_SEC = 3;

    wire resetn = KEY[0];

    wire led, load, clear, enable;
    wire half_sec_enable;
    wire [2:0] y_Q;        

//go: store key1, to get through tb
    reg key1_prev, go;
    always @(posedge CLOCK_50) begin
        key1_prev <= KEY[1];
        if (!resetn)
            go <= 1'b0;
        else if (key1_prev & ~KEY[1])   // KEY1 下降沿 = 按下
            go <= 1'b1;
        else if (y_Q == 3'd0)           // FSM 在 START，请求已被接收
            go <= 1'b0;
    end

//encoding into morse code
    reg [3:0] code;
    reg [2:0] len;
    always @(*) begin
        case (SW)
            3'b000: begin code = 4'b0010; len = 3'd2; end // A  .-
            3'b001: begin code = 4'b0001; len = 3'd4; end // B  -...
            3'b010: begin code = 4'b0101; len = 3'd4; end // C  -.-.
            3'b011: begin code = 4'b0001; len = 3'd3; end // D  -..
            3'b100: begin code = 4'b0000; len = 3'd1; end // E  .
            3'b101: begin code = 4'b0100; len = 3'd4; end // F  ..-.
            3'b110: begin code = 4'b0011; len = 3'd3; end // G  --.
            default: begin code = 4'b0000; len = 3'd4; end // H  ....
        endcase
    end

//shift reg for morse code
    reg [3:0] shift_Q;
    always @(posedge CLOCK_50)
        if (!resetn)     shift_Q <= 4'b0;
        else if (load)   shift_Q <= code;
        else if (enable) shift_Q <= {1'b0, shift_Q[3:1]};
    wire w = shift_Q[0];

//lenth counter
    reg [2:0] len_Q;
    always @(posedge CLOCK_50)
        if (!resetn)     len_Q <= 3'd0;
        else if (load)   len_Q <= len;
        else if (enable) len_Q <= len_Q - 3'd1;
    wire length = (len_Q == 3'd0);

//halfsecond counter
    reg [24:0] half_Q;
    always @(posedge CLOCK_50)
        if (!resetn || clear || half_sec_enable) half_Q <= 25'd0;
        else                                     half_Q <= half_Q + 25'd1;
    assign half_sec_enable = (half_Q == HALF_SEC - 1);

//FSM
    morse_fsm FSM (.Clock(CLOCK_50), .resetn(resetn),
                   .start_n(~go), .halfsec(half_sec_enable),
                   .w(w), .length(length),
                   .led(led), .load(load), .clear(clear),
                   .enable(enable), .y_Q(y_Q));

    assign LEDR = {9'b0, led};
endmodule


module morse_fsm (input Clock, input resetn,
                  input start_n,   // KEY1
                  input halfsec,   
                  input w,         //input from shift reg
                  input length,    //input from lenth counter
                  output reg led, output reg load, output reg clear,
                  output enable,
                  output [2:0] y_Q);  //current state

    localparam START = 3'd0, DOT = 3'd1, DASH1 = 3'd2, DASH2 = 3'd3,
               DASH3 = 3'd4, OFF = 3'd5;

    reg [2:0] y, Y;   // y = cs, Y = ns
    assign y_Q = y;

    // ns
    always @(*) begin
        case (y)
            START: Y = start_n ? START : OFF;
            DOT:   Y = halfsec ? OFF   : DOT;
            DASH1: Y = halfsec ? DASH2 : DASH1;
            DASH2: Y = halfsec ? DASH3 : DASH2;
            DASH3: Y = halfsec ? OFF   : DASH3;
            OFF:   if (!halfsec)    Y = OFF;
                   else if (length) Y = START;
                   else if (w)      Y = DASH1;
                   else             Y = DOT;
            default: Y = START;
        endcase
    end

    // 状态触发器（同步复位, register
    always @(posedge Clock)
        if (!resetn) y <= START;
        else         y <= Y;

    // set case to led
    always @(*) begin
        led = 0; load = 0; clear = 0;
        case (y)
            START: begin load = 1; clear = 1; end
            DOT, DASH1, DASH2, DASH3: led = 1;
            default: ;
        endcase
    end

    // 箭头上的输出, 时移位并让长度减 1
    assign enable = halfsec & ((y == DOT) | (y == DASH3));
endmodule
