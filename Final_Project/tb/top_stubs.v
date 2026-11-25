// top_stubs: 只给 tb_graph_war_top 用的仿真替身，不要加进 Quartus
//
// vga_adapter：课程的 adapter 用了 altsyncram 和 PLL，普通仿真器跑不了。
//              这里换成一个 640x480 的数组 fb，记录每一次写入，testbench 可以直接读 fb 检查画面。
// PS2_Controller：课程 IP 还没放进 repo。这里用 task send_byte 模拟“收到一个 byte”。
// port 名和参数名都和真的模块一样，所以 graph_war_top 不用改。
`timescale 1ns/1ps

module vga_adapter #(
    parameter RESOLUTION = "640x480",
    parameter COLOR_DEPTH = 9,
    parameter BACKGROUND_IMAGE = ""
) (
    input resetn, clock,
    input [8:0] color,
    input [9:0] x, input [8:0] y,
    input write,
    output [7:0] VGA_R, VGA_G, VGA_B,
    output VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK
);
    reg [8:0] fb [0:307199];
    integer writes = 0, bad_writes = 0, i;
    initial for (i = 0; i < 307200; i = i + 1) fb[i] = 9'd0;

    always @(posedge clock) if (write) begin
        writes = writes + 1;
        if (x > 639 || y > 479) bad_writes = bad_writes + 1;
        else fb[y * 640 + x] <= color;
    end

    function [8:0] pixel(input integer px, input integer py);
        pixel = fb[py * 640 + px];
    endfunction

    assign {VGA_R, VGA_G, VGA_B} = 24'd0;
    assign {VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK} = 5'd0;
endmodule

module PS2_Controller #(
    parameter INITIALIZE_MOUSE = 0
) (
    input CLOCK_50, reset,
    input [7:0] the_command, input send_command,
    inout PS2_CLK, PS2_DAT,
    output command_was_sent, error_communication_timed_out,
    output reg [7:0] received_data,
    output reg received_data_en
);
    assign command_was_sent = 1'b0;
    assign error_communication_timed_out = 1'b0;
    initial begin received_data = 8'h00; received_data_en = 1'b0; end

    // 模拟收到一个 byte：received_data_en 高 1 个 cycle，然后隔一段时间
    task send_byte(input [7:0] value);
        begin
            @(negedge CLOCK_50);
            received_data = value;
            received_data_en = 1'b1;
            @(negedge CLOCK_50);
            received_data_en = 1'b0;
            repeat (20) @(negedge CLOCK_50);
        end
    endtask
endmodule
