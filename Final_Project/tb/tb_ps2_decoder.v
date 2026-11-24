`timescale 1ns/1ps
module tb_ps2_decoder;
    reg clk = 0, resetn = 0, byte_en = 0;
    reg [7:0] byte_in = 0;
    wire [7:0] key_code;
    wire key_ext, key_ev;
    always #10 clk = ~clk;     // 50 MHz
    ps2_decoder dut(.*);

    integer events = 0;
    reg [7:0] last_code = 0;
    reg last_ext = 0;

    task reset_decoder;
        begin
            @(negedge clk);
            resetn = 0;
            byte_en = 0;
            @(posedge clk); #1;
            if ({key_ev,key_ext,key_code} !== 10'd0) $fatal(1,"Reset failed");
            last_code = 0;
            last_ext = 0;
            @(negedge clk); resetn = 1;
        end
    endtask

    // Drive one valid byte, then leave a one-clock gap like a PS/2 receiver.
    task send_byte(input [7:0] value, input expect_event, input expect_ext);
        begin
            @(negedge clk);
            byte_in = value;
            byte_en = 1;
            @(posedge clk); #1;  // Sample after the DUT registers update.
            if (expect_event) begin
                last_code = value;
                last_ext = expect_ext;
            end
            if ({key_ev,key_ext,key_code} !== {expect_event,last_ext,last_code})
                $fatal(1,"Byte %h: expected ev/ext/code %b/%b/%h, got %b/%b/%h",
                       value,expect_event,last_ext,last_code,key_ev,key_ext,key_code);
            if (key_ev) events = events + 1;

            @(negedge clk);
            byte_en = 0;
            byte_in = 8'hF0; // Invalid data must be ignored when byte_en=0.
            @(posedge clk); #1;
            if ({key_ev,key_ext,key_code} !== {1'b0,last_ext,last_code})
                $fatal(1,"Idle cycle after %h: event too long or payload changed",value);
        end
    endtask

    initial begin
        reset_decoder();
        // Press 1, hold, release, press again: two events.
        send_byte(8'h16,1,0); send_byte(8'h16,0,0);
        send_byte(8'hF0,0,0); send_byte(8'h16,0,0); send_byte(8'h16,1,0);

        // Press 2, then release 1. The decoder must still filter a repeat of 2.
        send_byte(8'h1E,1,0);
        send_byte(8'hF0,0,0); send_byte(8'h16,0,0); send_byte(8'h1E,0,0);
        send_byte(8'hF0,0,0); send_byte(8'h1E,0,0); send_byte(8'h1E,1,0);

        // Main Enter and keypad Enter have the same code but different prefixes.
        send_byte(8'h5A,1,0);
        send_byte(8'hE0,0,0); send_byte(8'h5A,1,1);
        send_byte(8'hE0,0,0); send_byte(8'h5A,0,0);
        send_byte(8'hE0,0,0); send_byte(8'hF0,0,0); send_byte(8'h5A,0,0);
        send_byte(8'hE0,0,0); send_byte(8'h5A,1,1);

        // Reset partway through an extended release. Next byte is a fresh press.
        send_byte(8'hE0,0,0); send_byte(8'hF0,0,0);
        reset_decoder();
        send_byte(8'h5A,1,0);

        if (events != 8) $fatal(1,"Expected 8 press events, saw %0d",events);
        $display("PASS tb_ps2_decoder: 8 press events");
        $finish;
    end
endmodule
