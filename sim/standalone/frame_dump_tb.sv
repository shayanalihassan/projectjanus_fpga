`timescale 1ns / 1ps

// frame_dump_tb: captures what a monitor would see into image files: the start
// of the level, a projectile in flight, a hit from the enemy, and the twins
// after moving.
module frame_dump_tb;

    logic clk = 1'b0;
    logic btn_c = 0, btn_u = 0, btn_d = 0, btn_l = 0, btn_r = 0;
    logic [3:0] pix_r, pix_g, pix_b;
    logic hsync, vsync;

    game_top #(.TICK_DIVIDE(2)) uut (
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

    always #5 clk = ~clk;

    // Writes one frame as a plain-text PPM image, 4 bits per channel. A frame's
    // visible lines all fall between the end of one vsync pulse and the next.
    // The game is paused while the frame is drawn: with the fast test clock
    // there would otherwise be thousands of game ticks during one frame.
    task automatic dump_frame(input string name);
        int fd;
        fd = $fopen(name, "w");
        force uut.gameclk = 1'b0;
        @(negedge vsync);
        $fwrite(fd, "P3\n1280 800\n15\n");
        while (!vsync) begin
            @(negedge uut.pixclk);
            if (uut.u_vga.visible)
                $fwrite(fd, "%0d %0d %0d\n", pix_r, pix_g, pix_b);
        end
        release uut.gameclk;
        $fclose(fd);
    endtask

    task automatic ticks(input int n);
        repeat (n) @(negedge uut.gameclk);
    endtask

    initial begin
        dump_frame("frame_start.ppm");

        // Fire right from the start, and capture the projectile in flight
        ticks(1);
        btn_c = 1;
        ticks(1);
        btn_c = 0;
        ticks(4);
        dump_frame("frame_combat.ppm");

        // Let it hit the enemy, then walk into the enemy: the hit lands on the
        // 34th tick. Capture two ticks into the knockback.
        ticks(10);
        btn_r = 1;
        ticks(36);
        btn_r = 0;
        dump_frame("frame_hurt.ppm");

        // Once the knockback is over, move right and up
        ticks(40);
        btn_r = 1;
        btn_u = 1;
        ticks(100);
        btn_r = 0;
        btn_u = 0;
        dump_frame("frame_moved.ppm");

        $display("frame_dump_tb: wrote frame_start, frame_combat, frame_hurt and frame_moved");
        $finish;
    end

endmodule
