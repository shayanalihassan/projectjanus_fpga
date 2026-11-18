`timescale 1ns / 1ps

// game_top_tb: tests the whole design: clocks, movement, firing, enemies,
// health, and the pixels reaching the outputs. Needs both clock wizard IPs to
// be generated.
module game_top_tb;

    logic clk = 1'b0;
    logic btn_c = 0, btn_u = 0, btn_d = 0, btn_l = 0, btn_r = 0;
    logic [3:0] pix_r, pix_g, pix_b;
    logic hsync, vsync;

    // A game tick every 800 ns rather than every 16.7 ms
    localparam int TEST_TICK_DIVIDE = 2;

    localparam logic [4:0] CENTRE = 5'b10000;
    localparam logic [4:0] UP     = 5'b01000;
    localparam logic [4:0] DOWN   = 5'b00100;
    localparam logic [4:0] LEFT   = 5'b00010;
    localparam logic [4:0] RIGHT  = 5'b00001;

    game_top #(.TICK_DIVIDE(TEST_TICK_DIVIDE)) uut (
        .clk(clk),
        .btn_c(btn_c),
        .btn_u(btn_u),
        .btn_d(btn_d),
        .btn_l(btn_l),
        .btn_r(btn_r),
        .pix_r(pix_r),
        .pix_g(pix_g),
        .pix_b(pix_b),
        .hsync(hsync),
        .vsync(vsync)
    );

    // 100 MHz board clock
    always #5 clk = ~clk;

    int errors = 0;

    task automatic fail(input string what);
        errors++;
        $display("FAIL: %s", what);
    endtask

    // Holds the given buttons for exactly `ticks` rising edges of the game clock.
    // They change on falling edges, well away from when the logic samples them.
    task automatic press(input logic [4:0] buttons, input int ticks);
        @(negedge uut.gameclk);
        {btn_c, btn_u, btn_d, btn_l, btn_r} = buttons;
        repeat (ticks) @(negedge uut.gameclk);
        {btn_c, btn_u, btn_d, btn_l, btn_r} = 5'b00000;
    endtask

    // Like press(), but starts straight away. Use it when already at a falling
    // edge of the game clock, to hold buttons for an exact number of ticks.
    task automatic hold(input logic [4:0] buttons, input int ticks);
        {btn_c, btn_u, btn_d, btn_l, btn_r} = buttons;
        repeat (ticks) @(negedge uut.gameclk);
        {btn_c, btn_u, btn_d, btn_l, btn_r} = 5'b00000;
    endtask

    task automatic check_int(input int got, input int want, input string what);
        if (got !== want) begin
            errors++;
            $display("FAIL %s: %0d, expected %0d", what, got, want);
        end
    endtask

    task automatic check_bullet(input bit active, input int x, input int y, input string what);
        if (uut.bullet_active !== active || uut.bullet_x !== x || uut.bullet_y !== y) begin
            errors++;
            $display("FAIL %s: projectile active %b at (%0d,%0d), expected active %b at (%0d,%0d)",
                     what, uut.bullet_active, uut.bullet_x, uut.bullet_y, active, x, y);
        end
    endtask

    task automatic check_pos(input int x, input int y, input string what);
        if (uut.blkpos_x !== x || uut.blkpos_y !== y) begin
            errors++;
            $display("FAIL %s: block at (%0d,%0d), expected (%0d,%0d)",
                     what, uut.blkpos_x, uut.blkpos_y, x, y);
        end
    endtask

    // Moves the twins straight to a position, at rest in mid-air, so a test can
    // start beyond a wall. Only the testbench does this; the game cannot.
    task teleport(input int x, input int y, input int cam);
        @(negedge uut.gameclk);
        force uut.blkpos_x  = x;
        force uut.blkpos_y  = y;
        force uut.cam_x     = cam;
        force uut.vel_y     = 0;
        force uut.on_ground = 1'b0;
        #1;
        release uut.blkpos_x;
        release uut.blkpos_y;
        release uut.cam_x;
        release uut.vel_y;
        release uut.on_ground;
    endtask

    // Sets the health directly, to test running out without taking every hit.
    // Only the testbench does this; the game cannot.
    task set_health(input int h);
        force uut.health = h;
        #1;
        release uut.health;
    endtask

    task automatic check_cam(input int c, input string what);
        if (uut.cam_x !== c) begin
            errors++;
            $display("FAIL %s: camera at %0d, expected %0d", what, uut.cam_x, c);
        end
    endtask

    // Waits for the scan to reach pixel (x,y) and checks the colour at the outputs
    task automatic check_pixel(input int x, input int y, input logic [11:0] expected,
                               input string what);
        do @(negedge uut.pixclk);
        while (uut.curr_x != x || uut.curr_y != y);
        if ({pix_r, pix_g, pix_b} !== expected) begin
            errors++;
            $display("FAIL %s: pixel (%0d,%0d) is %h, expected %h",
                     what, x, y, {pix_r, pix_g, pix_b}, expected);
        end
    endtask

    function automatic bit within_one_percent(input real measured, input real target);
        return (measured > target * 0.99) && (measured < target * 1.01);
    endfunction

    realtime t1, t2;

    initial begin
        check_pos(40, 358, "power-up position");
        check_int(uut.health, 100, "power-up health");

        // Let the clock wizards lock before measuring anything
        #200us;

        @(negedge hsync) t1 = $realtime;
        @(negedge hsync) t2 = $realtime;
        $display("game_top_tb: hsync period %0.3f ns (1680 / 83.46 MHz = 20129.4 ns)", t2 - t1);
        if (!within_one_percent(t2 - t1, 20129.4)) fail("hsync period wrong");

        @(posedge uut.gameclk) t1 = $realtime;
        @(posedge uut.gameclk) t2 = $realtime;
        $display("game_top_tb: game clock period %0.3f ns", t2 - t1);
        if (!within_one_percent(t2 - t1, 2 * TEST_TICK_DIVIDE * 200.0)) fail("game clock period wrong");

        // Standing still on the floor: gravity must not push the twins through it
        check_pos(40, 358, "resting on the floor");

        // Left and right walk 4 pixels per tick
        press(RIGHT, 5); check_pos(60, 358, "right");
        press(LEFT, 10); check_pos(20, 358, "left");

        // Up jumps: speed -15 on the first tick, then gravity adds 1 per tick
        press(UP, 1);
        check_pos(20, 343, "jump, first tick");
        if (uut.on_ground !== 1'b0) fail("still on the ground after jumping");

        // Pressing up again in mid-air must not jump a second time. press() waits
        // one extra tick before pressing, so this is two ticks: -14 then -13.
        press(UP, 1);
        check_pos(20, 316, "no jump in mid-air");

        // The top of the jump is 15 + 14 + ... + 1 = 120 pixels above the floor
        repeat (13) @(negedge uut.gameclk);
        check_pos(20, 238, "top of the jump");

        // Gravity brings the twins back down onto the floor
        repeat (40) @(negedge uut.gameclk);
        check_pos(20, 358, "back on the floor");
        if (uut.on_ground !== 1'b1) fail("not on the ground after landing");

        // ---- Facing and firing ----
        // The twins last walked left, so they face left. A projectile appears just
        // left of them (20 - 8 = 12), level with their middle (358 + 12 = 370),
        // and vanishes on the next tick at the left end of the level.
        // Holding the button down does not fire again once it has gone.
        check_int(uut.facing_left, 1, "facing left after walking left");
        btn_c = 1;
        @(negedge uut.gameclk);
        check_bullet(1, 12, 370, "fired left");
        @(negedge uut.gameclk);
        check_int(uut.bullet_active, 0, "projectile gone at the left end");
        @(negedge uut.gameclk);
        check_int(uut.bullet_active, 0, "holding the button does not fire again");
        btn_c = 0;

        // One step right turns the twins round
        hold(RIGHT, 1);
        check_pos(24, 358, "one step right");
        check_int(uut.facing_left, 0, "facing right");

        // Facing right, the projectile starts at 24 + 32 = 56 and flies 16 pixels
        // per tick. A second press while it is in flight is ignored.
        hold(CENTRE, 1);
        check_bullet(1, 56, 370, "fired right");
        repeat (1) @(negedge uut.gameclk);
        hold(CENTRE, 1);
        check_bullet(1, 88, 370, "only one projectile at a time");

        // ---- Enemies ----
        // The enemy is at x 200-231, y 358-389, in the BOTTOM half only, but the
        // projectile is in both halves, so it hits. It overlaps once its x passes
        // 192, at x 200: 7 ticks after 88.
        repeat (6) @(negedge uut.gameclk);
        check_bullet(1, 184, 370, "about to hit the enemy");
        repeat (1) @(negedge uut.gameclk);
        check_int(uut.bullet_active, 0, "projectile stopped by the enemy");
        check_int(uut.enemy_hit, 1, "enemy hit once");
        check_int(uut.enemy_alive, 1, "enemy survives one hit");

        // Walking into the enemy: touching starts at x 172 (172 + 32 > 200), and
        // the hit lands on the next tick: 20 damage, half a second of
        // invulnerability, a knockback of 8 pixels away from the enemy, and a hop
        // of 6 pixels. The top twin is hurt too, though nothing touches it.
        hold(RIGHT, 38);
        check_pos(164, 352, "knocked back on the first tick");
        check_int(uut.health, 80, "20 damage");
        check_int(uut.invul, 30, "invulnerable");

        // The knockback lasts 8 ticks in all, 64 pixels, whatever the buttons say.
        // Meanwhile the twins blink: hidden when bit 2 of the invulnerability
        // count is 0, such as at 27.
        check_int(uut.blk_visible, 1, "visible when first hit");
        hold(RIGHT, 3);
        check_int(uut.blk_visible, 0, "blinking");
        hold(RIGHT, 4);
        check_int(uut.blkpos_x, 108, "knockback over");
        check_int(uut.knock, 0, "knockback counter at 0");

        // Walking back in while invulnerable does no damage. 17 ticks walk from 108
        // to 176, overlapping the enemy since 172; by then the hop has landed.
        hold(RIGHT, 17);
        check_pos(176, 358, "standing in the enemy");
        check_int(uut.health, 80, "no damage while invulnerable");

        // Invulnerability ends 30 ticks after the hit, and standing in the enemy,
        // the next hit lands straight away, knocking the twins left again
        repeat (6) @(negedge uut.gameclk);
        check_int(uut.health, 80, "invulnerable until the end");
        repeat (1) @(negedge uut.gameclk);
        check_int(uut.health, 60, "hit again when invulnerability ends");
        check_pos(168, 352, "knocked back again");

        // Wait for the knockback and invulnerability to end: 64 pixels left, to 112
        repeat (40) @(negedge uut.gameclk);
        check_pos(112, 358, "after the second knockback");

        // With 20 health left, the next hit would leave 0, so the level restarts:
        // everything back to the start, the enemy unhurt, and full health. 15
        // ticks walk to x 172, touching the enemy; the hit lands on the 16th.
        set_health(20);
        hold(RIGHT, 15);
        check_pos(172, 358, "touching the enemy with 20 health");
        check_int(uut.health, 20, "not hit yet");
        hold(RIGHT, 1);
        check_int(uut.health, 100, "full health after the restart");
        check_pos(40, 358, "restarted at the start");
        check_cam(0, "camera after the restart");
        check_int(uut.facing_left, 0, "facing right after the restart");
        check_int(uut.enemy_alive, 1, "enemy alive after the restart");
        check_int(uut.enemy_hit, 0, "enemy unhurt after the restart");
        check_int(uut.invul, 0, "not invulnerable after the restart");
        check_int(uut.bullet_active, 0, "no projectile after the restart");

        // Two hits kill the enemy. From x 40 a projectile starts at 72 and reaches
        // the enemy at x 200 eight ticks later.
        hold(CENTRE, 1);
        repeat (8) @(negedge uut.gameclk);
        check_int(uut.enemy_hit, 1, "enemy hit once, from the start");
        check_int(uut.enemy_alive, 1, "enemy still alive");
        hold(CENTRE, 1);
        repeat (8) @(negedge uut.gameclk);
        check_int(uut.enemy_alive, 0, "enemy killed by the second hit");
        check_int(uut.bullet_active, 0, "projectile used up on the enemy");

        // Back to x 20 for the platform tests
        press(LEFT, 5); check_pos(20, 358, "back to x 20");

        // Walk under platform 0 (top half, x 300-459, top edge 280) and jump onto it.
        // The twins stop at 280 - 32 = 248 in BOTH halves, so the bottom twin
        // stands on thin air.
        press(RIGHT, 85); check_pos(360, 358, "under platform 0");
        check_int(uut.health, 100, "a dead enemy does no damage");
        press(UP, 1);
        repeat (40) @(negedge uut.gameclk);
        check_pos(360, 248, "landed on platform 0");
        if (uut.on_ground !== 1'b1) fail("not on the ground on platform 0");

        // Walk off the end of the platform: the twins fall back to the floor
        press(RIGHT, 40);
        repeat (30) @(negedge uut.gameclk);
        check_pos(520, 358, "fell off platform 0");

        // So far the twins stayed left of screen x 848, so the camera has not moved
        check_cam(0, "camera at the start");

        // Wall 0 (bottom half, x 760-783) stops the twins on the floor of BOTH
        // halves: they stop right against it, at 760 - 32 = 728
        press(RIGHT, 120); check_pos(728, 358, "stopped by wall 0");

        // Past wall 0: walking past screen x 848 scrolls the camera at walking speed
        teleport(900, 358, 52);
        press(RIGHT, 25); check_pos(1000, 358, "walked to x 1000");
        check_cam(1000 - 848, "camera following");

        // A projectile flies one screen width, 1280 pixels, then disappears: after
        // 79 moves of 16 pixels it is still flying, and the 80th ends it
        hold(CENTRE, 1);
        check_bullet(1, 1032, 370, "fired at x 1000");
        repeat (79) @(negedge uut.gameclk);
        check_bullet(1, 1032 + 16 * 79, 370, "still flying after 1264 pixels");
        repeat (1) @(negedge uut.gameclk);
        check_int(uut.bullet_active, 0, "gone after one screen width");

        // Wall 1 is in the TOP half, and stops the twins just the same
        press(RIGHT, 250); check_pos(1768, 358, "stopped by wall 1");
        check_cam(1768 - 848, "camera at wall 1");

        // The right end of the level, 2 pixels from the frame. The camera stops
        // at the end of the level.
        teleport(3700, 358, 2560);
        press(RIGHT, 100); check_pos(3796, 358, "right limit");
        check_cam(2560, "camera at the right end");

        // Walking left, wall 2 (bottom half, x 2840-2863) stops the twins at its
        // right side, and the camera follows them left
        press(LEFT, 300); check_pos(2864, 358, "stopped by wall 2 from the right");
        check_cam(2864 - 400, "camera following left");

        // The left end of the level
        teleport(600, 358, 0);
        press(LEFT, 200); check_pos(12, 358, "left limit");
        check_cam(0, "camera back at the left end");

        // Dropped from above, the twins land on top of wall 0 (top edge 220)
        teleport(760, 100, 0);
        repeat (40) @(negedge uut.gameclk);
        check_pos(760, 188, "standing on wall 0");

        // Pixels reaching the outputs, in raster order within one frame. The twins
        // are on top of wall 0 at (760,188), with full health and the enemy dead.
        check_pixel(5, 5, 12'hFFF, "border");
        check_pixel(32, 32, 12'h348, "background dot");
        check_pixel(100, 100, 12'h125, "background");
        check_pixel(770, 200, 12'hF80, "top twin");
        check_pixel(640, 205, 12'h125, "no platform 1 in the top half");
        check_pixel(380, 285, 12'hAAA, "platform 0 in the top half");
        check_pixel(770, 300, 12'h125, "no wall 0 in the top half");
        check_pixel(640, 400, 12'hFFF, "divider");
        check_pixel(21, 421, 12'hCCC, "health bar outline");
        check_pixel(30, 430, 12'h2C2, "health bar, full");
        check_pixel(221, 430, 12'h2C2, "health bar, last pixel of full health");
        check_pixel(770, 600, 12'hF80, "bottom twin");
        check_pixel(640, 605, 12'hAAA, "platform 1 in the bottom half");
        check_pixel(380, 685, 12'h125, "no platform 0 in the bottom half");
        check_pixel(770, 700, 12'h852, "wall 0 in the bottom half");
        check_pixel(210, 770, 12'h125, "dead enemy not drawn");

        // Blanking is applied at the top level too
        wait (uut.u_vga.hcount == 100);
        @(negedge uut.pixclk);
        if ({pix_r, pix_g, pix_b} !== 12'h000) fail("not blanked during hsync region");

        if (errors == 0)
            $display("game_top_tb: PASS");
        else
            $display("game_top_tb: FAIL with %0d errors", errors);
        $finish;
    end

    // A clock that never starts would otherwise leave the test hanging forever
    initial begin
        #50ms;
        $display("game_top_tb: FAIL, timed out");
        $finish;
    end

endmodule
