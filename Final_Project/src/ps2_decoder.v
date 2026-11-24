// PS/2 Set 2. Connect byte_in and byte_en to received_data and received_data_en.
// Sample key_code and key_ext when key_ev is high. resetn is synchronous, active low.
module ps2_decoder (
    input clk, input resetn,
    input [7:0] byte_in, input byte_en,
    output reg [7:0] key_code,
    output key_ext, output reg key_ev
);
    `include "params.vh"
    reg breaking;
    reg held;  // Release the current key before entering the next one.
    reg supported_key;
    assign key_ext = 1'b0;  // Kept at zero for the existing top-module connection.

    always @(*) begin
        case (byte_in)
            KEY_0, KEY_1, KEY_2, KEY_3, KEY_4,
            KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_ENTER: supported_key = 1;
            default: supported_key = 0;
        endcase
    end

    always @(posedge clk) begin
        key_ev <= 0;
        if (!resetn) begin
            breaking <= 0;
            held <= 0;
        end 
        else if (byte_en) begin
            case (byte_in)
                PS2_BREAK: breaking <= 1; // The next code is a release.
                default: begin
                    if (supported_key) begin
                        if (breaking)
                            held <= 0;
                        else if (!held) begin
                            held <= 1;
                            key_code <= byte_in;
                            key_ev <= 1;
                        end
                    end
                    breaking <= 0;
                end
            endcase
        end
    end
endmodule
