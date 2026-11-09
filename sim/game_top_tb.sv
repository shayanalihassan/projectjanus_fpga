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
        check_pos(624, 184, "power-up position");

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

        // Each direction moves 4 pixels per tick
        press(RIGHT, 5); check_pos(644, 184, "right");
        press(LEFT, 10); check_pos(604, 184, "left");
        press(DOWN, 5);  check_pos(604, 204, "down");
        press(UP, 10);   check_pos(604, 164, "up");

        // No button held: the block stays put
        repeat (10) @(negedge uut.gameclk);
        check_pos(604, 164, "idle");

        // Centre button returns to the centre
        press(CENTRE, 1); check_pos(624, 184, "centre button");

        // Hold each direction for far longer than it takes to reach the edge.
        // Start at 624, move in steps of 4: the last legal stops are 2 pixels
        // short of the border on all four sides.
        press(RIGHT, 400); check_pos(1236, 184, "right limit");
        press(DOWN, 400);  check_pos(1236, 356, "bottom limit");
        press(LEFT, 400);  check_pos(12, 356, "left limit");
        press(UP, 400);    check_pos(12, 12, "top limit");

        // Centre button overrides a direction held at the same time
        press(CENTRE | RIGHT, 1); check_pos(624, 184, "centre beats direction");

        // Pixels reaching the outputs, in raster order within one frame
        check_pixel(5, 5, 12'hFFF, "border");
        check_pixel(100, 100, 12'h125, "background");
        check_pixel(640, 200, 12'hF80, "top twin");
        check_pixel(640, 400, 12'hFFF, "divider");
        check_pixel(640, 600, 12'hF80, "bottom twin");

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
