`timescale 1ns / 1ps

// vga_out_tb: runs vga_out for two full frames and checks every output on every
// clock cycle against the timing numbers in the spec. Needs no IP.
module vga_out_tb;

    logic clk = 1'b0;
    logic [3:0] pix_r, pix_g, pix_b;
    logic hsync, vsync;
    logic [10:0] curr_x;
    logic [9:0]  curr_y;

    // Distinct values per channel, so swapped channels would be caught
    localparam logic [3:0] TEST_R = 4'hF;
    localparam logic [3:0] TEST_G = 4'hA;
    localparam logic [3:0] TEST_B = 4'h5;

    vga_out uut (
        .clk(clk),
        .draw_r(TEST_R),
        .draw_g(TEST_G),
        .draw_b(TEST_B),
        .pix_r(pix_r),
        .pix_g(pix_g),
        .pix_b(pix_b),
        .hsync(hsync),
        .vsync(vsync),
        .curr_x(curr_x),
        .curr_y(curr_y)
    );

    // 83.46 MHz pixel clock
    always #5.991 clk = ~clk;

    // Our own model of the counters, independent of the design. The first check
    // happens after the first rising edge, by when the design has counted to 1.
    int exp_h = 1;
    int exp_v = 0;

    int errors = 0;

    task automatic fail(input string what);
        errors++;
        if (errors <= 10)
            $display("FAIL at h=%0d v=%0d: %s", exp_h, exp_v, what);
    endtask

    int visible_pixels = 0;
    int hsync_low_cycles = 0;
    int vsync_high_cycles = 0;
    bit saw_first_pixel = 0;
    bit saw_last_pixel = 0;

    localparam int FRAMES = 2;
    localparam longint TOTAL_CYCLES = 64'd1680 * 64'd828 * FRAMES;

    bit exp_visible;

    initial begin
        for (longint cycle = 0; cycle < TOTAL_CYCLES; cycle++) begin
            @(negedge clk);

            if (uut.hcount != exp_h) fail("hcount wrong");
            if (uut.vcount != exp_v) fail("vcount wrong");

            if (hsync !== (exp_h > 135)) fail("hsync wrong");
            if (vsync !== (exp_v <= 2)) fail("vsync wrong");
            if (!hsync) hsync_low_cycles++;
            if (vsync) vsync_high_cycles++;

            exp_visible = (exp_h >= 336 && exp_h <= 1615 && exp_v >= 27 && exp_v <= 826);
            if (exp_visible) begin
                visible_pixels++;
                if (pix_r !== TEST_R || pix_g !== TEST_G || pix_b !== TEST_B)
                    fail("colour missing in visible region");
                if (curr_x !== exp_h - 336) fail("curr_x misaligned");
                if (curr_y !== exp_v - 27) fail("curr_y misaligned");
                if (curr_x == 0 && curr_y == 0) saw_first_pixel = 1;
                if (curr_x == 1279 && curr_y == 799) saw_last_pixel = 1;
            end else begin
                if (pix_r !== 4'd0 || pix_g !== 4'd0 || pix_b !== 4'd0)
                    fail("colour not blanked");
            end

            if (exp_h == 1679) begin
                exp_h = 0;
                exp_v = (exp_v == 827) ? 0 : exp_v + 1;
            end else begin
                exp_h++;
            end
        end

        if (visible_pixels != 1280 * 800 * FRAMES) fail("wrong visible pixel count");
        if (hsync_low_cycles != 136 * 828 * FRAMES) fail("wrong hsync pulse length");
        if (vsync_high_cycles != 1680 * 3 * FRAMES) fail("wrong vsync pulse length");
        if (!saw_first_pixel) fail("never saw pixel (0,0)");
        if (!saw_last_pixel) fail("never saw pixel (1279,799)");

        $display("vga_out_tb: %0d visible pixels checked over %0d frames", visible_pixels, FRAMES);
        if (errors == 0)
            $display("vga_out_tb: PASS");
        else
            $display("vga_out_tb: FAIL with %0d errors", errors);
        $finish;
    end

endmodule
