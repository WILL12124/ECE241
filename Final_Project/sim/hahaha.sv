`timescale 1ns/1ps
module tb_scene_drawer;
    `include "params.vh"

    reg clk=0, resetn=0, start=0;
    reg [1:0] mode=0;
    reg [7:0] p1y=0, p2y=0;
    wire [8:0] x, colour;
    wire [7:0] y;
    wire plot, done;
    always #10 clk=~clk; // 50 MHz
    scene_drawer dut (.*);

    // Reference picture from the manual, independent of obstacle_map.
    function automatic [8:0] expected_colour(input integer col, line_no,
                                              input integer left_y, right_y,
                                              input [1:0] frame_mode);
        if (frame_mode == MODE_P1_WIN) expected_colour = C_P1;
        else if (frame_mode == MODE_P2_WIN) expected_colour = C_P2;
        else if (col>=12 && col<=20 && line_no>=left_y-4 && line_no<=left_y+4)
            expected_colour = C_P1;
        else if (col>=299 && col<=307 && line_no>=right_y-4 && line_no<=right_y+4)
            expected_colour = C_P2;
        else if ((col>=100 && col<140 && line_no>=120 && line_no<200) ||
                 (col>=180 && col<210 && line_no>=40 && line_no<100) ||
                 (col>=230 && col<260 && line_no>=150 && line_no<240))
            expected_colour = C_OBS;
        else expected_colour = C_BG;
    endfunction

    task automatic check_frame(input [1:0] frame_mode, input integer left_y, right_y);
        integer n, col, line_no;
        reg [8:0] want;
        begin
            // Drive inputs on falling edges, away from the DUT's sampling edge.
            @(negedge clk);
            start=1; mode=frame_mode; p1y=left_y; p2y=right_y;
            @(negedge clk);
            start=0;
            // Change inputs after start. The whole frame should use the saved values.
            mode=(frame_mode==MODE_P1_WIN) ? MODE_P2_WIN : MODE_P1_WIN;
            p1y=30; p2y=50;
            for (n=0; n<320*240; n=n+1) begin
                col=n%320; line_no=n/320;
                want=expected_colour(col,line_no,left_y,right_y,frame_mode);
                if (plot!==1'b1 || done!==1'b0 || x!==col || y!==line_no || colour!==want)
                    $fatal(1,"mode=%0d pixel=%0d: got (%0d,%0d,%h) plot=%b done=%b, expected (%0d,%0d,%h)",
                           frame_mode,n,x,y,colour,plot,done,col,line_no,want);
                start=(n==400); // One extra start while busy must be ignored.
                @(negedge clk);
            end
            if (plot!==1'b0 || done!==1'b1) $fatal(1,"Missing end-of-frame pulse");
            repeat (2) begin
                @(negedge clk);
                if (plot!==1'b0 || done!==1'b0) $fatal(1,"Expected idle after done");
            end
            $display("PASS mode=%0d: 76800 pixels and one done pulse",frame_mode);
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        if ({plot,done,x,y} !== 0) $fatal(1,"Reset failed");
        resetn=1;
        check_frame(MODE_SCENE,80,180);
        check_frame(MODE_P1_WIN,80,180);
        check_frame(MODE_P2_WIN,80,180);

        // Interrupt a frame with reset, then verify a new drawing starts at (0,0).
        @(negedge clk); start=1;
        @(negedge clk); start=0;
        repeat (40) @(negedge clk);
        resetn=0;
        @(negedge clk);
        if ({plot,done,x,y} !== 0) $fatal(1,"Mid-frame reset failed");
        resetn=1;
        check_frame(MODE_SCENE,150,150);
        $display("PASS tb_scene_drawer: normal scenes, both winner screens and reset recovery");
        $finish;
    end
endmodule
