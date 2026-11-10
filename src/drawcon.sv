`timescale 1ns / 1ps

// drawcon: decides the colour of the pixel at (draw_x, draw_y) given the
// position of the twins. Purely combinational.
//
// The screen is split into a top half and a bottom half, 1280 x 400 each. The
// twins share one position (blkpos_x, blkpos_y), measured inside a half, so the
// same block is drawn in both halves. Each half has its own platforms, taken
// from level_pkg.
module drawcon #(
    parameter int BORDER   = 10,
    parameter int BLK_SIZE = 32
) (
    input  logic [10:0] blkpos_x,
    input  logic [9:0]  blkpos_y,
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

    logic [3:0] bg_r, bg_g, bg_b;
    logic [3:0] plat_r, plat_g, plat_b;
    logic [3:0] blk_r, blk_g, blk_b;

    // Background: white border within BORDER pixels of the edge of each half,
    // navy elsewhere
    always_comb begin
        if (draw_x < BORDER || draw_x >= SCREEN_W - BORDER ||
            half_y < BORDER || half_y >= HALF_H - BORDER) begin
            bg_r = 4'hF;
            bg_g = 4'hF;
            bg_b = 4'hF;
        end else begin
            bg_r = 4'h1;
            bg_g = 4'h2;
            bg_b = 4'h5;
        end
    end

    // Platforms: grey, each drawn only in the half it belongs to
    always_comb begin
        plat_r = 4'h0;
        plat_g = 4'h0;
        plat_b = 4'h0;
        for (int i = 0; i < NUM_PLAT; i++) begin
            if ((plat_half(i) == 1) == in_bottom &&
                draw_x >= plat_x0(i) && draw_x < plat_x1(i) &&
                half_y >= plat_y(i) && half_y < plat_y(i) + PLAT_H) begin
                plat_r = 4'hA;
                plat_g = 4'hA;
                plat_b = 4'hA;
            end
        end
    end

    // Twins: orange block with its top-left corner at (blkpos_x, blkpos_y) in
    // each half. The upper limits are exclusive so the block is exactly BLK_SIZE
    // pixels wide.
    always_comb begin
        if (draw_x >= blkpos_x && draw_x < blkpos_x + BLK_SIZE &&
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

    // Layers, front to back: twins, then platforms, then the background.
    // A colour of 0 means "nothing here", so the next layer shows through.
    always_comb begin
        if (blk_r != 4'h0 || blk_g != 4'h0 || blk_b != 4'h0) begin
            r = blk_r;
            g = blk_g;
            b = blk_b;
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
