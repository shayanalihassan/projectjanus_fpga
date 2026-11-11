`timescale 1ns / 1ps

// game_top: top-level module. Generates the clocks, holds the game logic for
// the twins, and connects drawcon to vga_out.
//
// The twins share one position and one vertical speed. Left and right walk,
// up jumps, and gravity pulls them down. They land on a platform if it is under
// them in EITHER half, so one twin can be left standing on thin air.
//
// Walls stop the twins: if a wall in EITHER half is in the way, both stop.
//
// The level is three screens wide. A camera follows the twins: it scrolls so
// that they stay between screen x CAM_LEFT and CAM_RIGHT, until it reaches
// either end of the level.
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

    // Horizontal movement, in level positions: the block's left edge must stay
    // inside the white frame at both ends of the level
    localparam logic [11:0] X_MIN    = BORDER;
    localparam logic [11:0] X_MAX    = LEVEL_W - BORDER - BLK_SIZE;   // 3798
    localparam logic [11:0] X_STEP   = 4;

    // Camera: the level position shown at the left edge of the screen
    localparam int CAM_MAX   = LEVEL_W - SCREEN_W;   // 2560: showing the end of the level
    localparam int CAM_LEFT  = 400;   // the camera scrolls to keep the twins between
    localparam int CAM_RIGHT = 848;   // these two screen x positions

    // Vertical movement, in pixels inside a half. These are signed ints because
    // the next position can briefly be above the top of the screen (negative).
    localparam int FLOOR_Y  = HALF_H - BORDER - BLK_SIZE;   // 358: standing on the floor
    localparam int CEIL_Y   = BORDER;                       // 10: head touching the top
    localparam int GRAVITY  = 1;    // added to the falling speed every tick
    localparam int JUMP_V   = 15;   // upward speed at the start of a jump
    localparam int MAX_FALL = 12;   // fastest falling speed

    // Where the twins start, and where the centre button puts them back
    localparam logic [11:0] X_START  = 12'd40;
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
    logic [11:0]       blkpos_x  = X_START;   // position in the level
    logic [9:0]        blkpos_y  = Y_START;
    logic signed [7:0] vel_y     = 8'sd0;   // pixels per tick, positive = down
    logic              on_ground = 1'b1;    // standing on the floor or a platform
    logic [11:0]       cam_x     = 12'd0;   // level position at the left of the screen

    // Walking and the camera for the next tick, worked out combinationally
    int x_next;     // position after walking
    int cam_next;   // camera after following the twins

    always_comb begin
        // Left and right: 4 pixels per tick, only if the move stays inside the level
        x_next = blkpos_x;
        if (btn_l && blkpos_x >= X_MIN + X_STEP)
            x_next = blkpos_x - X_STEP;
        else if (btn_r && blkpos_x <= X_MAX - X_STEP)
            x_next = blkpos_x + X_STEP;

        // Walls: if the step would take the twins into a wall that reaches up to
        // their height, they stop right against it instead. Walls in both halves
        // count, because the twins share one body.
        for (int i = 0; i < NUM_WALL; i++) begin
            if (x_next + BLK_SIZE > wall_x0(i) && x_next < wall_x1(i) &&
                blkpos_y + BLK_SIZE > wall_y(i)) begin
                if (x_next > blkpos_x)
                    x_next = wall_x0(i) - BLK_SIZE;   // walking right: stop at its left side
                else
                    x_next = wall_x1(i);              // walking left: stop at its right side
            end
        end

        // The camera follows: if the twins would be right of CAM_RIGHT or left of
        // CAM_LEFT on the screen, it moves by the same amount, so the picture
        // scrolls smoothly at walking speed. It stops at the ends of the level.
        cam_next = cam_x;
        if (x_next - cam_next > CAM_RIGHT) cam_next = x_next - CAM_RIGHT;
        if (x_next - cam_next < CAM_LEFT)  cam_next = x_next - CAM_LEFT;
        if (cam_next < 0)                  cam_next = 0;
        if (cam_next > CAM_MAX)            cam_next = CAM_MAX;
    end

    // Vertical physics for the next tick, worked out combinationally
    logic signed [7:0] vy_next;       // speed after gravity or a jump
    int                y_next;        // position after moving by vy_next
    logic              landed;        // stopped by the floor, a platform or a wall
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
        //    its top edge this tick, using the position after walking. All
        //    platforms are checked, in BOTH halves, because the twins share one
        //    body. The checks run in parallel in hardware; the loop just writes
        //    them out once for every platform.
        if (vy_next > 0) begin
            for (int i = 0; i < NUM_PLAT; i++) begin
                if (x_next + BLK_SIZE > plat_x0(i) && x_next < plat_x1(i) &&
                    blkpos_y + BLK_SIZE <= plat_y(i) &&
                    y_next + BLK_SIZE >= plat_y(i)) begin
                    y_next = plat_y(i) - BLK_SIZE;
                    landed = 1'b1;
                end
            end
            // The top of a wall works the same way as a platform
            for (int i = 0; i < NUM_WALL; i++) begin
                if (x_next + BLK_SIZE > wall_x0(i) && x_next < wall_x1(i) &&
                    blkpos_y + BLK_SIZE <= wall_y(i) &&
                    y_next + BLK_SIZE >= wall_y(i)) begin
                    y_next = wall_y(i) - BLK_SIZE;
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
            cam_x     <= 12'd0;
        end else begin
            // Everything below was worked out by the combinational blocks above
            blkpos_x  <= x_next[11:0];
            cam_x     <= cam_next[11:0];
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
        .cam_x(cam_x),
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
