// 400 ticks per second (N = 125_000)
// when instatiate use: RATE_N：rate_div #(.N(RATE_N)) ...；in simulation use: #(.N(4))
// N>=2
module rate_div #(
    parameter N = 125_000 
) (
    input clk,
    input resetn,
    output reg tick
);
    // bit width change with N, use log
    reg [$clog2(N)-1:0] count;

    always @(posedge clk) begin
        tick <= 1'b0;
        if (!resetn) begin
            count <= 0;
        end
        else if (count == N - 1) begin 
            tick  <= 1'b1;     
            count <= 0; 
        end
        else begin
            count <= count + 1'b1;
        end
    end

endmodule
