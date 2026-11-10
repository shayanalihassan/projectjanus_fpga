`timescale 1ns / 1ps

// level_pkg: the layout of the level. drawcon uses it to draw the platforms and
// game_top uses it to land on them, so both always agree on where they are.
// All coordinates are inside one half of the screen: x 0-1279, y 0-399.
package level_pkg;

    localparam int NUM_PLAT = 3;    // number of platforms
    localparam int PLAT_H   = 16;   // thickness of every platform, in pixels

    // Which half platform i belongs to: 0 = top half, 1 = bottom half
    function automatic int plat_half(input int i);
        case (i)
            0:       return 0;
            1:       return 1;
            default: return 0;
        endcase
    endfunction

    // Left edge of platform i (the first pixel that is part of it)
    function automatic int plat_x0(input int i);
        case (i)
            0:       return 300;
            1:       return 560;
            default: return 820;
        endcase
    endfunction

    // Right edge of platform i (the first pixel after it)
    function automatic int plat_x1(input int i);
        case (i)
            0:       return 460;
            1:       return 720;
            default: return 980;
        endcase
    endfunction

    // Top edge of platform i, measured from the top of its half
    function automatic int plat_y(input int i);
        case (i)
            0:       return 280;
            1:       return 200;
            default: return 120;
        endcase
    endfunction

endpackage
