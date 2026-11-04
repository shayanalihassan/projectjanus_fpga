`timescale 1ns / 1ps

// vga_out: generates the VGA sync pulses for 1280x800 @ 60 Hz, reports which
// pixel is currently being drawn, and blanks the colour outputs outside the
// visible region. Must be clocked at the pixel rate (83.46 MHz).
module vga_out (
    input  logic        clk,
    input  logic [3:0]  draw_r,
    input  logic [3:0]  draw_g,
    input  logic [3:0]  draw_b,
    output logic [3:0]  pix_r,
    output logic [3:0]  pix_g,
    output logic [3:0]  pix_b,
    output logic        hsync,
    output logic        vsync,
    output logic [10:0] curr_x,
    output logic [9:0]  curr_y
);

    // Horizontal timing, in pixel clocks
    localparam logic [10:0] H_MAX       = 11'd1679;
    localparam logic [10:0] H_SYNC_END  = 11'd135;
    localparam logic [10:0] H_VIS_START = 11'd336;
    localparam logic [10:0] H_VIS_END   = 11'd1615;

    // Vertical timing, in lines
    localparam logic [9:0] V_MAX       = 10'd827;
    localparam logic [9:0] V_SYNC_END  = 10'd2;
    localparam logic [9:0] V_VIS_START = 10'd27;
    localparam logic [9:0] V_VIS_END   = 10'd826;

    // The design has no reset input, so the counters rely on these power-up
    // values (they are also what stops them being X in simulation).
    logic [10:0] hcount = 11'd0;
    logic [9:0]  vcount = 10'd0;

    logic h_visible, v_visible, visible;

    // vcount only advances on the cycle where hcount wraps
    always_ff @(posedge clk) begin
        if (hcount == H_MAX) begin
            hcount <= 11'd0;
            if (vcount == V_MAX)
                vcount <= 10'd0;
            else
                vcount <= vcount + 10'd1;
        end else begin
            hcount <= hcount + 11'd1;
        end
    end

    // For this resolution hsync is active low and vsync is active high
    assign hsync = (hcount <= H_SYNC_END) ? 1'b0 : 1'b1;
    assign vsync = (vcount <= V_SYNC_END) ? 1'b1 : 1'b0;

    assign h_visible = (hcount >= H_VIS_START) && (hcount <= H_VIS_END);
    assign v_visible = (vcount >= V_VIS_START) && (vcount <= V_VIS_END);
    assign visible   = h_visible && v_visible;

    // Offset counters: (0,0) is the first visible pixel, (1279,799) the last.
    // These are combinational, so they line up with hcount/vcount on the same
    // cycle, and they rest at 0 during blanking.
    assign curr_x = h_visible ? (hcount - H_VIS_START) : 11'd0;
    assign curr_y = v_visible ? (vcount - V_VIS_START) : 10'd0;

    // Colour must be 0 outside the visible region
    assign pix_r = visible ? draw_r : 4'd0;
    assign pix_g = visible ? draw_g : 4'd0;
    assign pix_b = visible ? draw_b : 4'd0;

endmodule
