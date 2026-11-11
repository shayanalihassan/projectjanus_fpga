`timescale 1ns / 1ps

// game_top_tb: tests the whole design: clocks, position logic and the pixels
// reaching the outputs. Needs both clock wizard IPs to be generated.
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

        // Walk under platform 0 (top half, x 300-459, top edge 280) and jump onto it.
        // The twins stop at 280 - 32 = 248 in BOTH halves, so the bottom twin
        // stands on thin air.
        press(RIGHT, 85); check_pos(360, 358, "under platform 0");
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

        // Centre button returns to the start, even with a direction held
        press(CENTRE | RIGHT, 1); check_pos(40, 358, "centre button");

        // Pixels reaching the outputs, in raster order within one frame
        check_pixel(5, 5, 12'hFFF, "border");
        check_pixel(32, 32, 12'h348, "background dot");
        check_pixel(100, 100, 12'h125, "background");
        check_pixel(640, 205, 12'h125, "no platform 1 in the top half");
        check_pixel(380, 285, 12'hAAA, "platform 0 in the top half");
        check_pixel(770, 300, 12'h125, "no wall 0 in the top half");
        check_pixel(50, 370, 12'hF80, "top twin");
        check_pixel(640, 400, 12'hFFF, "divider");
        check_pixel(640, 605, 12'hAAA, "platform 1 in the bottom half");
        check_pixel(380, 685, 12'h125, "no platform 0 in the bottom half");
        check_pixel(770, 700, 12'h852, "wall 0 in the bottom half");
        check_pixel(50, 770, 12'hF80, "bottom twin");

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
