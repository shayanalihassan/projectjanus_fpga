`timescale 1ns / 1ps

// level_pkg: the layout of the level. drawcon uses it to draw the platforms and
// game_top uses it to land on them, so both always agree on where they are.
//
// The level is LEVEL_W pixels wide (three screens) and the camera scrolls along
// it. x is a position in the level (0 to LEVEL_W-1); y is measured from the top
// of one half of the screen (0-399).
package level_pkg;

    localparam int LEVEL_W  = 3840;   // three screens of 1280
    localparam int NUM_PLAT = 12;     // number of platforms
    localparam int PLAT_W   = 160;    // width of every platform, in pixels
    localparam int PLAT_H   = 16;     // thickness of every platform, in pixels

    // Platforms alternate between the halves: even ones in the top half, odd
    // ones in the bottom half, so the path keeps switching between the twins.
    // Returns 0 for the top half, 1 for the bottom half.
    function automatic int plat_half(input int i);
        return i % 2;
    endfunction

    // Left edge of platform i (the first pixel that is part of it). Platforms
    // are 260 pixels apart: 160 of platform, then a 100 pixel gap.
    function automatic int plat_x0(input int i);
        return 300 + 260 * i;
    endfunction

    // Right edge of platform i (the first pixel after it)
    function automatic int plat_x1(input int i);
        return plat_x0(i) + PLAT_W;
    endfunction

    // Top edge of platform i, measured from the top of its half. Each one is at
    // most 80 pixels above the one before, and a jump is 120 pixels high.
    function automatic int plat_y(input int i);
        case (i)
            0:       return 280;
            1:       return 200;
            2:       return 120;
            3:       return 160;
            4:       return 200;
            5:       return 140;
            6:       return 220;
            7:       return 280;
            8:       return 200;
            9:       return 120;
            10:      return 180;
            default: return 240;
        endcase
    endfunction

endpackage
