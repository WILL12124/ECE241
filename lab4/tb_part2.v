`timescale 1ns / 1ns
// Testbench for Lab 4 Part II (16-bit Q <= Q + 1 counter)
module tb_part2;
    reg  [1:0] SW;
    reg  [0:0] KEY;
    wire [6:0] HEX3, HEX2, HEX1, HEX0;

    integer errors = 0;
    integer i;
    reg [15:0] expected;

    part2 dut (.SW(SW), .KEY(KEY), .HEX3(HEX3), .HEX2(HEX2), .HEX1(HEX1), .HEX0(HEX0));

    initial KEY[0] = 1'b0;
    always #10 KEY[0] = ~KEY[0];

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
            if ({seg2hex(HEX3), seg2hex(HEX2), seg2hex(HEX1), seg2hex(HEX0)} !==
                {1'b0, expected[15:12], 1'b0, expected[11:8], 1'b0, expected[7:4], 1'b0, expected[3:0]}) begin
                $display("ERROR t=%0t: expected %h", $time, expected);
                errors = errors + 1;
            end
        end
    endtask

    task step;
        begin
            @(negedge KEY[0]);
            check;
        end
    endtask

    initial begin
        // clear
        SW = 2'b00;
        @(negedge KEY[0]); @(negedge KEY[0]);
        expected = 16'h0000; check;

        // count through all 65536 values and wrap around
        SW = 2'b11;
        for (i = 1; i <= 65540; i = i + 1) begin
            expected = i[15:0];
            step;
        end

        // hold
        SW = 2'b01;
        for (i = 0; i < 5; i = i + 1) step;

        // clear while enabled
        SW = 2'b10;
        expected = 16'h0000; step;
        SW = 2'b11;
        expected = 16'h0001; step;

        if (errors == 0) $display("PART2 PASS");
        else             $display("PART2 FAIL: %0d errors", errors);
        $finish;
    end
endmodule
