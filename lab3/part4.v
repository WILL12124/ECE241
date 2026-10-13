module D_latch (clk, D, Q, Q_);
	input clk, D;
	output reg Q;
    output Q_;

	always @(*) begin
        if (clk==1) begin
            Q=D;
        end
    end


    assign Q_ = ~Q;

endmodule

module D_flipFlop (D, clk, Q, Q_);
    input D, clk;
    output Q, Q_;
    wire Qm;
  
    D_latch master(.clk(~clk), .D(D), .Q(Qm) , .Q_());
    D_latch slave(.clk(clk), .D(Qm), .Q(Q), .Q_(Q_));
  
endmodule


module part4 (D, clk, Qa, Qa_, Qb, Qb_, Qc, Qc_);
    input D, clk;
    output Qa, Qa_, Qb, Qb_, Qc, Qc_;

    D_latch L1 (clk, D, Qa, Qa_);
    D_flipFlop F1 (D, clk, Qb, Qb_);
    D_flipFlop F2 (D, ~clk, Qc, Qc_);

endmodule
