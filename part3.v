module FA( a, b, cin, s, cout);
  input a,b,cin;
  output s, cout;
  
  assign cout = (a&b)|(cin&a)|(cin&b);
  assign s = cin^a^b;
  
endmodule

module part3(SW, LEDR);
  input [8:0] SW;
  output [4:0] LEDR;
  
  wire c1,c2,c3;
  
  FA bit0(.a(SW[4]), .b(SW[0]), .cin(SW[8]), .s(LEDR[0]), .cout(c1));
  FA bit1(.a(SW[5]), .b(SW[1]), .cin(c1), .s(LEDR[1]), .cout(c2));
  FA bit2(.a(SW[6]), .b(SW[2]), .cin(c2), .s(LEDR[2]), .cout(c3));
  FA bit3(.a(SW[7]), .b(SW[3]), .cin(c3), .s(LEDR[3]), .cout(LEDR[4]));
  
endmodule


