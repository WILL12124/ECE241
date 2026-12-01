// 36 columns per row: 33 icon pixels plus 3 transparent padding pixels.
// Pikachu occupies rows 0..32 and Gengar occupies rows 33..65.
module player_sprite (
    input clk, visible, player,
    input [5:0] col, row,
    output opaque,
    output [8:0] colour
);
    wire [11:0] atlas_row = (player ? 12'd33 : 12'd0) + row;
    // Outside either icon, read a transparent padding pixel.
    wire [11:0] address = visible ? atlas_row * 12'd36 + col : 12'd35;
    assign opaque = colour != 9'h1C7; // magenta transparency key

    altsyncram #(
        .operation_mode("ROM"),
        .intended_device_family("Cyclone V"),
        .width_a(9), .widthad_a(12), .numwords_a(2376),
        .outdata_reg_a("UNREGISTERED"),
        .clock_enable_input_a("BYPASS"), .clock_enable_output_a("BYPASS"),
        .init_file("player_sprites.mif")
    ) sprite_rom (
        .clock0(clk), .clocken0(1'b1), .aclr0(1'b0),
        .address_a(address), .q_a(colour),
        .wren_a(1'b0), .rden_a(1'b1), .data_a(9'd0)
    );
endmodule
