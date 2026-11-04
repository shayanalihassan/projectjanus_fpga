`timescale 1ns / 1ps

// Stand-ins for the Xilinx parts of the design, for the interactive simulator.
// live_main.cpp drives the clk port at the pixel rate, so one clk cycle is one
// pixel. DO NOT add this file to the Vivado project.

module BUFG (input logic I, output logic O);
    assign O = I;
endmodule

// Pixel clock: this is simply the clock the simulator drives
module clk_wiz_0 (output logic clk_out1, input logic clk_in1);
    assign clk_out1 = clk_in1;
endmodule

// 5 MHz relative to the pixel clock. It toggles every 83.46 / 5 / 2 = 8.346
// pixels, so the game clock keeps its real ratio of about one tick per frame.
module clk_wiz_1 (output logic clk_out1 = 1'b0, input logic clk_in1);
    logic [13:0] phase = 14'd0;

    always_ff @(posedge clk_in1) begin
        if (phase + 14'd1000 >= 14'd8346) begin
            phase    <= phase + 14'd1000 - 14'd8346;
            clk_out1 <= ~clk_out1;
        end else begin
            phase <= phase + 14'd1000;
        end
    end
endmodule
