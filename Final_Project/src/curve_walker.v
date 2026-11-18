
module curve_walker (
    input  clk, resetn,
    input  tick,
    input  state_calc,
    input  signed [15:0] y_int,   // signed
    output eval_init, eval_step, // combinationl logic
    output reg [8:0] x,
    output reg running// if is running
); 

    reg in_prev;


    always @(posedge clk) begin
        if (!resetn) 
            in_prev <= 0;
        else
            in_prev <= state_calc; //store prev
    end

    // edge detection
    assign eval_init = state_calc & ~in_prev;

    assign eval_step = running & tick;

    wire out_of_range = (x == 9'd319) || (y_int > 16'sd240) || (y_int < -16'sd240); //sd: signed decimal

    always @(posedge clk) begin
        if (!resetn) begin
            running <= 0;
            x <= 0;
        end else if (eval_init) begin //start new
            running <= 1;
            x <= 0;
        end else if (out_of_range) begin
            running <= 0;
        end else if (eval_step) begin
            x <= x + 1;
        end
    end
endmodule
