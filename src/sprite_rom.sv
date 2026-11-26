`timescale 1ns / 1ps

// sprite_rom: a read-only memory holding sprite pictures, one 12-bit colour
// (4 bits each of red, green and blue) per word, or several colours side by
// side in a wider word (the tile memory holds two). It is the code-based way of
// making a sprite memory that the course's sprite guide mentions, instead of
// the Block Memory Generator: the rom_style attribute tells Vivado to build it
// from block RAM, and $readmemh fills it from a .mem file made by
// sprites/sprite_convert.py.
//
// The read is synchronous, like any block RAM: the colour for an address
// appears one clock cycle after the address. drawcon allows for this by asking
// for the NEXT pixel's colour, so that it arrives just as that pixel is drawn.
//
// In Vivado, add the .mem file to the project as a design source, so that it
// is found by name.
module sprite_rom #(
    parameter int WORDS = 1024,          // number of pixels stored
    parameter int WIDTH = 12,            // bits per word: one 12-bit colour
    parameter     FILE  = "sprite.mem"   // made by sprites/sprite_convert.py
) (
    input  logic                     clk,
    input  logic [$clog2(WORDS)-1:0] addr,
    output logic [WIDTH-1:0]         data
);

    (* rom_style = "block" *) logic [WIDTH-1:0] mem [WORDS];

    initial $readmemh(FILE, mem);

    always_ff @(posedge clk)
        data <= mem[addr];

endmodule
