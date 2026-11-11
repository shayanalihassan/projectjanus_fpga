`timescale 1ns / 1ps

// drawcon_tb: sweeps every pixel on the screen for several block and camera
// positions and checks the colour against an independent model. Needs no IP.
module drawcon_tb;

    logic [11:0] blkpos_x = 0;
    logic [9:0]  blkpos_y = 0;
    logic [11:0] cam_x = 0;
    logic [10:0] draw_x = 0;
    logic [9:0]  draw_y = 0;
    logic [3:0]  r, g, b;

    drawcon uut (
        .blkpos_x(blkpos_x),
        .blkpos_y(blkpos_y),
        .cam_x(cam_x),
        .draw_x(draw_x),
        .draw_y(draw_y),
        .r(r),
        .g(g),
        .b(b)
    );

    int errors = 0;

    // Independent model of the level: 12 platforms, 160 wide, 260 apart from
    // x = 300, even ones in the top half and odd ones in the bottom half.
    function automatic int top_of(input int i);
        case (i)
            0: return 280;  1: return 200;  2: return 120;  3: return 160;
            4: return 200;  5: return 140;  6: return 220;  7: return 280;
            8: return 200;  9: return 120; 10: return 180; default: return 240;
        endcase
    endfunction

    // wx is the level position, hy the y position inside the half
    function automatic bit platform_at(input int wx, input int y, input int hy);
        for (int i = 0; i < 12; i++) begin
            if ((y >= 400) == (i % 2 == 1) &&
                wx >= 300 + 260 * i && wx < 460 + 260 * i &&
                hy >= top_of(i) && hy < top_of(i) + 16)
                return 1;
        end
        return 0;
    endfunction

    // Walls: 24 wide, from their top down to the floor. Wall 0 is in the bottom
    // half at x 760, wall 1 in the top half at 1800, wall 2 in the bottom at 2840.
    function automatic bit wall_at(input int wx, input int y, input int hy);
        if (y >= 400)
            return (wx >= 760 && wx < 784 && hy >= 220) || (wx >= 2840 && wx < 2864 && hy >= 200);
        else
            return (wx >= 1800 && wx < 1824 && hy >= 240);
    endfunction

    task automatic sweep(input int bx, input int by, input int cam);
        int blk_pixels = 0;
        int plat_pixels = 0;
        int wall_pixels = 0;
        int dot_pixels = 0;
        int hy, wx;
        bit in_blk, in_frame, in_wall, in_plat, in_dot;
        logic [11:0] expected;

        blkpos_x = bx;
        blkpos_y = by;
        cam_x = cam;
        for (int y = 0; y < 800; y++) begin
            for (int x = 0; x < 1280; x++) begin
                draw_x = x;
                draw_y = y;
                #1;
                hy = (y >= 400) ? y - 400 : y;
                wx = x + cam;
                in_blk   = (wx >= bx && wx < bx + 32 && hy >= by && hy < by + 32);
                in_frame = (x < 10 || x >= 1270 || hy < 10 || hy >= 390);
                in_wall  = wall_at(wx, y, hy);
                in_plat  = platform_at(wx, y, hy);
                in_dot   = (wx % 64 == 32 || wx % 64 == 33) && (hy % 64 == 32 || hy % 64 == 33);
                if (in_blk) begin
                    expected = 12'hF80;
                    blk_pixels++;
                end else if (in_frame) begin
                    expected = 12'hFFF;
                end else if (in_wall) begin
                    expected = 12'h852;
                    wall_pixels++;
                end else if (in_plat) begin
                    expected = 12'hAAA;
                    plat_pixels++;
                end else if (in_dot) begin
                    expected = 12'h348;
                    dot_pixels++;
                end else begin
                    expected = 12'h125;
                end
                if ({r, g, b} !== expected) begin
                    errors++;
                    if (errors <= 10)
                        $display("FAIL block (%0d,%0d) camera %0d pixel (%0d,%0d): got %h, expected %h",
                                 bx, by, cam, x, y, {r, g, b}, expected);
                end
            end
        end
        if (blk_pixels != 2 * 32 * 32) begin    // two twins
            errors++;
            $display("FAIL block (%0d,%0d) camera %0d: %0d block pixels", bx, by, cam, blk_pixels);
        end
        $display("drawcon_tb: block (%0d,%0d) camera %0d: %0d block, %0d wall, %0d platform, %0d dot pixels",
                 bx, by, cam, blk_pixels, wall_pixels, plat_pixels, dot_pixels);
    endtask

    initial begin
        sweep(40, 358, 0);       // starting position, on the floor
        sweep(360, 248, 0);      // standing on platform 0
        sweep(600, 190, 0);      // overlapping platform 1: the block must win
        sweep(0, 0, 0);          // overlapping the frame: the block must win
        sweep(760, 188, 0);      // standing on wall 0
        sweep(1500, 100, 1000);  // camera part-way along the level
        sweep(3796, 358, 2560);  // right end of the level

        if (errors == 0)
            $display("drawcon_tb: PASS");
        else
            $display("drawcon_tb: FAIL with %0d errors", errors);
        $finish;
    end

endmodule
