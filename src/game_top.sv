`timescale 1ns / 1ps

// game_top: top-level module. Generates the clocks, holds the game logic for
// the twins, and connects drawcon to vga_out.
//
// The twins share one position and one vertical speed. Left and right walk,
// up jumps, and gravity pulls them down. Platforms and walls are solid from
// every side, and one in EITHER half stops both twins: so one twin can be left
// standing on thin air, or bump its head on nothing.
//
// The level is five screens wide. A camera follows the twins: it scrolls so
// that they stay between screen x CAM_LEFT and CAM_RIGHT, until it reaches
// either end of the level.
//
// The centre button fires a projectile in the direction the twins face, up to
// NUM_BULLETS at once. The twins share one health bar: touching an enemy in
// EITHER half costs health, knocks them back and makes them briefly
// invulnerable. Two hits kill an enemy. Running out of health restarts the level.
//
// The twins, enemies and projectiles are drawn as animated sprites; this module
// works out which animation frame each one shows.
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
    output logic       vsync,
    // Health on the board: the LEDs as a bar, the 7-segment display as a number.
    // The names match the Nexys A7 constraints file.
    output logic [15:0] LED,
    output logic       CA, CB, CC, CD, CE, CF, CG,   // segments, active low
    output logic       DP,                           // decimal point, active low
    output logic [7:0] AN,                           // digit anodes, active low
    // A USB keyboard in the "USB HOST" port, as PS/2 (see ps2_keyboard.sv)
    input  logic       PS2_CLK,
    input  logic       PS2_DATA
);

    import level_pkg::*;

    localparam int SCREEN_W = 1280;
    localparam int SCREEN_H = 800;
    localparam int HALF_H   = SCREEN_H / 2;   // 400: the twins move within one half
    localparam int BORDER   = 10;
    localparam int BLK_SIZE = 64;   // the twins' size: a 32 x 32 picture drawn twice as big

    // Horizontal movement, in level positions (13 bits, for a level up to 8191
    // wide): the block's left edge must stay inside the white frame at both ends
    localparam logic [12:0] X_MIN    = BORDER;
    localparam logic [12:0] X_MAX    = LEVEL_W - BORDER - BLK_SIZE;   // 6326
    localparam logic [12:0] X_STEP   = 4;

    // Camera: the level position shown at the left edge of the screen
    localparam int CAM_MAX   = LEVEL_W - SCREEN_W;   // 5120: showing the end of the level
    localparam int CAM_LEFT  = 400;   // the camera scrolls to keep the twins between
    localparam int CAM_RIGHT = 848;   // these two screen x positions

    // Vertical movement, in pixels inside a half. These are signed ints because
    // the next position can briefly be above the top of the screen (negative).
    localparam int FLOOR_Y  = HALF_H - BORDER - BLK_SIZE;   // 326: standing on the floor
    localparam int CEIL_Y   = BORDER;                       // 10: head touching the top
    localparam int GRAVITY  = 1;    // added to the falling speed every tick
    localparam int JUMP_V   = 15;   // upward speed at the start of a jump
    localparam int MAX_FALL = 12;   // fastest falling speed

    // Where the twins start, and where they go back to when out of health
    localparam logic [12:0] X_START  = 13'd40;
    localparam logic [9:0]  Y_START  = FLOOR_Y;

    // Health and enemies
    localparam int MAX_HEALTH   = 100;
    localparam int ENEMY_DAMAGE = 20;   // lost each time an enemy is touched
    localparam int INVUL_TICKS  = 30;   // half a second without further damage
    localparam int KNOCK_TICKS  = 8;    // knocked back for this many ticks...
    localparam logic [12:0] KNOCK_STEP = 8;   // ...by this many pixels per tick
    localparam int KNOCK_HOP    = 6;    // upward speed of the small hop when hit

    // The projectiles
    localparam int NUM_BULLETS  = 10;    // at most this many in flight at once
    localparam int BULLET_SIZE  = 8;     // a square, this many pixels across
    localparam int BULLET_SPEED = 16;    // pixels per tick
    localparam int BULLET_RANGE = 960;   // disappears after this distance: 3/4 of a screen

    // Sprite animation. The frame numbers are where each animation starts in
    // sprites/player.mem, as listed in sprites/player.txt.
    localparam int PAST_IDLE    = 0;    // 4 frames
    localparam int PAST_RUN     = 4;    // 6 frames
    localparam int PAST_SHOOT   = 10;   // 3 frames
    localparam int PAST_JUMP    = 13;   // 1 frame
    localparam int FUTURE_IDLE  = 14;   // 4 frames
    localparam int FUTURE_RUN   = 18;   // 6 frames
    localparam int FUTURE_SHOOT = 24;   // 2 frames
    localparam int FUTURE_JUMP  = 26;   // 1 frame
    localparam int ANIM_TICKS   = 5;    // a new frame every 5 ticks: 12 frames a second
    localparam int SHOOT_TICKS  = 12;   // the shooting pose lasts 0.2 s after firing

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

    // The controls: a board button OR the matching key on a USB keyboard
    // (arrows or WASD to move and jump, space to fire), and the down button or
    // R to restart the level. The keyboard's flags
    // come from the 5 MHz clock, so the controls are stored in registers on
    // the game clock before the game uses them: a signal crossing from one
    // clock to another goes through a register on the new clock. Without it,
    // the animation logic linked the 5 MHz clock straight to the 83 MHz sprite
    // memories, and that path failed timing. The game reads the controls once
    // per tick anyway, so this adds no noticeable delay.
    logic key_left, key_right, key_up, key_down, key_fire, key_reset;
    logic press_l = 1'b0, press_r = 1'b0, press_u = 1'b0, press_c = 1'b0;
    logic press_reset = 1'b0;

    ps2_keyboard u_keyboard (
        .clk(slowclk),
        .ps2_clk(PS2_CLK),
        .ps2_data(PS2_DATA),
        .key_left(key_left),
        .key_right(key_right),
        .key_up(key_up),
        .key_down(key_down),
        .key_fire(key_fire),
        .key_reset(key_reset)
    );

    always_ff @(posedge gameclk) begin
        press_l <= btn_l || key_left;
        press_r <= btn_r || key_right;
        press_u <= btn_u || key_up;
        press_c <= btn_c || key_fire;
        press_reset <= btn_d || key_reset;
    end

    // ---------------------------------------------------------------------
    // Game state: one position and one vertical speed, shared by both twins
    // ---------------------------------------------------------------------
    logic [12:0]       blkpos_x /*verilator public_flat_rd*/  = X_START;   // position in the level
    logic [9:0]        blkpos_y /*verilator public_flat_rd*/  = Y_START;
    logic signed [7:0] vel_y     = 8'sd0;   // pixels per tick, positive = down
    logic              on_ground = 1'b1;    // standing on the floor or a solid
    logic [12:0]       cam_x /*verilator public_flat_rd*/     = 13'd0;   // level position at the left of the screen
    logic              facing_left = 1'b0;  // the last direction walked

    // Health, shared by the twins
    logic [6:0]        health     = MAX_HEALTH;
    logic [5:0]        invul      = 6'd0;   // ticks of invulnerability left
    logic [3:0]        knock      = 4'd0;   // ticks of knockback left
    logic              knock_left = 1'b0;   // direction of the knockback

    // The projectiles: NUM_BULLETS slots, shared by the twins. Each slot holds
    // one projectile while bullet_active is set for it.
    logic                         btn_c_prev    = 1'b0;   // centre button on the last tick
    logic [NUM_BULLETS-1:0]       bullet_active = '0;
    logic [NUM_BULLETS-1:0]       bullet_left   = '0;     // flying left
    logic [NUM_BULLETS-1:0][12:0] bullet_x      = '0;     // position in the level
    logic [NUM_BULLETS-1:0][9:0]  bullet_y      = '0;     // y inside a half
    logic [NUM_BULLETS-1:0][9:0]  bullet_dist   = '0;     // distance flown so far

    // Enemies: one bit each. enemy_hit means it has been shot once.
    logic [NUM_ENEMY-1:0] enemy_alive = '1;
    logic [NUM_ENEMY-1:0] enemy_hit   = '0;

    // Touching an enemy, worked out combinationally from the current position.
    // Enemies in BOTH halves count, because the twins share one body.
    logic touching;    // overlapping a live enemy
    logic push_left;   // the enemy is to the right, so the knockback goes left
    logic hit;         // touching while not invulnerable: take damage this tick
    logic dead;        // this hit uses up the last of the health
    logic knocking;    // being knocked back this tick
    logic knock_dir_left;

    always_comb begin
        touching  = 1'b0;
        push_left = 1'b0;
        for (int i = 0; i < NUM_ENEMY; i++) begin
            if (enemy_alive[i] &&
                blkpos_x + BLK_SIZE > enemy_x0(i) && blkpos_x < enemy_x1(i) &&
                blkpos_y + BLK_SIZE > enemy_y(i) && blkpos_y < enemy_y(i) + ENEMY_H) begin
                touching  = 1'b1;
                push_left = blkpos_x + BLK_SIZE / 2 < enemy_x0(i) + ENEMY_W / 2;
            end
        end
        hit            = touching && invul == 6'd0;
        dead           = hit && health <= ENEMY_DAMAGE;
        knocking       = hit || knock != 4'd0;
        knock_dir_left = hit ? push_left : knock_left;
    end

    // Walking and the camera for the next tick, worked out combinationally
    int x_next;     // position after walking
    int cam_next;   // camera after following the twins

    always_comb begin
        // Left and right: 4 pixels per tick, only if the move stays inside the level.
        // While knocked back, the knockback replaces walking.
        x_next = blkpos_x;
        if (knocking) begin
            if (knock_dir_left && blkpos_x >= X_MIN + KNOCK_STEP)
                x_next = blkpos_x - KNOCK_STEP;
            else if (!knock_dir_left && blkpos_x <= X_MAX - KNOCK_STEP)
                x_next = blkpos_x + KNOCK_STEP;
        end else if (press_l && blkpos_x >= X_MIN + X_STEP)
            x_next = blkpos_x - X_STEP;
        else if (press_r && blkpos_x <= X_MAX - X_STEP)
            x_next = blkpos_x + X_STEP;

        // Platforms and walls from the side: if the step would take the twins
        // into one that overlaps them vertically, they stop right against it
        // instead. Solids in both halves count, because the twins share one body.
        for (int i = 0; i < NUM_SOLID; i++) begin
            if (x_next + BLK_SIZE > solid_x0(i) && x_next < solid_x1(i) &&
                blkpos_y + BLK_SIZE > solid_y0(i) && blkpos_y < solid_y1(i)) begin
                if (x_next > blkpos_x)
                    x_next = solid_x0(i) - BLK_SIZE;   // walking right: stop at its left side
                else
                    x_next = solid_x1(i);              // walking left: stop at its right side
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
    logic              landed;        // stopped by the floor or the top of a solid
    logic              hit_ceiling;   // stopped by the top border or the underside of a solid

    always_comb begin
        // 1. A small hop when hit by an enemy. Otherwise jump if up is pressed while
        //    standing, and if not, gravity speeds up the fall.
        if (hit)
            vy_next = -KNOCK_HOP;
        else if (press_u && on_ground)
            vy_next = -JUMP_V;
        else if (vel_y + GRAVITY > MAX_FALL)
            vy_next = MAX_FALL;
        else
            vy_next = vel_y + GRAVITY;

        // 2. Where the twins would be after moving by that speed
        y_next      = $signed({1'b0, blkpos_y}) + vy_next;
        landed      = 1'b0;
        hit_ceiling = 1'b0;

        // 3. Solids, checked at the position after walking, in BOTH halves.
        //    Falling: land on one if the twins' feet cross its top edge this tick.
        //    Rising: stop under one if their head crosses its bottom edge.
        //    Checking the crossing, not just the end point, means they cannot pass
        //    through a solid between two ticks. The checks run in parallel in
        //    hardware; the loops just write them out once for every solid.
        if (vy_next > 0) begin
            for (int i = 0; i < NUM_SOLID; i++) begin
                if (x_next + BLK_SIZE > solid_x0(i) && x_next < solid_x1(i) &&
                    blkpos_y + BLK_SIZE <= solid_y0(i) &&
                    y_next + BLK_SIZE >= solid_y0(i)) begin
                    y_next = solid_y0(i) - BLK_SIZE;
                    landed = 1'b1;
                end
            end
        end else if (vy_next < 0) begin
            for (int i = 0; i < NUM_SOLID; i++) begin
                if (x_next + BLK_SIZE > solid_x0(i) && x_next < solid_x1(i) &&
                    blkpos_y >= solid_y1(i) &&
                    y_next < solid_y1(i)) begin
                    y_next      = solid_y1(i);
                    hit_ceiling = 1'b1;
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

    // The projectiles and the facing direction for the next tick, worked out
    // combinationally. Projectiles fly straight, unaffected by gravity, and are
    // drawn in both halves, like the twins.
    logic                   fire;    // the centre button has just been pressed
    logic                   fired;   // a free slot has taken the new projectile
    logic                   facing_left_next;
    logic [NUM_BULLETS-1:0] b_active_next;
    logic [NUM_BULLETS-1:0] b_left_next;
    int                     bx_next    [NUM_BULLETS];
    int                     by_next    [NUM_BULLETS];
    int                     bdist_next [NUM_BULLETS];
    logic [NUM_ENEMY-1:0]   shot;    // enemies hit by a projectile this tick

    // Firing needs a fresh press, so holding the button does not fire repeatedly
    assign fire = press_c && !btn_c_prev;

    always_comb begin
        // Left and right turn the twins, even when a wall stops them walking
        if (press_l)       facing_left_next = 1'b1;
        else if (press_r)  facing_left_next = 1'b0;
        else             facing_left_next = facing_left;

        fired = 1'b0;
        shot  = '0;
        for (int i = 0; i < NUM_BULLETS; i++) begin
            b_active_next[i] = bullet_active[i];
            b_left_next[i]   = bullet_left[i];
            bx_next[i]       = bullet_x[i];
            by_next[i]       = bullet_y[i];
            bdist_next[i]    = bullet_dist[i];

            if (bullet_active[i]) begin
                // 1. A projectile in flight moves on. It disappears after
                //    BULLET_RANGE pixels, or at either end of the level.
                bx_next[i]    = bullet_left[i] ? bullet_x[i] - BULLET_SPEED : bullet_x[i] + BULLET_SPEED;
                bdist_next[i] = bullet_dist[i] + BULLET_SPEED;
                if (bdist_next[i] >= BULLET_RANGE || bx_next[i] < 0 ||
                    bx_next[i] + BULLET_SIZE > LEVEL_W)
                    b_active_next[i] = 1'b0;
            end else if (fire && !fired) begin
                // 2. A new projectile goes into the first free slot. It starts just
                //    in front of the twins at their new position, level with their
                //    middle, and flies the way they face.
                fired            = 1'b1;
                b_active_next[i] = 1'b1;
                b_left_next[i]   = facing_left_next;
                bx_next[i]       = facing_left_next ? x_next - BULLET_SIZE : x_next + BLK_SIZE;
                by_next[i]       = y_next + (BLK_SIZE - BULLET_SIZE) / 2;
                bdist_next[i]    = 0;
            end

            // 3. It stops at any platform or wall it overlaps, in EITHER half
            for (int s = 0; s < NUM_SOLID; s++) begin
                if (bx_next[i] + BULLET_SIZE > solid_x0(s) && bx_next[i] < solid_x1(s) &&
                    by_next[i] + BULLET_SIZE > solid_y0(s) && by_next[i] < solid_y1(s))
                    b_active_next[i] = 1'b0;
            end

            // 4. Otherwise it stops at the first live enemy it overlaps, in EITHER half
            for (int e = 0; e < NUM_ENEMY; e++) begin
                if (b_active_next[i] && enemy_alive[e] &&
                    bx_next[i] + BULLET_SIZE > enemy_x0(e) && bx_next[i] < enemy_x1(e) &&
                    by_next[i] + BULLET_SIZE > enemy_y(e) && by_next[i] < enemy_y(e) + ENEMY_H) begin
                    shot[e]          = 1'b1;
                    b_active_next[i] = 1'b0;
                end
            end
        end
    end

    // Update the game state once per game tick
    always_ff @(posedge gameclk) begin
        btn_c_prev <= press_c;
        if (dead || press_reset) begin
            // Out of health, or the reset (down button or R): everything goes
            // back to the start of the level
            blkpos_x      <= X_START;
            blkpos_y      <= Y_START;
            vel_y         <= 8'sd0;
            on_ground     <= 1'b1;
            cam_x         <= 13'd0;
            facing_left   <= 1'b0;
            health        <= MAX_HEALTH;
            invul         <= 6'd0;
            knock         <= 4'd0;
            knock_left    <= 1'b0;
            bullet_active <= '0;
            enemy_alive   <= '1;
            enemy_hit     <= '0;
        end else begin
            // Everything below was worked out by the combinational blocks above
            blkpos_x  <= x_next[12:0];
            cam_x     <= cam_next[12:0];
            blkpos_y  <= y_next[9:0];
            vel_y     <= (landed || hit_ceiling) ? 8'sd0 : vy_next;
            on_ground <= landed;
            facing_left <= facing_left_next;

            // Taking a hit starts the invulnerability and the knockback. The
            // knockback has already moved the twins once, on this tick.
            if (hit) begin
                health     <= health - ENEMY_DAMAGE;
                invul      <= INVUL_TICKS;
                knock      <= KNOCK_TICKS - 1;
                knock_left <= push_left;
            end else begin
                if (invul != 6'd0) invul <= invul - 6'd1;
                if (knock != 4'd0) knock <= knock - 4'd1;
            end

            bullet_active <= b_active_next;
            bullet_left   <= b_left_next;
            for (int i = 0; i < NUM_BULLETS; i++) begin
                bullet_x[i]    <= bx_next[i];
                bullet_y[i]    <= by_next[i];
                bullet_dist[i] <= bdist_next[i];
            end

            // An enemy's first hit marks it; the second kills it
            enemy_hit   <= enemy_hit | shot;
            enemy_alive <= enemy_alive & ~(shot & enemy_hit);
        end
    end

    // ---------------------------------------------------------------------
    // Sprite animation
    // ---------------------------------------------------------------------
    // anim_step counts 0-11, one step every ANIM_TICKS ticks. 12 is a multiple
    // of every animation's length (4, 6, 3, 2 and 1 frames), so each one loops
    // evenly. anim_tick counts every tick, for the projectiles' faster animation.
    logic [2:0] anim_div    = 3'd0;
    logic [3:0] anim_step   = 4'd0;
    logic [7:0] anim_tick   = 8'd0;
    logic [3:0] shoot_timer = 4'd0;   // ticks left of the shooting pose

    always_ff @(posedge gameclk) begin
        anim_tick <= anim_tick + 8'd1;
        if (anim_div == ANIM_TICKS - 1) begin
            anim_div  <= 3'd0;
            anim_step <= (anim_step == 4'd11) ? 4'd0 : anim_step + 4'd1;
        end else begin
            anim_div <= anim_div + 3'd1;
        end
        if (fired)                  shoot_timer <= SHOOT_TICKS;
        else if (shoot_timer != 0)  shoot_timer <= shoot_timer - 4'd1;
    end

    // Which picture each twin shows: in the air, shooting, running or standing
    logic [4:0] past_frame, future_frame;
    always_comb begin
        if (!on_ground) begin
            past_frame   = PAST_JUMP;
            future_frame = FUTURE_JUMP;
        end else if (shoot_timer != 4'd0) begin
            past_frame   = PAST_SHOOT + anim_step % 3;
            future_frame = FUTURE_SHOOT + anim_step % 2;
        end else if (press_l || press_r) begin
            past_frame   = PAST_RUN + anim_step % 6;
            future_frame = FUTURE_RUN + anim_step % 6;
        end else begin
            past_frame   = PAST_IDLE + anim_step % 4;
            future_frame = FUTURE_IDLE + anim_step % 4;
        end
    end

    logic [1:0] enemy_frame;    // enemies: 4 frames, one per animation step
    logic [2:0] bullet_frame;   // projectiles: 8 frames, one every 2 ticks
    assign enemy_frame  = anim_step[1:0];
    assign bullet_frame = anim_tick[3:1];

    // The twins blink while invulnerable: 4 ticks on, 4 ticks off
    logic blk_visible;
    assign blk_visible = (invul == 6'd0) || invul[2];

    drawcon #(
        .BORDER(BORDER),
        .BLK_SIZE(BLK_SIZE),
        .NUM_BULLETS(NUM_BULLETS),
        .BULLET_SIZE(BULLET_SIZE)
    ) u_drawcon (
        .clk(pixclk),
        .blkpos_x(blkpos_x),
        .blkpos_y(blkpos_y),
        .blk_visible(blk_visible),
        .facing_left(facing_left),
        .past_frame(past_frame),
        .future_frame(future_frame),
        .enemy_frame(enemy_frame),
        .bullet_frame(bullet_frame),
        .cam_x(cam_x),
        .bullet_active(bullet_active),
        .bullet_left(bullet_left),
        .bullet_x(bullet_x),
        .bullet_y(bullet_y),
        .enemy_alive(enemy_alive),
        .enemy_hit(enemy_hit),
        .health(health),
        .draw_x(curr_x),
        .draw_y(curr_y),
        .r(draw_r),
        .g(draw_g),
        .b(draw_b)
    );

    // Health on the LEDs and the 7-segment display
    board_io u_board_io (
        .clk(slowclk),
        .health(health),
        .led(LED),
        .seg({CG, CF, CE, CD, CC, CB, CA}),
        .dp(DP),
        .an(AN)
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
