`timescale 1ns/1ps
module tb_scene_drawer;
    `include "params.vh"

    reg clk=0, resetn=0, start=0;
    reg [1:0] mode=0;
    reg [8:0] p1y=0, p2y=0;
    reg [74:0] obs=OBS_DEFAULT;
    // Second map: circles cut by the top and bottom edges.
    localparam [74:0] OBS_EDGE = {6'd30, 9'd240, 10'd320, 6'd60, 9'd470, 10'd450, 6'd60, 9'd10, 10'd170};
    wire [8:0] colour;
    wire [9:0] x;
    wire [8:0] y;
    wire plot, done;
    always #10 clk=~clk; // 50 MHz
    scene_drawer dut (.*);

    // Reference picture from the manual, independent of obstacle_map.
    function automatic bit in_obstacle(input integer col, line_no, input [74:0] m);
        integer i, cx, cy, r;
        in_obstacle = 0;
        for (i = 0; i < 3; i++) begin
            cx = m[25*i +: 10]; cy = m[25*i+10 +: 9]; r = m[25*i+19 +: 6];
            if ((col-cx)*(col-cx) + (line_no-cy)*(line_no-cy) <= r*(r+1)) in_obstacle = 1;
        end
    endfunction

    function automatic [8:0] expected_colour(input integer col, line_no,
                                              input integer left_y, right_y,
                                              input [1:0] frame_mode, input [74:0] m);
        if (frame_mode == MODE_P1_WIN) expected_colour = C_P1;
        else if (frame_mode == MODE_P2_WIN) expected_colour = C_P2;
        else if (col>=24 && col<=40 && line_no>=left_y-8 && line_no<=left_y+8)
            expected_colour = C_P1;
        else if (col>=599 && col<=615 && line_no>=right_y-8 && line_no<=right_y+8)
            expected_colour = C_P2;
        else if (in_obstacle(col, line_no, m))
            expected_colour = C_OBS;
        else expected_colour = C_BG;
    endfunction

    task automatic check_frame(input [1:0] frame_mode, input integer left_y, right_y,
                               input [74:0] m = OBS_DEFAULT);
        integer n, col, line_no;
        reg [8:0] want;
        begin
            // Drive inputs on falling edges, away from the DUT's sampling edge.
            @(negedge clk);
            start=1; mode=frame_mode; p1y=left_y; p2y=right_y; obs=m;
            @(negedge clk);
            start=0;
            // Change inputs after start. The whole frame should use the saved values.
            mode=(frame_mode==MODE_P1_WIN) ? MODE_P2_WIN : MODE_P1_WIN;
            p1y=60; p2y=100;
            for (n=0; n<640*480; n=n+1) begin
                col=n%640; line_no=n/640;
                want=expected_colour(col,line_no,left_y,right_y,frame_mode,m);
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
            $display("PASS mode=%0d: 307200 pixels and one done pulse",frame_mode);
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        if ({plot,done,x,y} !== 0) $fatal(1,"Reset failed");
        resetn=1;
        check_frame(MODE_SCENE,160,360);
        check_frame(MODE_P1_WIN,160,360);
        check_frame(MODE_P2_WIN,160,360);

        // Interrupt a frame with reset, then verify a new drawing starts at (0,0).
        @(negedge clk); start=1;
        @(negedge clk); start=0;
        repeat (40) @(negedge clk);
        resetn=0;
        @(negedge clk);
        if ({plot,done,x,y} !== 0) $fatal(1,"Mid-frame reset failed");
        resetn=1;
        check_frame(MODE_SCENE,300,300);
        check_frame(MODE_SCENE,20,460,OBS_EDGE);
        $display("PASS tb_scene_drawer: normal scenes, both maps, both winner screens and reset recovery");
        $finish;
    end
endmodule
