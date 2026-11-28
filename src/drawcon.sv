`timescale 1ns / 1ps

// drawcon: decides the colour of the pixel at (draw_x, draw_y) given the
// position of the twins and the camera.
//
// The screen is split into a top half and a bottom half, 1280 x 400 each. The
// twins share one position (blkpos_x, blkpos_y): x is a position in the level,
// y is measured inside a half, so the same block is drawn in both halves. Each
// platform, wall and enemy in level_pkg is drawn in its own half, or in both.
//
// The level is wider than the screen. cam_x is the level position shown at the
// left edge of the screen, so the pixel at screen x draw_x shows level position
// draw_x + cam_x. The white frame stays fixed on the screen; everything else
// scrolls behind it.
//
// The projectiles are drawn in both halves, like the twins. The health bar is
// fixed to the screen, in the top-left corner of the bottom half.
//
// The twins, enemies and projectiles are sprites: pictures stored in block RAM
// (sprite_rom), made from the art in sprites/art by sprites/sprite_convert.py.
// The top half is the past and the bottom half the future, so the twins and
// the enemies each have a past look and a future look.
//
// A block RAM gives its answer one clock cycle after it is asked, so for each
// sprite the address is worked out for the NEXT pixel (one to the right), and
// registered together with whether that pixel is inside the sprite. The
// answers then line up with the pixel being drawn. Everything else here is
// combinational, as before. The only pixel this cannot get right is the first
// of each row, which is always under the white frame.
module drawcon #(
    parameter int BORDER      = 10,
    parameter int BLK_SIZE    = 32,
    parameter int NUM_BULLETS = 10,
    parameter int BULLET_SIZE = 8
) (
    input  logic        clk,             // the pixel clock, for the sprite memories
    input  logic [12:0] blkpos_x,
    input  logic [9:0]  blkpos_y,
    input  logic        blk_visible,     // 0 while the twins blink
    input  logic        facing_left,     // flip the twins' sprites
    input  logic [4:0]  past_frame,      // which picture the past twin shows (sprites/player.txt)
    input  logic [4:0]  future_frame,    // which picture the future twin shows
    input  logic [1:0]  enemy_frame,     // enemies' animation step, 0-3
    input  logic [2:0]  bullet_frame,    // projectiles' animation step, 0-7
    input  logic [12:0] cam_x,
    input  logic [NUM_BULLETS-1:0]       bullet_active,
    input  logic [NUM_BULLETS-1:0]       bullet_left,     // flying left: flip the sprite
    input  logic [NUM_BULLETS-1:0][12:0] bullet_x,
    input  logic [NUM_BULLETS-1:0][9:0]  bullet_y,
    input  logic [level_pkg::NUM_ENEMY-1:0] enemy_alive,
    input  logic [level_pkg::NUM_ENEMY-1:0] enemy_hit,   // shot once already
    input  logic [6:0]  health,
    input  logic [10:0] draw_x,
    input  logic [9:0]  draw_y,
    output logic [3:0]  r,
    output logic [3:0]  g,
    output logic [3:0]  b
);

    import level_pkg::*;

    localparam int SCREEN_W = 1280;
    localparam logic [9:0] HALF_H = 10'd400;   // each half is 1280 x 400
    localparam int PAST_HALF = TOP;            // the top half shows the past

    localparam logic [11:0] TRANSPARENT = 12'hF0F;   // sprite pixels never drawn

    // Which half is being drawn, and the y position inside that half (0-399).
    // Both halves use the same coordinates, so the twins appear in the same spot.
    logic       in_bottom;
    logic [9:0] half_y;
    assign in_bottom = (draw_y >= HALF_H);
    assign half_y    = in_bottom ? (draw_y - HALF_H) : draw_y;

    // The position in the level that this pixel shows
    logic [12:0] world_x;
    assign world_x = draw_x + cam_x;

    // The position in the level two pixels ahead. Each memory lookup is split
    // over two clock cycles so that neither step is too slow for the 83 MHz
    // pixel clock: in the first cycle the address is worked out for the pixel
    // two ahead and stored in a register; in the second the memory reads it.
    // The colour then arrives just as that pixel is drawn. Whether the pixel
    // is inside the sprite is delayed by two registers to match.
    logic [12:0] next_x;
    assign next_x = world_x + 13'd2;

    logic [3:0] bg_r, bg_g, bg_b;

    // Health bar: 2 pixels per point of health, inside a 2-pixel outline, in the
    // top-left corner of the bottom half. It is fixed on the screen, like the frame.
    localparam int HUD_X = 20;    // screen x of its left edge
    localparam int HUD_Y = 20;    // half y of its top edge
    localparam int HUD_W = 204;   // 2 * 100 health, plus the outline
    localparam int HUD_H = 16;
    logic in_hud;         // anywhere in the health bar, including the outline
    logic in_hud_inner;   // inside the outline
    logic in_hud_fill;    // the part showing health that is left
    assign in_hud       = in_bottom && draw_x >= HUD_X && draw_x < HUD_X + HUD_W &&
                          half_y >= HUD_Y && half_y < HUD_Y + HUD_H;
    assign in_hud_inner = draw_x >= HUD_X + 2 && draw_x < HUD_X + HUD_W - 2 &&
                          half_y >= HUD_Y + 2 && half_y < HUD_Y + HUD_H - 2;
    assign in_hud_fill  = draw_x < HUD_X + 2 + 2 * health;

    // The white frame within BORDER pixels of the edge of each half. It is fixed
    // on the screen, so it is worked out from the screen position, not the level.
    logic in_frame;
    assign in_frame = draw_x < BORDER || draw_x >= SCREEN_W - BORDER ||
                      half_y < BORDER || half_y >= HALF_H - BORDER;

    // Tiles: platforms and walls are filled with a repeating 32 x 32 picture,
    // red brick and dark brick in the past, steel panels and dark steel
    // in the future. The tile is fixed to the LEVEL, not the screen (column =
    // level x mod 32, row = half y mod 32), so the bricks scroll with the level.
    // Each memory word holds the wall colour and the platform colour for the
    // same spot side by side, so the word can be fetched before knowing which
    // kind of solid the pixel is in. Like the sprites, the memory is asked
    // about the pixel two ahead and answers as that pixel is drawn.
    logic        tile_future;
    logic [10:0] tile_addr, tile_addr_q;
    logic [23:0] tile_word;
    logic [11:0] wall_colour, plat_colour;
    assign tile_future = in_bottom != (PAST_HALF == BOTTOM);
    assign tile_addr   = {tile_future, half_y[4:0], next_x[4:0]};   // half*1024 + row*32 + column

    always_ff @(posedge clk)
        tile_addr_q <= tile_addr;   // cycle 1: the address

    sprite_rom #(.WORDS(2048), .WIDTH(24), .FILE("tiles.mem")) u_tile_rom (   // cycle 2: the read
        .clk(clk), .addr(tile_addr_q), .data(tile_word));

    assign wall_colour = tile_word[23:12];
    assign plat_colour = tile_word[11:0];

    // Background: a picture from block RAM, a city at dusk in the past and a
    // neon city at night in the future. It is 256 x 100 pixels, drawn 4 times as
    // big (each picture pixel covers 4 x 4 screen pixels), so the position in
    // the picture is the screen position / 4: just drop the 2 lowest bits. It
    // repeats every 1024 pixels from left to right (the column wraps around at
    // 256 by itself), and moves at half the camera's speed, so it looks further
    // away than the level (parallax). Like the tiles, the address is worked out
    // for the pixel two ahead and registered, then the memory is read.
    logic [12:0] bg_x;
    logic [15:0] bg_addr, bg_addr_q;
    logic [11:0] bg_colour;
    assign bg_x    = draw_x + 13'd2 + (cam_x >> 1);
    assign bg_addr = {tile_future, half_y[8:2], bg_x[9:2]};   // half*32768 + row*256 + column

    always_ff @(posedge clk)
        bg_addr_q <= bg_addr;

    sprite_rom #(.WORDS(65536), .FILE("backgrounds.mem")) u_bg_rom (
        .clk(clk), .addr(bg_addr_q), .data(bg_colour));

    assign {bg_r, bg_g, bg_b} = bg_colour;

    // Platforms and walls, each drawn in its own half, or in both.
    // The generate loop builds one set of comparators per solid, all working at
    // once. Each solid's edges are constants, worked out from level_pkg when the
    // design is built.
    logic [NUM_SOLID-1:0] on_plat, on_wall;
    for (genvar i = 0; i < NUM_SOLID; i++) begin : g_solid
        localparam int  X0      = solid_x0(i);
        localparam int  X1      = solid_x1(i);
        localparam int  Y0      = solid_y0(i);
        localparam int  Y1      = solid_y1(i);
        localparam bit  IS_WALL = solid_kind(i) == WALL;
        localparam bit  IN_TOP  = solid_half(i) != BOTTOM;   // TOP or BOTH
        localparam bit  IN_BOT  = solid_half(i) != TOP;      // BOTTOM or BOTH
        logic here;
        assign here = (in_bottom ? IN_BOT : IN_TOP) &&
                      world_x >= X0 && world_x < X1 && half_y >= Y0 && half_y < Y1;
        assign on_wall[i] = here && IS_WALL;
        assign on_plat[i] = here && !IS_WALL;
    end

    // ---------------------------------------------------------------------
    // Sprites. Each one works the same way: for the pixel two ahead, find
    // which object (if any) covers it, and the row and column inside that
    // object's picture; register the address; look up the colour; and delay
    // "inside" by two registers alongside, so both describe the pixel being
    // drawn two cycles later.
    // ---------------------------------------------------------------------

    // The twins: 32 x 32 pictures drawn twice as big (64 x 64 on screen), the
    // past twin in the past half and the future twin in the other. Mirrored
    // when facing left. Twice as big: each picture pixel covers 2 x 2 screen
    // pixels, so the position inside the picture is the screen offset / 2.
    logic        tw_next;        // the next pixel is inside the twins
    logic [4:0]  tw_col, tw_row; // and where inside their picture
    logic [4:0]  tw_frame;
    logic [14:0] tw_addr, tw_addr_q;
    logic [11:0] tw_colour;
    logic        tw_next_q;      // the same, one cycle later
    logic        tw_here;        // the pixel being drawn is inside the twins
    logic [12:0] tw_dx;
    logic [9:0]  tw_dy;

    assign tw_dx    = next_x - blkpos_x;
    assign tw_dy    = half_y - blkpos_y;
    assign tw_next  = blk_visible && next_x >= blkpos_x && next_x < blkpos_x + BLK_SIZE &&
                      half_y >= blkpos_y && half_y < blkpos_y + BLK_SIZE;
    assign tw_col   = facing_left ? 5'd31 - tw_dx[5:1] : tw_dx[5:1];   // offset / 2
    assign tw_row   = tw_dy[5:1];
    assign tw_frame = (in_bottom == (PAST_HALF == BOTTOM)) ? past_frame : future_frame;
    assign tw_addr  = {tw_frame, tw_row, tw_col};   // frame*1024 + row*32 + column

    sprite_rom #(.WORDS(27648), .FILE("player.mem")) u_player_rom (
        .clk(clk), .addr(tw_addr_q), .data(tw_colour));

    always_ff @(posedge clk) begin
        tw_addr_q <= tw_addr;
        tw_next_q <= tw_next;
        tw_here   <= tw_next_q;
    end

    // Enemies: 32 x 32 pictures drawn twice as big, an alien knight in the
    // future and a rival detective in the past. Each enemy is drawn only in
    // its own half while alive, faces the twins, and is darker once it has been shot. One memory
    // serves all of them, because enemies never overlap: the first one found
    // at the next pixel is the one drawn.
    logic [NUM_ENEMY-1:0] en_next_each;
    for (genvar i = 0; i < NUM_ENEMY; i++) begin : g_enemy
        localparam int X0     = enemy_x0(i);
        localparam int Y0     = enemy_y(i);
        localparam bit IN_BOT = enemy_half(i) == BOTTOM;
        assign en_next_each[i] = enemy_alive[i] && in_bottom == IN_BOT &&
                                 next_x >= X0 && next_x < X0 + ENEMY_W &&
                                 half_y >= Y0 && half_y < Y0 + ENEMY_H;
    end

    int          en_dx, en_dy;   // the next pixel, relative to the chosen enemy
    logic        en_flip, en_past, en_wounded;
    always_comb begin
        en_dx      = 0;
        en_dy      = 0;
        en_flip    = 1'b0;
        en_past    = 1'b0;
        en_wounded = 1'b0;
        for (int i = NUM_ENEMY - 1; i >= 0; i--) begin
            if (en_next_each[i]) begin
                en_dx      = next_x - enemy_x0(i);
                en_dy      = half_y - enemy_y(i);
                en_flip    = blkpos_x < enemy_x0(i);   // the twins are to its left
                en_past    = enemy_half(i) == PAST_HALF;
                en_wounded = enemy_hit[i];
            end
        end
    end

    logic        en_next;
    logic [4:0]  en_col, en_row;
    logic [12:0] en_addr, en_addr_q;
    logic [11:0] en_colour;
    logic        en_next_q, en_wounded_q;
    logic        en_here, en_wounded_here;
    assign en_next = en_next_each != '0;
    assign en_col  = en_flip ? 5'd31 - (en_dx >> 1) : en_dx >> 1;   // offset / 2
    assign en_row  = en_dy >> 1;
    assign en_addr = {en_past, enemy_frame, en_row, en_col};   // frames 0-3 future, 4-7 past

    sprite_rom #(.WORDS(8192), .FILE("enemy.mem")) u_enemy_rom (
        .clk(clk), .addr(en_addr_q), .data(en_colour));

    always_ff @(posedge clk) begin
        en_addr_q       <= en_addr;
        en_next_q       <= en_next;
        en_wounded_q    <= en_wounded;
        en_here         <= en_next_q;
        en_wounded_here <= en_wounded_q;
    end

    // Projectiles: a 32 x 16 fireball picture, drawn twice as big (64 x 32),
    // around each 8 x 8 projectile, in
    // both halves, with its head at the front of the projectile. Mirrored when
    // flying left. Again one memory serves all of them.
    int   bu_dx, bu_dy;
    logic bu_next, bu_flip;
    always_comb begin
        int px, py, sx, sy;   // signed: a fireball near x = 0 can start left of it
        px      = next_x;
        py      = half_y;
        bu_dx   = 0;
        bu_dy   = 0;
        bu_next = 1'b0;
        bu_flip = 1'b0;
        for (int i = NUM_BULLETS - 1; i >= 0; i--) begin
            sx = bullet_x[i];
            sy = bullet_y[i];
            if (!bullet_left[i]) sx = sx + BULLET_SIZE - 64;   // head at the front
            sy = sy + BULLET_SIZE / 2 - 16;                    // centred on the projectile
            if (bullet_active[i] && px >= sx && px < sx + 64 && py >= sy && py < sy + 32) begin
                bu_next = 1'b1;
                bu_dx   = px - sx;
                bu_dy   = py - sy;
                bu_flip = bullet_left[i];
            end
        end
    end

    logic [4:0]  bu_col;
    logic [3:0]  bu_row;
    logic [11:0] bu_addr, bu_addr_q;
    logic [11:0] bu_colour;
    logic        bu_next_q;
    logic        bu_here;
    assign bu_col  = bu_flip ? 5'd31 - (bu_dx >> 1) : bu_dx >> 1;   // offset / 2
    assign bu_row  = bu_dy >> 1;
    assign bu_addr = {bullet_frame, bu_row, bu_col};   // frame*512 + row*32 + column

    sprite_rom #(.WORDS(4096), .FILE("bullet.mem")) u_bullet_rom (
        .clk(clk), .addr(bu_addr_q), .data(bu_colour));

    always_ff @(posedge clk) begin
        bu_addr_q <= bu_addr;
        bu_next_q <= bu_next;
        bu_here   <= bu_next_q;
    end

    // A sprite shows at this pixel if the pixel is inside it and its picture
    // is not transparent there
    logic show_twins, show_enemy, show_bullet;
    assign show_twins  = tw_here && tw_colour != TRANSPARENT;
    assign show_enemy  = en_here && en_colour != TRANSPARENT;
    assign show_bullet = bu_here && bu_colour != TRANSPARENT;

    // An enemy shot once is drawn at half brightness: each colour shifted right
    logic [11:0] en_dimmed;
    assign en_dimmed = {1'b0, en_colour[11:9], 1'b0, en_colour[7:5], 1'b0, en_colour[3:1]};

    // Layers, front to back: the health bar, twins, the frame, projectiles,
    // enemies, walls, platforms, then the background. The frame is in front of
    // the level so the level slides in and out behind it. Where a layer has
    // nothing at this pixel, the next layer shows through.
    always_comb begin
        if (in_hud) begin
            if (!in_hud_inner) begin
                r = 4'hC;   // outline
                g = 4'hC;
                b = 4'hC;
            end else if (in_hud_fill) begin
                r = 4'h2;   // health left
                g = 4'hC;
                b = 4'h2;
            end else begin
                r = 4'h5;   // health lost
                g = 4'h1;
                b = 4'h1;
            end
        end else if (show_twins) begin
            {r, g, b} = tw_colour;
        end else if (in_frame) begin
            r = 4'hF;
            g = 4'hF;
            b = 4'hF;
        end else if (show_bullet) begin
            {r, g, b} = bu_colour;
        end else if (show_enemy) begin
            {r, g, b} = en_wounded_here ? en_dimmed : en_colour;
        end else if (on_wall != '0) begin
            {r, g, b} = wall_colour;
        end else if (on_plat != '0) begin
            {r, g, b} = plat_colour;
        end else begin
            r = bg_r;
            g = bg_g;
            b = bg_b;
        end
    end

endmodule
