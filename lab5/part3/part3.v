// Part III: based on the Lab5 Preparation diagrams.
module part3 (SW, CLOCK_50, KEY, LEDR);
    input [2:0] SW;
    input CLOCK_50;
    input [1:0] KEY;
    output [9:0] LEDR;

    // Teacher's simulation: 3. Real board: 25000000.
    parameter HALF_SECOND_CYCLES = 3;
    parameter A = 3'd0, B = 3'd1, C = 3'd2,
              DOT = 3'd3, DASH1 = 3'd4,
              DASH2 = 3'd5, DASH3 = 3'd6, GAP = 3'd7;

    reg [2:0] y_Q, Y_D;
    reg [3:0] letter_code, code;
    reg [2:0] letter_length, count;
    reg [24:0] timer;
    wire go, half_sec_enable;
    wire signalL, signalE, b0, z;

    assign go = !KEY[1];
    assign b0 = code[0];
    assign z = (count == 0);
    assign half_sec_enable = (timer == HALF_SECOND_CYCLES - 1);
    assign signalL = (y_Q == B);
    assign signalE = half_sec_enable &&
                     ((y_Q == DOT) || (y_Q == DASH3));

    // The first symbol is bit 0, as in the preparation diagram.
    // 0 = dot, 1 = dash. Unused bits are ignored.
    always @(*) begin
        case (SW)
            3'b000: begin letter_code = 4'b0010; letter_length = 2; end // A .-
            3'b001: begin letter_code = 4'b0001; letter_length = 4; end // B -...
            3'b010: begin letter_code = 4'b0101; letter_length = 4; end // C -.-.
            3'b011: begin letter_code = 4'b0001; letter_length = 3; end // D -..
            3'b100: begin letter_code = 4'b0000; letter_length = 1; end // E .
            3'b101: begin letter_code = 4'b0100; letter_length = 4; end // F ..-.
            3'b110: begin letter_code = 4'b0011; letter_length = 3; end // G --.
            3'b111: begin letter_code = 4'b0000; letter_length = 4; end // H ....
            default: begin letter_code = 4'b0000; letter_length = 1; end
        endcase
    end

    // FSM next-state table.
    always @(*) begin: state_table
        Y_D = y_Q;
        case (y_Q)
            A: if (go) Y_D = B;
            B: Y_D = C;
            C: if (half_sec_enable) begin
                   if (!b0) Y_D = DOT;
                   else     Y_D = DASH1;
               end
            DOT: if (half_sec_enable) begin
                     if (count == 1) Y_D = A;
                     else            Y_D = GAP;
                 end
            DASH1: if (half_sec_enable) Y_D = DASH2;
            DASH2: if (half_sec_enable) Y_D = DASH3;
            DASH3: if (half_sec_enable) begin
                       if (count == 1) Y_D = A;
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
        if (!KEY[0]) y_Q <= A;
        else         y_Q <= Y_D;
    end

    // Parallel-load shift register and symbol down-counter.
    always @(posedge CLOCK_50) begin
        if (!KEY[0]) begin
            code <= 0;
            count <= 0;
        end
        else if (signalL) begin
            code <= letter_code;
            count <= letter_length;
        end
        else if (signalE) begin
            code <= {1'b0, code[3:1]};
            count <= count - 1'b1;
        end
    end

    // One clock-cycle enable pulse every half-second while sending.
    always @(posedge CLOCK_50) begin
        if (!KEY[0])
            timer <= 0;
        else if (y_Q == A || signalL)
            timer <= 0;
        else if (half_sec_enable)
            timer <= 0;
        else
            timer <= timer + 1'b1;
    end

    assign LEDR[0] = (y_Q == DOT) || (y_Q == DASH1) ||
                     (y_Q == DASH2) || (y_Q == DASH3);
    assign LEDR[9:1] = 9'b000000000;
endmodule
