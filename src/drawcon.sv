`timescale 1ns / 1ps

// drawcon: decides the colour of the pixel at (draw_x, draw_y) given the
// position of the block. Purely combinational.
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

    localparam int SCREEN_W = 1280;
    localparam int SCREEN_H = 800;

    localparam logic [9:0] HALF_H = 10'd400;   // each half is 1280 x 400

    // y position inside whichever half is being drawn (0-399).
    // Both halves use the same coordinates, so they draw the same things.
    logic [9:0] half_y;
    assign half_y = (draw_y >= HALF_H) ? (draw_y - HALF_H) : draw_y;

    logic [3:0] bg_r, bg_g, bg_b;
    logic [3:0] blk_r, blk_g, blk_b;

    // Background: white border within BORDER pixels of the edge, navy elsewhere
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

    // Foreground: orange block with its top-left corner at (blkpos_x, blkpos_y).
    // The upper limits are exclusive so the block is exactly BLK_SIZE pixels wide.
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

    // A non-zero foreground colour wins over the background
    always_comb begin
        if (blk_r != 4'h0 || blk_g != 4'h0 || blk_b != 4'h0) begin
            r = blk_r;
            g = blk_g;
            b = blk_b;
        end else begin
            r = bg_r;
            g = bg_g;
            b = bg_b;
        end
    end

endmodule
