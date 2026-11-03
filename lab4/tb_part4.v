`timescale 1ns / 1ns
// Testbench for Lab 4 Part IV (scrolling "dE1")
// MAX is reduced to 4 so each step lasts 4 clock cycles instead of 50,000,000.
module tb_part4;
    localparam MAX = 4;

    reg  [0:0] KEY;
    reg        CLOCK_50;
    wire [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0;

    localparam [6:0] D = 7'b0100001, E = 7'b0000110, ONE = 7'b1111001, B = 7'b1111111;

    integer errors = 0;
    integer s, k;
    reg [41:0] pattern [0:5];   // expected {HEX5..HEX0} for each step

    part4 #(.MAX(MAX)) dut (.KEY(KEY), .CLOCK_50(CLOCK_50),
                            .HEX5(HEX5), .HEX4(HEX4), .HEX3(HEX3),
                            .HEX2(HEX2), .HEX1(HEX1), .HEX0(HEX0));

    initial CLOCK_50 = 1'b0;
    always #10 CLOCK_50 = ~CLOCK_50;

    task expect_step(input integer st);
        begin
            if ({HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} !== pattern[st]) begin
                $display("ERROR t=%0t: step %0d, got %b %b %b %b %b %b", $time, st,
                         HEX5, HEX4, HEX3, HEX2, HEX1, HEX0);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        // Table 1 from the handout
        pattern[0] = {B,   B,   B,   D,   E,   ONE};
        pattern[1] = {B,   B,   D,   E,   ONE, B  };
        pattern[2] = {B,   D,   E,   ONE, B,   B  };
        pattern[3] = {D,   E,   ONE, B,   B,   B  };
        pattern[4] = {E,   ONE, B,   B,   B,   D  };
        pattern[5] = {ONE, B,   B,   B,   D,   E  };

        KEY[0] = 1'b0;
        repeat (3) @(negedge CLOCK_50);
        expect_step(0);
        KEY[0] = 1'b1;

        // three full rotations
        for (s = 0; s < 18; s = s + 1)
            for (k = 0; k < MAX; k = k + 1) begin
                @(negedge CLOCK_50);
                expect_step((k == MAX - 1) ? (s + 1) % 6 : s % 6);
            end

        // reset in the middle returns to step 0
        repeat (2 * MAX + 1) @(negedge CLOCK_50);
        KEY[0] = 1'b0;
        @(negedge CLOCK_50);
        expect_step(0);
        KEY[0] = 1'b1;

        if (errors == 0) $display("PART4 PASS");
        else             $display("PART4 FAIL: %0d errors", errors);
        $finish;
    end
endmodule
