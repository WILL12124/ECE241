module D_latch (Clk, D, Qa, Qb);
	input Clk, D;
	output Qa, Qb;
	wire R_g, S_g;
  assign R_g = ~(~D & Clk);
  assign S_g = ~(D & Clk);
  assign Qa = ~(S_g & Qb);
  assign Qb = ~(R_g & Qa);
endmodule

module part3 (SW, LEDR);
	input [1:0] SW;
	output [9:0] LEDR;
  wire Qm;
  
  D_latch master(.Clk(~SW[1]), .D(SW[0]), .Qa(Qm) , .Qb());
  D_latch slave(.Clk(SW[1]), .D(Qm), .Qa(LEDR[0]), .Qb());
  assign LEDR [9:1] = 0;
  
endmodule

