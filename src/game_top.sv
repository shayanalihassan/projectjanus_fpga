`timescale 1ns / 1ps

// game_top: top-level module. Generates the clocks, holds the game logic for
// the twins, and connects drawcon to vga_out.
//
// The twins share one position and one vertical speed. Left and right walk,
// up jumps, and gravity pulls them down. They land on a platform if it is under
// them in EITHER half, so one twin can be left standing on thin air.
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

    import level_pkg::*;

    localparam int SCREEN_W = 1280;
    localparam int SCREEN_H = 800;
    localparam int HALF_H   = SCREEN_H / 2;   // 400: the twins move within one half
    localparam int BORDER   = 10;
    localparam int BLK_SIZE = 32;

    // Horizontal movement: the block's left edge must stay inside the border
    localparam logic [10:0] X_MIN    = BORDER;
    localparam logic [10:0] X_MAX    = SCREEN_W - BORDER - BLK_SIZE;
    localparam logic [10:0] X_STEP   = 4;

    // Vertical movement, in pixels inside a half. These are signed ints because
    // the next position can briefly be above the top of the screen (negative).
    localparam int FLOOR_Y  = HALF_H - BORDER - BLK_SIZE;   // 358: standing on the floor
    localparam int CEIL_Y   = BORDER;                       // 10: head touching the top
    localparam int GRAVITY  = 1;    // added to the falling speed every tick
    localparam int JUMP_V   = 15;   // upward speed at the start of a jump
    localparam int MAX_FALL = 12;   // fastest falling speed

    // Where the twins start, and where the centre button puts them back
    localparam logic [10:0] X_START  = 11'd40;
    localparam logic [9:0]  Y_START  = FLOOR_Y;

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

    // ---------------------------------------------------------------------
    // Game state: one position and one vertical speed, shared by both twins
    // ---------------------------------------------------------------------
    logic [10:0]       blkpos_x  = X_START;
    logic [9:0]        blkpos_y  = Y_START;
    logic signed [7:0] vel_y     = 8'sd0;   // pixels per tick, positive = down
    logic              on_ground = 1'b1;    // standing on the floor or a platform

    // Vertical physics for the next tick, worked out combinationally
    logic signed [7:0] vy_next;       // speed after gravity or a jump
    int                y_next;        // position after moving by vy_next
    logic              landed;        // stopped by the floor or a platform
    logic              hit_ceiling;   // stopped by the top border

    always_comb begin
        // 1. Jump if up is pressed while standing, otherwise gravity speeds up the fall
        if (btn_u && on_ground)
            vy_next = -JUMP_V;
        else if (vel_y + GRAVITY > MAX_FALL)
            vy_next = MAX_FALL;
        else
            vy_next = vel_y + GRAVITY;

        // 2. Where the twins would be after moving by that speed
        y_next      = $signed({1'b0, blkpos_y}) + vy_next;
        landed      = 1'b0;
        hit_ceiling = 1'b0;

        // 3. Platforms. While falling, land on a platform if the twins' feet cross
        //    its top edge this tick. All platforms are checked, in BOTH halves,
        //    because the twins share one body. The checks run in parallel in
        //    hardware; the loop just writes them out once for every platform.
        if (vy_next > 0) begin
            for (int i = 0; i < NUM_PLAT; i++) begin
                if (blkpos_x + BLK_SIZE > plat_x0(i) && blkpos_x < plat_x1(i) &&
                    blkpos_y + BLK_SIZE <= plat_y(i) &&
                    y_next + BLK_SIZE >= plat_y(i)) begin
                    y_next = plat_y(i) - BLK_SIZE;
                    landed = 1'b1;
                end
            end
        end

        // 4. The top border stops a jump, and the floor of the half stops a fall
        if (y_next < CEIL_Y) begin
            y_next      = CEIL_Y;
            hit_ceiling = 1'b1;
        end
        if (y_next >= FLOOR_Y) begin
            y_next = FLOOR_Y;
            landed = 1'b1;
        end
    end

    // Update the game state once per game tick
    always_ff @(posedge gameclk) begin
        if (btn_c) begin
            blkpos_x  <= X_START;
            blkpos_y  <= Y_START;
            vel_y     <= 8'sd0;
            on_ground <= 1'b1;
        end else begin
            // Left and right: 4 pixels per tick, only if the move stays inside the border
            if (btn_l && blkpos_x >= X_MIN + X_STEP)
                blkpos_x <= blkpos_x - X_STEP;
            else if (btn_r && blkpos_x <= X_MAX - X_STEP)
                blkpos_x <= blkpos_x + X_STEP;

            // Up and down: the result of the physics above
            blkpos_y  <= y_next[9:0];
            vel_y     <= (landed || hit_ceiling) ? 8'sd0 : vy_next;
            on_ground <= landed;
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
