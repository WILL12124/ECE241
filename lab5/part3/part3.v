// Part III: Morse transmitter for A through H.
module part3 (SW, CLOCK_50, KEY, LEDR);
    input CLOCK_50;
    input [2:0] SW;
    input [1:0] KEY;
    output [9:0] LEDR;

    // 50,000,000 clocks per second: 25,000,000 clocks = 0.5 s.
    // Override this with a small value in a simulation testbench.
    parameter HALF_SECOND_CYCLES = 25000000;

    parameter IDLE = 2'd0, PULSE = 2'd1, GAP = 2'd2;
    reg [1:0] y_Q;
    reg [31:0] timer;
    reg [1:0] units_left;
    reg [3:0] code;
    reg [2:0] symbols_left;
    reg [3:0] selected_code;
    reg [2:0] selected_length;
    reg previous_key1;
    wire go;
    wire half_sec_enable;

    // Waveform signals used by the supplied wave.do file.
    assign go = ~KEY[1]; // high while KEY1 is pressed
    assign half_sec_enable = (timer == HALF_SECOND_CYCLES - 1);

    // Read the code from left to right. 0 = dot, 1 = dash.
    // Unused bits at the right are ignored using selected_length.
    always @(*) begin
        case (SW[2:0])
            3'b000: begin selected_code = 4'b0100; selected_length = 2; end // A .-
            3'b001: begin selected_code = 4'b1000; selected_length = 4; end // B -...
            3'b010: begin selected_code = 4'b1010; selected_length = 4; end // C -.-.
            3'b011: begin selected_code = 4'b1000; selected_length = 3; end // D -..
            3'b100: begin selected_code = 4'b0000; selected_length = 1; end // E .
            3'b101: begin selected_code = 4'b0010; selected_length = 4; end // F ..-.
            3'b110: begin selected_code = 4'b1100; selected_length = 3; end // G --.
            3'b111: begin selected_code = 4'b0000; selected_length = 4; end // H ....
            default: begin selected_code = 4'b0000; selected_length = 1; end
        endcase
    end

    always @(posedge CLOCK_50) begin
        if (KEY[0] == 1'b0) begin
            y_Q <= IDLE;
            timer <= 0;
            units_left <= 0;
            code <= 0;
            symbols_left <= 0;
            previous_key1 <= 1'b1;
        end
        else begin
            previous_key1 <= KEY[1];
            case (y_Q)
                IDLE: begin
                    timer <= 0;
                    // Start once on a press, since the buttons are active-low.
                    if (previous_key1 == 1'b1 && go == 1'b1) begin
                        code <= selected_code;
                        symbols_left <= selected_length;
                        if (selected_code[3] == 1'b1)
                            units_left <= 3; // dash: three half seconds
                        else
                            units_left <= 1; // dot: one half second
                        y_Q <= PULSE;
                    end
                end

                PULSE: begin
                    if (half_sec_enable) begin
                        timer <= 0;
                        if (units_left > 1)
                            units_left <= units_left - 1'b1;
                        else if (symbols_left == 1)
                            y_Q <= IDLE;
                        else begin
                            code <= {code[2:0], 1'b0};
                            symbols_left <= symbols_left - 1'b1;
                            y_Q <= GAP;
                        end
                    end
                    else
                        timer <= timer + 1'b1;
                end

                GAP: begin
                    // Keep the LED off for 0.5 s between symbols.
                    if (half_sec_enable) begin
                        timer <= 0;
                        if (code[3] == 1'b1)
                            units_left <= 3;
                        else
                            units_left <= 1;
                        y_Q <= PULSE;
                    end
                    else
                        timer <= timer + 1'b1;
                end

                default: begin
                    y_Q <= IDLE;
                    timer <= 0;
                end
            endcase
        end
    end

    assign LEDR[0] = (y_Q == PULSE);
    assign LEDR[9:1] = 9'b000000000;
endmodule
