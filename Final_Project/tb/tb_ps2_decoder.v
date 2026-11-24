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
            if (key_ev !== 1'b0) $fatal(1,"Reset failed");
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

    task release_key(input [7:0] code);
        begin
            send_byte(8'hF0,0,0);
            send_byte(code,0,0);
        end
    endtask

    initial begin
        reset_decoder();
        // Type 11. A repeated byte while the first 1 is held must be ignored.
        send_byte(8'h16,1,0);
        send_byte(8'h16,0,0);
        release_key(8'h16);
        send_byte(8'h16,1,0);
        release_key(8'h16);

        // Unsupported letter and keypad digit produce no events.
        send_byte(8'h1C,0,0); release_key(8'h1C);
        send_byte(8'h69,0,0); release_key(8'h69);

        // Tab, minus and Backspace are editing keys, so each gives one event.
        send_byte(8'h0D,1,0); release_key(8'h0D);
        send_byte(8'h4E,1,0); send_byte(8'h4E,0,0); release_key(8'h4E);
        send_byte(8'h66,1,0); release_key(8'h66);

        // Type 416 and main Enter, releasing each key.
        send_byte(8'h25,1,0); release_key(8'h25);
        send_byte(8'h16,1,0); release_key(8'h16);
        send_byte(8'h36,1,0); release_key(8'h36);
        send_byte(8'h5A,1,0); release_key(8'h5A);

        // Reset after a release prefix, then press main Enter again.
        send_byte(8'hF0,0,0);
        reset_decoder();
        send_byte(8'h5A,1,0); release_key(8'h5A);

        if (events != 10) $fatal(1,"Expected 10 press events, saw %0d",events);
        $display("PASS tb_ps2_decoder: 10 press events");
        $finish;
    end
endmodule
