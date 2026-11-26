`timescale 1ns / 1ps

// level_pkg: the layout of the level. drawcon uses it to draw the platforms,
// walls and enemies, and game_top uses it to collide with them and shoot them,
// so both always agree on where they are.
//
// The level is LEVEL_W pixels wide (five screens) and the camera scrolls along
// it. x is a position in the level (0 to LEVEL_W-1); y is measured from the top
// of one half of the screen (0-399). The floor of each half is at y 390.
//
// sim/standalone/level_check.py reads the two tables below directly, so after
// changing the level, run it to check the level can still be finished.
package level_pkg;

    localparam int LEVEL_W = 6400;   // five screens of 1280

    // Kinds of solid. Both are completely solid, from every side; they only
    // look different.
    localparam int PLATFORM = 0;   // grey
    localparam int WALL     = 1;   // brown: walls, buildings, ceilings, terrain

    // Which half something is in. BOTH is for things that exist at both points
    // in time. Whatever the half, a solid stops BOTH twins, because they share
    // one body; the half only decides where it is drawn.
    localparam int TOP    = 0;
    localparam int BOTTOM = 1;
    localparam int BOTH   = 2;

    // Packs one rectangle into 64 bits, so that each object fits on one line
    // of the tables below: kind (4 bits), half (4), x (16), y (12), width (16)
    // and height (12). y is the top edge, inside the half. Shifts are used
    // rather than bit-selects, which Icarus Verilog handles badly.
    function automatic logic [63:0] rect(input int kind, input int half, input int x,
                                         input int y, input int w, input int h);
        logic [63:0] r;
        r = kind;
        r = (r << 4)  | half;
        r = (r << 16) | x;
        r = (r << 12) | y;
        r = (r << 16) | w;
        r = (r << 12) | h;
        return r;
    endfunction

    // Reads one field back out of a packed rectangle
    function automatic int field(input logic [63:0] r, input int lsb, input int width);
        return (r >> lsb) & ((64'd1 << width) - 1);
    endfunction

    // Enemies are 64 x 64: a 32 x 32 picture drawn twice as big
    localparam int ENEMY_W   = 64;
    localparam int ENEMY_H   = 64;

    // An enemy: always 64 x 64, so just its half and top-left corner
    function automatic logic [63:0] at(input int half, input int x, input int y);
        return rect(0, half, x, y, ENEMY_W, ENEMY_H);
    endfunction

    // ---------------------------------------------------------------------
    // Platforms and walls: kind, half, x, y, width, height
    // ---------------------------------------------------------------------
    localparam int NUM_SOLID = 34;

    function automatic logic [63:0] solid(input int i);
        case (i)
            // Region 1: the Janus facility (0-1279)
             0: return rect(WALL,     BOTH,    320, 330, 192,  60);   // facility
             1: return rect(PLATFORM, BOTTOM,  712, 300,  96,  16);   // step to the first wall
             2: return rect(WALL,     TOP,     860, 230,  32, 160);   // first twin wall
             3: return rect(WALL,     BOTTOM,  980,  10, 200, 300);   // low ceiling over the enemy
            // Region 2: the crater (1280-2559)
             4: return rect(WALL,     BOTH,   1320, 280,  48, 110);   // crater rim
             5: return rect(WALL,     TOP,    1520,  10, 160, 290);   // crater overhang
             6: return rect(PLATFORM, BOTTOM, 1720, 300,  96,  16);   // crater step 1
             7: return rect(PLATFORM, TOP,    1860, 230,  96,  16);   // crater step 2
             8: return rect(PLATFORM, BOTTOM, 2000, 160,  96,  16);   // crater step 3
             9: return rect(WALL,     TOP,    2160, 130,  40, 260);   // crater exit wall
            // Region 3: the large building (2560-3839)
            10: return rect(WALL,     BOTH,   2700,  10,  24, 300);   // building left wall, door below
            11: return rect(PLATFORM, TOP,    2724, 290, 256,  16);   // floor 1, top half
            12: return rect(PLATFORM, BOTTOM, 2980, 290, 200,  16);   // floor 1, bottom half
            13: return rect(PLATFORM, TOP,    2852, 190, 200,  16);   // floor 2, top half
            14: return rect(PLATFORM, BOTTOM, 3052, 190, 224,  16);   // floor 2, bottom half
            15: return rect(PLATFORM, BOTTOM, 2724,  90, 228,  16);   // floor 3, bottom half
            16: return rect(PLATFORM, TOP,    2952,  90, 228,  16);   // floor 3, top half
            17: return rect(WALL,     BOTH,   3276, 150,  24, 240);   // building right wall
            // Region 4: the staircase and the great wall (3840-5119)
            18: return rect(PLATFORM, TOP,    3900, 320,  64,  16);   // stair 1
            19: return rect(PLATFORM, BOTTOM, 3992, 260,  64,  16);   // stair 2
            20: return rect(PLATFORM, TOP,    4084, 200,  64,  16);   // stair 3
            21: return rect(PLATFORM, BOTTOM, 4176, 140,  64,  16);   // stair 4
            22: return rect(PLATFORM, TOP,    4268,  90,  64,  16);   // stair 5
            23: return rect(WALL,     BOTH,   4380,  90,  32, 300);   // great wall
            24: return rect(WALL,     TOP,    4560,  10, 140, 300);   // tunnel ceiling
            25: return rect(PLATFORM, TOP,    4780, 300,  64,  16);   // step out of the tunnel
            26: return rect(WALL,     BOTTOM, 4880, 240,  40, 150);   // ruined tower 1
            27: return rect(WALL,     TOP,    4980, 270,  40, 120);   // ruined tower 2
            // Region 5: the arena (5120-6399)
            28: return rect(PLATFORM, BOTTOM, 5240, 300, 128,  16);   // arena 1
            29: return rect(PLATFORM, TOP,    5420, 230, 128,  16);   // arena 2
            30: return rect(PLATFORM, BOTTOM, 5600, 160, 128,  16);   // arena 3
            31: return rect(PLATFORM, TOP,    5800, 200, 128,  16);   // arena 4
            32: return rect(PLATFORM, BOTTOM, 5980, 150,  96,  16);   // arena 5
            33: return rect(WALL,     BOTH,   6120, 130, 268, 260);   // final dais
            default: return rect(PLATFORM, TOP, 0, 0, 0, 0);
        endcase
    endfunction

    // ---------------------------------------------------------------------
    // Enemies: half, x, y. Each must stand on the floor or on a solid in its
    // own half.
    // ---------------------------------------------------------------------
    localparam int NUM_ENEMY = 17;

    function automatic logic [63:0] enemy(input int i);
        case (i)
            // Region 1: the Janus facility (0-1279)
             0: return at(BOTTOM,   600, 326);   // first enemy
             1: return at(TOP,     1060, 326);   // under the other half's low ceiling
            // Region 2: the crater (1280-2559)
             2: return at(BOTTOM,  1440, 326);   // crater floor
             3: return at(BOTTOM,  1620, 326);   // under the other half's overhang
             4: return at(TOP,     1892, 166);   // guarding crater step 2
             5: return at(TOP,     2300, 326);   // where you land
            // Region 3: the large building (2560-3839)
             6: return at(BOTTOM,  3060, 226);   // floor 1
             7: return at(TOP,     2900, 126);   // floor 2
             8: return at(TOP,     3420, 326);   // outside the building
            // Region 4: the staircase and the great wall (3840-5119)
             9: return at(BOTTOM,  4176,  76);   // on stair 4
            10: return at(TOP,     4480, 326);   // where you land
            11: return at(BOTTOM,  4620, 326);   // in the tunnel
            // Region 5: the arena (5120-6399)
            12: return at(TOP,     5300, 326);   // arena floor
            13: return at(TOP,     5468, 166);   // on arena 2
            14: return at(BOTTOM,  5648,  96);   // on arena 3
            15: return at(TOP,     5848, 136);   // on arena 4
            16: return at(BOTTOM,  6240,  66);   // on the dais
            default: return at(TOP, 0, 0);
        endcase
    endfunction

    // ---------------------------------------------------------------------
    // Reading the tables. These are only ever called with constant arguments,
    // so they become fixed numbers in hardware.
    // ---------------------------------------------------------------------
    function automatic int solid_kind(input int i);
        return field(solid(i), 60, 4);
    endfunction

    function automatic int solid_half(input int i);
        return field(solid(i), 56, 4);
    endfunction

    // Left edge (the first pixel that is part of it)
    function automatic int solid_x0(input int i);
        return field(solid(i), 40, 16);
    endfunction

    // Right edge (the first pixel after it)
    function automatic int solid_x1(input int i);
        return field(solid(i), 40, 16) + field(solid(i), 12, 16);
    endfunction

    // Top edge, inside the half
    function automatic int solid_y0(input int i);
        return field(solid(i), 28, 12);
    endfunction

    // Bottom edge (the first line below it)
    function automatic int solid_y1(input int i);
        return field(solid(i), 28, 12) + field(solid(i), 0, 12);
    endfunction

    function automatic int enemy_half(input int i);
        return field(enemy(i), 56, 4);
    endfunction

    function automatic int enemy_x0(input int i);
        return field(enemy(i), 40, 16);
    endfunction

    function automatic int enemy_x1(input int i);
        return enemy_x0(i) + ENEMY_W;
    endfunction

    // Top edge, inside the half
    function automatic int enemy_y(input int i);
        return field(enemy(i), 28, 12);
    endfunction

endpackage
