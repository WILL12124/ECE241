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
            KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_ENTER,
            KEY_TAB, KEY_MINUS, KEY_BKSP: supported_key = 1;  // Tab = next field, - = sign, Backspace = clear
            default: supported_key = 0;
        endcase
    end

    always @(posedge clk) begin
        key_ev <= 0; //assume no new key is pressed, so set key_ev to 0
        if (!resetn) begin // if resetn is low, reset the decoder
            breaking <= 0;
            held <= 0;
        end 
        else if (byte_en) begin // only process when a new byte is available provided by the ps2 controller
            case (byte_in)// look at the incoming byte
                PS2_BREAK: breaking <= 1; // The next code is a release since release a key will output F0 and the key itself.
                default: begin
                    if (supported_key) begin // only process the supported keys
                        if (breaking) // after the F0 the newkey is released and we can accept the next key, so we reset the held flag
                            held <= 0;
                        else if (!held) begin // accept the new key only if the previous key has been released (process when the held is )
                            held <= 1;
                            key_code <= byte_in; // set the current key to byte_in
                            key_ev <= 1; // key is pressed, so set key_ev to 1
                        end
                    end
                    breaking <= 0; // reset the breaking flag since we have processed the key
                end
            endcase
        end
    end
endmodule
