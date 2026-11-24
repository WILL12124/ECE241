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
    reg [7:0] held;
    reg held_ext, held_valid;
    always @(posedge clk) begin
        if (!resetn) begin
            breaking <= 1'b0;
            ext <= 1'b0;
            held <= 0;
            held_ext <= 1'b0;
            held_valid <= 1'b0;
            key_code <= 0;
            key_ext <= 1'b0;
            key_ev <= 1'b0;
        end else begin
            key_ev <= 1'b0;
            if (byte_en) begin
                if (breaking) begin
                    if (held_valid && byte_in == held && ext == held_ext)
                        held_valid <= 1'b0;
                    breaking <= 1'b0;
                    ext <= 1'b0;
                end else if (byte_in == PS2_EXT) begin
                    ext <= 1'b1;
                end else if (byte_in == PS2_BREAK) begin
                    breaking <= 1'b1;
                end else begin
                    if (!held_valid || byte_in != held || ext != held_ext) begin
                        key_code <= byte_in;
                        key_ext <= ext;
                        key_ev <= 1'b1;
                        held <= byte_in;
                        held_ext <= ext;
                        held_valid <= 1'b1;
                    end
                    ext <= 1'b0;
                end
            end
        end
    end
endmodule
