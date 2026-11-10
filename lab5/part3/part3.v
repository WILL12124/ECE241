// All modules are in this file. Compile part3.v as usual.
module part3 (SW, CLOCK_50, KEY, LEDR);
    input [2:0] SW;
    input CLOCK_50;
    input [1:0] KEY;
    output [9:0] LEDR;

    // Use 3 for the teacher's simulation; 25000000 for the board.
    parameter HALF_SECOND_CYCLES = 3;

    wire [3:0] letter_code, code;
    wire [2:0] letter_length, count;
    wire [2:0] y_Q;
    wire go, half_sec_enable;
    wire signalL, signalE, b0, z, last_symbol;
    wire resetn, timer_clear, light;

    assign resetn = KEY[0];
    assign go = !KEY[1];
    assign b0 = code[0];
    assign z = (count == 0);
    assign last_symbol = (count == 1);
    assign timer_clear = (y_Q == 3'd0) || signalL;

    morse_letter_select U_letter (
        .SW(SW), .code(letter_code), .length(letter_length)
    );

    morse_control U_control (
        .CLOCK_50(CLOCK_50), .resetn(resetn), .go(go),
        .half_sec_enable(half_sec_enable), .b0(b0),
        .z(z), .last_symbol(last_symbol), .y_Q(y_Q),
        .signalL(signalL), .signalE(signalE), .light(light)
    );

    morse_shift_register U_shift (
        .CLOCK_50(CLOCK_50), .resetn(resetn),
        .load(signalL), .enable(signalE),
        .data(letter_code), .code(code)
    );

    morse_length_counter U_length (
        .CLOCK_50(CLOCK_50), .resetn(resetn),
        .load(signalL), .enable(signalE),
        .data(letter_length), .count(count)
    );

    morse_timer #(.HALF_SECOND_CYCLES(HALF_SECOND_CYCLES)) U_timer (
        .CLOCK_50(CLOCK_50), .resetn(resetn),
        .clear(timer_clear), .half_sec_enable(half_sec_enable)
    );

    assign LEDR[0] = light;
    assign LEDR[9:1] = 9'b000000000;
endmodule


// Module 1: select a letter's code and number of symbols.
module morse_letter_select (SW, code, length);
    input [2:0] SW;
    output reg [3:0] code;
    output reg [2:0] length;

    // The first symbol is bit 0, as in the preparation diagram.
    // 0 = dot, 1 = dash. Unused bits are ignored.
    always @(*) begin
        case (SW)
            3'b000: begin code = 4'b0010; length = 2; end // A .-
            3'b001: begin code = 4'b0001; length = 4; end // B -...
            3'b010: begin code = 4'b0101; length = 4; end // C -.-.
            3'b011: begin code = 4'b0001; length = 3; end // D -..
            3'b100: begin code = 4'b0000; length = 1; end // E .
            3'b101: begin code = 4'b0100; length = 4; end // F ..-.
            3'b110: begin code = 4'b0011; length = 3; end // G --.
            3'b111: begin code = 4'b0000; length = 4; end // H ....
            default: begin code = 4'b0000; length = 1; end
        endcase
    end

endmodule


// Module 2: FSM controlling the transmitter.
module morse_control (CLOCK_50, resetn, go, half_sec_enable,
                      b0, z, last_symbol, y_Q, signalL, signalE, light);
    input CLOCK_50, resetn, go, half_sec_enable;
    input b0, z, last_symbol;
    output reg [2:0] y_Q;
    output signalL, signalE, light;
    reg [2:0] Y_D;

    parameter A = 3'd0, B = 3'd1, C = 3'd2,
              DOT = 3'd3, DASH1 = 3'd4,
              DASH2 = 3'd5, DASH3 = 3'd6, GAP = 3'd7;

    assign signalL = (y_Q == B);
    assign signalE = half_sec_enable &&
                     ((y_Q == DOT) || (y_Q == DASH3));
    assign light = (y_Q == DOT) || (y_Q == DASH1) ||
                   (y_Q == DASH2) || (y_Q == DASH3);

    // FSM next-state table.
    always @(*) begin
        Y_D = y_Q;
        case (y_Q)
            A: if (go) Y_D = B;
            B: Y_D = C;
            C: if (half_sec_enable) begin
                   if (!b0) Y_D = DOT;
                   else     Y_D = DASH1;
               end
            DOT: if (half_sec_enable) begin
                     if (last_symbol) Y_D = A;
                     else            Y_D = GAP;
                 end
            DASH1: if (half_sec_enable) Y_D = DASH2;
            DASH2: if (half_sec_enable) Y_D = DASH3;
            DASH3: if (half_sec_enable) begin
                       if (last_symbol) Y_D = A;
                       else            Y_D = GAP;
                   end
            GAP: if (half_sec_enable) begin
                     if (z)        Y_D = A;
                     else if (!b0) Y_D = DOT;
                     else          Y_D = DASH1;
                 end
            default: Y_D = A;
        endcase
    end

    always @(posedge CLOCK_50) begin: state_FFs
        if (!resetn) y_Q <= A;
        else         y_Q <= Y_D;
    end

endmodule


// Module 3: store the symbols and shift the next symbol into bit 0.
module morse_shift_register (CLOCK_50, resetn, load, enable, data, code);
    input CLOCK_50, resetn, load, enable;
    input [3:0] data;
    output reg [3:0] code;

    always @(posedge CLOCK_50) begin
        if (!resetn)
            code <= 0;
        else if (load)
            code <= data;
        else if (enable)
            code <= {1'b0, code[3:1]};
    end
endmodule


// Module 4: count the symbols that remain.
module morse_length_counter (CLOCK_50, resetn, load, enable, data, count);
    input CLOCK_50, resetn, load, enable;
    input [2:0] data;
    output reg [2:0] count;

    always @(posedge CLOCK_50) begin
        if (!resetn)
            count <= 0;
        else if (load)
            count <= data;
        else if (enable)
            count <= count - 1'b1;
    end
endmodule


// Module 5: make a one-clock enable pulse every half-second.
module morse_timer (CLOCK_50, resetn, clear, half_sec_enable);
    input CLOCK_50, resetn, clear;
    output reg half_sec_enable;
    parameter HALF_SECOND_CYCLES = 3;
    reg [24:0] timer;

    always @(*) begin
        if (timer == HALF_SECOND_CYCLES - 1)
            half_sec_enable = 1'b1;
        else
            half_sec_enable = 1'b0;
    end

    always @(posedge CLOCK_50) begin
        if (!resetn)
            timer <= 0;
        else if (clear)
            timer <= 0;
        else if (half_sec_enable)
            timer <= 0;
        else
            timer <= timer + 1'b1;
    end
endmodule
