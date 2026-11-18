`timescale 1ns / 1ps

// drawcon: decides the colour of the pixel at (draw_x, draw_y) given the
// position of the twins and the camera. Purely combinational.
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
module drawcon #(
    parameter int BORDER      = 10,
    parameter int BLK_SIZE    = 32,
    parameter int NUM_BULLETS = 10,
    parameter int BULLET_SIZE = 8
) (
    input  logic [12:0] blkpos_x,
    input  logic [9:0]  blkpos_y,
    input  logic        blk_visible,     // 0 while the twins blink
    input  logic [12:0] cam_x,
    input  logic [NUM_BULLETS-1:0]       bullet_active,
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

    // Which half is being drawn, and the y position inside that half (0-399).
    // Both halves use the same coordinates, so the twins appear in the same spot.
    logic       in_bottom;
    logic [9:0] half_y;
    assign in_bottom = (draw_y >= HALF_H);
    assign half_y    = in_bottom ? (draw_y - HALF_H) : draw_y;

    // The position in the level that this pixel shows
    logic [12:0] world_x;
    assign world_x = draw_x + cam_x;

    logic [3:0] bg_r, bg_g, bg_b;
    logic [3:0] blk_r, blk_g, blk_b;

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

    // Background: navy with a small dot every 64 pixels. The dots belong to the
    // level, so they scroll and show that the camera is moving.
    logic on_dot;
    assign on_dot = (world_x[5:1] == 5'd16) && (half_y[5:1] == 5'd16);
    always_comb begin
        if (on_dot) begin
            bg_r = 4'h3;
            bg_g = 4'h4;
            bg_b = 4'h8;
        end else begin
            bg_r = 4'h1;
            bg_g = 4'h2;
            bg_b = 4'h5;
        end
    end

    // Platforms (grey) and walls (brown), each drawn in its own half, or in both.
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

    // Enemies: red, darker once shot, each drawn only in its own half while alive
    logic [NUM_ENEMY-1:0] on_enemy;
    for (genvar i = 0; i < NUM_ENEMY; i++) begin : g_enemy
        localparam int X0     = enemy_x0(i);
        localparam int Y0     = enemy_y(i);
        localparam bit IN_BOT = enemy_half(i) == BOTTOM;
        assign on_enemy[i] = enemy_alive[i] && in_bottom == IN_BOT &&
                             world_x >= X0 && world_x < X0 + ENEMY_W &&
                             half_y >= Y0 && half_y < Y0 + ENEMY_H;
    end

    // Projectiles: yellow squares, in both halves. One set of comparators per
    // slot, combined into a single "is there a projectile here" signal.
    logic [NUM_BULLETS-1:0] on_bullet;
    for (genvar i = 0; i < NUM_BULLETS; i++) begin : g_bullet
        assign on_bullet[i] = bullet_active[i] &&
                              world_x >= bullet_x[i] && world_x < bullet_x[i] + BULLET_SIZE &&
                              half_y >= bullet_y[i] && half_y < bullet_y[i] + BULLET_SIZE;
    end

    // Twins: orange block with its top-left corner at (blkpos_x, blkpos_y) in
    // each half, hidden while blinking. The upper limits are exclusive so the
    // block is exactly BLK_SIZE pixels wide.
    always_comb begin
        if (blk_visible && world_x >= blkpos_x && world_x < blkpos_x + BLK_SIZE &&
            half_y >= blkpos_y && half_y < blkpos_y + BLK_SIZE) begin
            blk_r = 4'hF;
            blk_g = 4'h8;
            blk_b = 4'h0;
        end else begin
            blk_r = 4'h0;
            blk_g = 4'h0;
            blk_b = 4'h0;
        end
    end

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
        end else if (blk_r != 4'h0 || blk_g != 4'h0 || blk_b != 4'h0) begin
            r = blk_r;
            g = blk_g;
            b = blk_b;
        end else if (in_frame) begin
            r = 4'hF;
            g = 4'hF;
            b = 4'hF;
        end else if (on_bullet != '0) begin
            r = 4'hF;
            g = 4'hE;
            b = 4'h3;
        end else if ((on_enemy & ~enemy_hit) != '0) begin
            r = 4'hF;   // an enemy not yet shot
            g = 4'h0;
            b = 4'h0;
        end else if (on_enemy != '0) begin
            r = 4'h8;   // an enemy shot once
            g = 4'h0;
            b = 4'h0;
        end else if (on_wall != '0) begin
            r = 4'h8;
            g = 4'h5;
            b = 4'h2;
        end else if (on_plat != '0) begin
            r = 4'hA;
            g = 4'hA;
            b = 4'hA;
        end else begin
            r = bg_r;
            g = bg_g;
            b = bg_b;
        end
    end

endmodule
