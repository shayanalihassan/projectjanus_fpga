`timescale 1ns / 1ps

// frame_dump_tb: captures what a monitor would see into image files, with the
// block first at its starting position and then after being moved.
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
    task automatic dump_frame(input int fd);
        @(negedge vsync);
        $fwrite(fd, "P3\n1280 800\n15\n");
        while (!vsync) begin
            @(negedge uut.pixclk);
            if (uut.u_vga.visible)
                $fwrite(fd, "%0d %0d %0d\n", pix_r, pix_g, pix_b);
        end
    endtask

    int fd;

    initial begin
        fd = $fopen("frame_start.ppm", "w");
        dump_frame(fd);
        $fclose(fd);

        // Move right and up while the next frame is being prepared
        @(negedge uut.gameclk);
        btn_r = 1;
        btn_u = 1;
        repeat (100) @(negedge uut.gameclk);
        btn_r = 0;
        btn_u = 0;

        fd = $fopen("frame_moved.ppm", "w");
        dump_frame(fd);
        $fclose(fd);

        $display("frame_dump_tb: wrote frame_start.ppm and frame_moved.ppm");
        $finish;
    end

endmodule
