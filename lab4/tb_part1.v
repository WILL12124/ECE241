`timescale 1ns / 1ns
// Testbench for Lab 4 Part I (8-bit T flip-flop counter)
module tb_part1;
    reg  [1:0] SW;
    reg  [0:0] KEY;
    wire [6:0] HEX1, HEX0;

    integer errors = 0;
    integer i;
    reg [7:0] expected;

    part1 dut (.SW(SW), .KEY(KEY), .HEX1(HEX1), .HEX0(HEX0));

    // KEY[0] is the clock: period 20 ns
    initial KEY[0] = 1'b0;
    always #10 KEY[0] = ~KEY[0];

    // 7-segment pattern -> hex digit (returns 5'h1F if not a valid digit)
    function [4:0] seg2hex(input [6:0] s);
        case (s)
            7'b1000000: seg2hex = 0;  7'b1111001: seg2hex = 1;
            7'b0100100: seg2hex = 2;  7'b0110000: seg2hex = 3;
            7'b0011001: seg2hex = 4;  7'b0010010: seg2hex = 5;
            7'b0000010: seg2hex = 6;  7'b1111000: seg2hex = 7;
            7'b0000000: seg2hex = 8;  7'b0010000: seg2hex = 9;
            7'b0001000: seg2hex = 10; 7'b0000011: seg2hex = 11;
            7'b1000110: seg2hex = 12; 7'b0100001: seg2hex = 13;
            7'b0000110: seg2hex = 14; 7'b0001110: seg2hex = 15;
            default:    seg2hex = 5'h1F;
        endcase
    endfunction

    task check;
        begin
            if ({seg2hex(HEX1), seg2hex(HEX0)} !== {1'b0, expected[7:4], 1'b0, expected[3:0]}) begin
                $display("ERROR t=%0t: expected %h, HEX1=%b HEX0=%b", $time, expected, HEX1, HEX0);
                errors = errors + 1;
            end
        end
    endtask

    // apply inputs on the falling edge, check after the rising edge
    task step;
        begin
            @(negedge KEY[0]);
            check;
        end
    endtask

    initial begin
        // 1) synchronous clear
        SW = 2'b00;                // Enable=0, Clear=0
        @(negedge KEY[0]); @(negedge KEY[0]);
        expected = 8'h00; check;

        // 2) count through all 256 values and wrap around
        SW = 2'b11;                // Enable=1, Clear=1
        for (i = 1; i <= 260; i = i + 1) begin
            expected = i[7:0];
            step;
        end

        // 3) hold when Enable = 0
        SW = 2'b01;
        for (i = 0; i < 5; i = i + 1) step;

        // 4) clear in the middle of counting
        SW = 2'b11;
        expected = expected + 1; step;
        SW = 2'b10;                // Clear=0 while enabled
        expected = 8'h00; step;
        SW = 2'b11;
        expected = 8'h01; step;

        if (errors == 0) $display("PART1 PASS");
        else             $display("PART1 FAIL: %0d errors", errors);
        $finish;
    end
endmodule
