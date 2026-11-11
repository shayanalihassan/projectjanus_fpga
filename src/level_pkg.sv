`timescale 1ns / 1ps

// level_pkg: the layout of the level. drawcon uses it to draw the platforms and
// walls, and game_top uses it to land on them and bump into them, so both always
// agree on where they are.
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

    // Walls: brown pillars standing on the floor of one half. If a wall in
    // EITHER half is in the way, both twins stop. They are too tall to jump over
    // from the floor, so the way past each one is along the platforms. The twins
    // can also stand on top of a wall.
    localparam int NUM_WALL = 3;
    localparam int WALL_W   = 24;     // width of every wall, in pixels

    // Which half wall i stands in: 0 = top half, 1 = bottom half
    function automatic int wall_half(input int i);
        case (i)
            0:       return 1;
            1:       return 0;
            default: return 1;
        endcase
    endfunction

    // Left edge of wall i. Each one stands in a gap between two platforms.
    function automatic int wall_x0(input int i);
        case (i)
            0:       return 760;
            1:       return 1800;
            default: return 2840;
        endcase
    endfunction

    // Right edge of wall i (the first pixel after it)
    function automatic int wall_x1(input int i);
        return wall_x0(i) + WALL_W;
    endfunction

    // Top of wall i, measured from the top of its half. The wall goes from
    // here down to the floor.
    function automatic int wall_y(input int i);
        case (i)
            0:       return 220;
            1:       return 240;
            default: return 200;
        endcase
    endfunction

endpackage
