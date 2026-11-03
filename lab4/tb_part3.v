`timescale 1ns / 1ns
// Testbench for Lab 4 Part III (digit flipper)
// MAX is reduced to 8 so each digit lasts 8 clock cycles instead of 50,000,000.
module tb_part3;
    localparam MAX = 8;

    reg  [0:0] KEY;
    reg        CLOCK_50;
    wire [6:0] HEX0;

    integer errors = 0;
    integer d, k;

    part3 #(.MAX(MAX)) dut (.KEY(KEY), .CLOCK_50(CLOCK_50), .HEX0(HEX0));

    initial CLOCK_50 = 1'b0;
    always #10 CLOCK_50 = ~CLOCK_50;   // 50 MHz

    function [4:0] seg2hex(input [6:0] s);
        case (s)
            7'b1000000: seg2hex = 0;  7'b1111001: seg2hex = 1;
            7'b0100100: seg2hex = 2;  7'b0110000: seg2hex = 3;
            7'b0011001: seg2hex = 4;  7'b0010010: seg2hex = 5;
            7'b0000010: seg2hex = 6;  7'b1111000: seg2hex = 7;
            7'b0000000: seg2hex = 8;  7'b0010000: seg2hex = 9;
            default:    seg2hex = 5'h1F;
        endcase
    endfunction

    task expect_digit(input [3:0] digit);
        begin
            if (seg2hex(HEX0) !== {1'b0, digit}) begin
                $display("ERROR t=%0t: expected %0d, HEX0=%b", $time, digit, HEX0);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        // hold reset (KEY0 pressed = 0) for a few cycles
        KEY[0] = 1'b0;
        repeat (3) @(negedge CLOCK_50);
        expect_digit(0);
        KEY[0] = 1'b1;

        // two full passes 0..9: each digit must stay for exactly MAX cycles
        for (d = 0; d < 20; d = d + 1)
            for (k = 0; k < MAX; k = k + 1) begin
                @(negedge CLOCK_50);
                // the digit changes on the MAX-th edge after release
                expect_digit((k == MAX - 1) ? (d + 1) % 10 : d % 10);
            end

        // synchronous reset in the middle of counting
        repeat (3 * MAX + 2) @(negedge CLOCK_50);
        KEY[0] = 1'b0;
        @(negedge CLOCK_50);
        expect_digit(0);
        KEY[0] = 1'b1;
        repeat (MAX - 1) begin @(negedge CLOCK_50); expect_digit(0); end
        @(negedge CLOCK_50); expect_digit(1);

        if (errors == 0) $display("PART3 PASS");
        else             $display("PART3 FAIL: %0d errors", errors);
        $finish;
    end
endmodule
