// PS/2 Set 2. Connect byte_in and byte_en to received_data and received_data_en.
// Sample key_code and key_ext when key_ev is high. resetn is synchronous, active low.
module ps2_decoder (
    input clk, input resetn,
    input [7:0] byte_in, input byte_en,
    output reg [7:0] key_code,
    output reg key_ext, output reg key_ev
);
    `include "params.vh"
    reg breaking, ext;
    reg held_valid;
    always @(posedge clk) begin
        key_ev <= 0; // new press is 0 
        if (!resetn) begin // reset the decoder
            breaking <= 0; // ignore any ongoing sequence, including BREAK, EXT, and the held key.
            ext <= 0;
            held_valid <= 0;
        end 
        else begin
            if (byte_en) begin// only process when a new byte is available provided by the ps2 controller
                if (breaking) begin
                    if (held_valid && byte_in == key_code && ext == key_ext)
                        held_valid <= 0;
                        breaking <= 0;
                        ext <= 0;
                end 
                else if (byte_in == PS2_EXT) begin
                    ext <= 1;
                end 
                else if (byte_in == PS2_BREAK) begin
                    breaking <= 1;
                end 
                else begin
                    if (!held_valid || byte_in != key_code || ext != key_ext) begin
                        key_code <= byte_in;
                        key_ext <= ext;
                        key_ev <= 1;
                        held_valid <= 1;
                    end
                    ext <= 0;
                end
            end
        end
    end
endmodule
