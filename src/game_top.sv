`timescale 1ns / 1ps

// game_top: top-level module. Generates the clocks, holds the position logic
// for the block, and connects drawcon to vga_out.
module game_top #(
    // Half-period of the game clock, in cycles of the 5 MHz clock:
    // 5 MHz / (2 * 41667) = 59.9995 Hz. Testbenches override this so that they
    // do not have to simulate whole seconds to see the block move.
    parameter int TICK_DIVIDE = 41_667
) (
    input  logic       clk,
    input  logic       btn_c,
    input  logic       btn_u,
    input  logic       btn_d,
    input  logic       btn_l,
    input  logic       btn_r,
    output logic [3:0] pix_r,
    output logic [3:0] pix_g,
    output logic [3:0] pix_b,
    output logic       hsync,
    output logic       vsync
);

    localparam int SCREEN_W = 1280;
    localparam int SCREEN_H = 800;
    localparam int BORDER   = 10;
    localparam int BLK_SIZE = 32;

    localparam int HALF_H   = SCREEN_H / 2;   // 400: the block moves within one half

    // Allowed range for the block's top-left corner: it must stay inside the border
    localparam logic [10:0] X_MIN    = BORDER;
    localparam logic [10:0] X_MAX    = SCREEN_W - BORDER - BLK_SIZE;
    localparam logic [10:0] X_CENTRE = (SCREEN_W - BLK_SIZE) / 2;
    localparam logic [10:0] X_STEP   = 4;
    localparam logic [9:0]  Y_MIN    = BORDER;
    localparam logic [9:0]  Y_MAX    = HALF_H - BORDER - BLK_SIZE;   // 358
    localparam logic [9:0]  Y_CENTRE = (HALF_H - BLK_SIZE) / 2;      // 184
    localparam logic [9:0]  Y_STEP   = 4;

    logic clk_buf, pixclk, slowclk;
    logic [3:0] draw_r, draw_g, draw_b;
    logic [10:0] curr_x;
    logic [9:0]  curr_y;

    // One buffer shared by both clock wizards. Their input source is set to
    // "No buffer", because two wizards cannot each put an input buffer on the
    // same pin (see the README).
    BUFG clk_bufg (.I(clk), .O(clk_buf));

    clk_wiz_0 clk_div_83mhz (.clk_out1(pixclk), .clk_in1(clk_buf));
    clk_wiz_1 clk_div_60hz  (.clk_out1(slowclk), .clk_in1(clk_buf));

    // Divide the 5 MHz clock down to the ~60 Hz game clock
    logic [15:0] tick_count = 16'd0;
    logic        gameclk    = 1'b0;

    always_ff @(posedge slowclk) begin
        if (tick_count == TICK_DIVIDE - 1) begin
            tick_count <= 16'd0;
            gameclk    <= ~gameclk;
        end else begin
            tick_count <= tick_count + 16'd1;
        end
    end

    // Position logic: runs once per game tick, so holding a button moves the
    // block 4 pixels per tick. A move only happens if it stays within the limits.
    logic [10:0] blkpos_x = X_CENTRE;
    logic [9:0]  blkpos_y = Y_CENTRE;

    always_ff @(posedge gameclk) begin
        if (btn_c) begin
            blkpos_x <= X_CENTRE;
            blkpos_y <= Y_CENTRE;
        end else begin
            if (btn_l && blkpos_x >= X_MIN + X_STEP)
                blkpos_x <= blkpos_x - X_STEP;
            else if (btn_r && blkpos_x <= X_MAX - X_STEP)
                blkpos_x <= blkpos_x + X_STEP;

            if (btn_u && blkpos_y >= Y_MIN + Y_STEP)
                blkpos_y <= blkpos_y - Y_STEP;
            else if (btn_d && blkpos_y <= Y_MAX - Y_STEP)
                blkpos_y <= blkpos_y + Y_STEP;
        end
    end

    drawcon #(
        .BORDER(BORDER),
        .BLK_SIZE(BLK_SIZE)
    ) u_drawcon (
        .blkpos_x(blkpos_x),
        .blkpos_y(blkpos_y),
        .draw_x(curr_x),
        .draw_y(curr_y),
        .r(draw_r),
        .g(draw_g),
        .b(draw_b)
    );

    vga_out u_vga (
        .clk(pixclk),
        .draw_r(draw_r),
        .draw_g(draw_g),
        .draw_b(draw_b),
        .pix_r(pix_r),
        .pix_g(pix_g),
        .pix_b(pix_b),
        .hsync(hsync),
        .vsync(vsync),
        .curr_x(curr_x),
        .curr_y(curr_y)
    );

endmodule
