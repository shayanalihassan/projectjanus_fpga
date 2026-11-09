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

    task automatic sweep(input int bx, input int by);
        int blk_pixels = 0;
        int border_pixels = 0;
        int hy;                          // NEW: y position inside the current half
        bit in_blk, in_border;
        logic [11:0] expected;

        blkpos_x = bx;
        blkpos_y = by;
        for (int y = 0; y < 800; y++) begin
            for (int x = 0; x < 1280; x++) begin
                draw_x = x;
                draw_y = y;
                #1;
                hy = (y >= 400) ? y - 400 : y;                                   // NEW
                in_blk    = (x >= bx && x < bx + 32 && hy >= by && hy < by + 32); // CHANGED
                in_border = (x < 10 || x >= 1270 || hy < 10 || hy >= 390);        // CHANGED
                if (in_blk) begin
                    expected = 12'hF80;
                    blk_pixels++;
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
        if (blk_pixels != 2 * 32 * 32) begin    // CHANGED: two twins now
            errors++;
            $display("FAIL block (%0d,%0d): %0d block pixels", bx, by, blk_pixels);
        end
        $display("drawcon_tb: block (%0d,%0d): %0d block pixels, %0d border pixels",
                 bx, by, blk_pixels, border_pixels);
    endtask

    initial begin
        sweep(624, 184);   // centre of a half
        sweep(12, 12);     // top-left limit
        sweep(1236, 356);  // bottom-right limit
        sweep(0, 0);       // overlapping the border: the block must win

        if (errors == 0)
            $display("drawcon_tb: PASS");
        else
            $display("drawcon_tb: FAIL with %0d errors", errors);
        $finish;
    end

endmodule
