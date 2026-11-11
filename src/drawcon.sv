`timescale 1ns / 1ps

// drawcon: decides the colour of the pixel at (draw_x, draw_y) given the
// position of the twins and the camera. Purely combinational.
//
// The screen is split into a top half and a bottom half, 1280 x 400 each. The
// twins share one position (blkpos_x, blkpos_y): x is a position in the level,
// y is measured inside a half, so the same block is drawn in both halves. Each
// half has its own platforms and walls, taken from level_pkg.
//
// The level is wider than the screen. cam_x is the level position shown at the
// left edge of the screen, so the pixel at screen x draw_x shows level position
// draw_x + cam_x. The white frame stays fixed on the screen; everything else
// scrolls behind it.
module drawcon #(
    parameter int BORDER   = 10,
    parameter int BLK_SIZE = 32
) (
    input  logic [11:0] blkpos_x,
    input  logic [9:0]  blkpos_y,
    input  logic [11:0] cam_x,
    input  logic [10:0] draw_x,
    input  logic [9:0]  draw_y,
    output logic [3:0]  r,
    output logic [3:0]  g,
    output logic [3:0]  b
);

    import level_pkg::*;

    localparam int SCREEN_W = 1280;
    localparam int SCREEN_H = 800;
    localparam logic [9:0] HALF_H = 10'd400;   // each half is 1280 x 400

    // Which half is being drawn, and the y position inside that half (0-399).
    // Both halves use the same coordinates, so the twins appear in the same spot.
    logic       in_bottom;
    logic [9:0] half_y;
    assign in_bottom = (draw_y >= HALF_H);
    assign half_y    = in_bottom ? (draw_y - HALF_H) : draw_y;

    // The position in the level that this pixel shows
    logic [11:0] world_x;
    assign world_x = draw_x + cam_x;

    logic [3:0] bg_r, bg_g, bg_b;
    logic [3:0] plat_r, plat_g, plat_b;
    logic [3:0] wall_r, wall_g, wall_b;
    logic [3:0] blk_r, blk_g, blk_b;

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

    // Platforms: grey, each drawn only in the half it belongs to. All platforms
    // are checked at once: one set of comparators per platform.
    always_comb begin
        plat_r = 4'h0;
        plat_g = 4'h0;
        plat_b = 4'h0;
        for (int i = 0; i < NUM_PLAT; i++) begin
            if ((plat_half(i) == 1) == in_bottom &&
                world_x >= plat_x0(i) && world_x < plat_x1(i) &&
                half_y >= plat_y(i) && half_y < plat_y(i) + PLAT_H) begin
                plat_r = 4'hA;
                plat_g = 4'hA;
                plat_b = 4'hA;
            end
        end
    end

    // Walls: brown, from the top of each wall down to the floor of its half
    // (the frame covers the bottom of it). Each one is drawn only in its own half.
    always_comb begin
        wall_r = 4'h0;
        wall_g = 4'h0;
        wall_b = 4'h0;
        for (int i = 0; i < NUM_WALL; i++) begin
            if ((wall_half(i) == 1) == in_bottom &&
                world_x >= wall_x0(i) && world_x < wall_x1(i) &&
                half_y >= wall_y(i)) begin
                wall_r = 4'h8;
                wall_g = 4'h5;
                wall_b = 4'h2;
            end
        end
    end

    // Twins: orange block with its top-left corner at (blkpos_x, blkpos_y) in
    // each half. The upper limits are exclusive so the block is exactly BLK_SIZE
    // pixels wide.
    always_comb begin
        if (world_x >= blkpos_x && world_x < blkpos_x + BLK_SIZE &&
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

    // Layers, front to back: twins, the frame, walls, platforms, then the
    // background. The frame is in front so the level slides in and out behind it.
    // A colour of 0 means "nothing here", so the next layer shows through.
    always_comb begin
        if (blk_r != 4'h0 || blk_g != 4'h0 || blk_b != 4'h0) begin
            r = blk_r;
            g = blk_g;
            b = blk_b;
        end else if (in_frame) begin
            r = 4'hF;
            g = 4'hF;
            b = 4'hF;
        end else if (wall_r != 4'h0 || wall_g != 4'h0 || wall_b != 4'h0) begin
            r = wall_r;
            g = wall_g;
            b = wall_b;
        end else if (plat_r != 4'h0 || plat_g != 4'h0 || plat_b != 4'h0) begin
            r = plat_r;
            g = plat_g;
            b = plat_b;
        end else begin
            r = bg_r;
            g = bg_g;
            b = bg_b;
        end
    end

endmodule
