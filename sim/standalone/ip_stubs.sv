`timescale 1ns / 1ps

// Behavioural stand-ins for the Xilinx parts of the design, so that game_top can
// be simulated without Vivado. DO NOT add this file to the Vivado project: there
// the real IP and BUFG are used instead.

module BUFG (input logic I, output logic O);
    assign O = I;
endmodule

// 83.46 MHz
module clk_wiz_0 (output logic clk_out1 = 1'b0, input logic clk_in1);
    always #5.991 clk_out1 = ~clk_out1;
endmodule

// 5 MHz
module clk_wiz_1 (output logic clk_out1 = 1'b0, input logic clk_in1);
    always #100 clk_out1 = ~clk_out1;
endmodule
