`timescale 1ns / 1ps

// drawcon_tb: sweeps every pixel on the screen for several block positions and
// checks the colour against an independent model. Needs no IP.
module drawcon_tb;

    logic [10:0] blkpos_x = 0;
    logic [9:0]  blkpos_y = 0;
    logic [10:0] draw_x = 0;
    logic [9:0]  draw_y = 0;
    logic [3:0]  r, g, b;

    drawcon uut (
        .blkpos_x(blkpos_x),
        .blkpos_y(blkpos_y),
        .draw_x(draw_x),
        .draw_y(draw_y),
        .r(r),
        .g(g),
        .b(b)
    );

    int errors = 0;

    // Independent model of the level: platforms 0 and 2 are in the top half,
    // platform 1 in the bottom half. hy is the y position inside the half.
    function automatic bit platform_at(input int x, input int y, input int hy);
        if (y < 400)
            return (x >= 300 && x < 460 && hy >= 280 && hy < 296) ||
                   (x >= 820 && x < 980 && hy >= 120 && hy < 136);
        else
            return (x >= 560 && x < 720 && hy >= 200 && hy < 216);
    endfunction

    task automatic sweep(input int bx, input int by);
        int blk_pixels = 0;
        int plat_pixels = 0;
        int border_pixels = 0;
        int hy;                          // y position inside the current half
        bit in_blk, in_plat, in_border;
        logic [11:0] expected;

        blkpos_x = bx;
        blkpos_y = by;
        for (int y = 0; y < 800; y++) begin
            for (int x = 0; x < 1280; x++) begin
                draw_x = x;
                draw_y = y;
                #1;
                hy = (y >= 400) ? y - 400 : y;
                in_blk    = (x >= bx && x < bx + 32 && hy >= by && hy < by + 32);
                in_plat   = platform_at(x, y, hy);
                in_border = (x < 10 || x >= 1270 || hy < 10 || hy >= 390);
                if (in_blk) begin
                    expected = 12'hF80;
                    blk_pixels++;
                end else if (in_plat) begin
                    expected = 12'hAAA;
                    plat_pixels++;
                end else if (in_border) begin
                    expected = 12'hFFF;
                    border_pixels++;
                end else begin
                    expected = 12'h125;
                end
                if ({r, g, b} !== expected) begin
                    errors++;
                    if (errors <= 10)
                        $display("FAIL block (%0d,%0d) pixel (%0d,%0d): got %h, expected %h",
                                 bx, by, x, y, {r, g, b}, expected);
                end
            end
        end
        if (blk_pixels != 2 * 32 * 32) begin    // two twins
            errors++;
            $display("FAIL block (%0d,%0d): %0d block pixels", bx, by, blk_pixels);
        end
        $display("drawcon_tb: block (%0d,%0d): %0d block, %0d platform, %0d border pixels",
                 bx, by, blk_pixels, plat_pixels, border_pixels);
    endtask

    initial begin
        sweep(40, 358);    // starting position, on the floor
        sweep(360, 248);   // standing on platform 0
        sweep(600, 190);   // overlapping platform 1: the block must win
        sweep(12, 12);     // top-left limit
        sweep(1236, 358);  // bottom-right limit
        sweep(0, 0);       // overlapping the border: the block must win

        if (errors == 0)
            $display("drawcon_tb: PASS");
        else
            $display("drawcon_tb: FAIL with %0d errors", errors);
        $finish;
    end

endmodule
