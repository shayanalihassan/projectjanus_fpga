// board_io: shows the twins' health on the board itself, besides the screen.
//
//   - The 16 LEDs are a health bar: all lit at full health (100), going out
//     from the left (LED 15) as health drops. LED i is lit while
//     health * 16 > i * 100, so each LED is worth 100 / 16 = 6.25 health.
//   - The 8-digit 7-segment display shows "HP" on the left and the health as
//     a number on the right, for example  HP   100.
//
// The 8 digits share the same 7 segment wires (CA to CG), so only one digit
// can be lit at a time. The display is multiplexed: a counter picks one digit
// at a time, turns on its anode (AN) and puts that digit's pattern on the
// segments. Each digit is lit for 1/8 of the time, switching about 600 times
// a second, so the eye sees all 8 at once. Anodes and segments are active low
// (0 = on), as wired on the Nexys A7.

module board_io (
    input  logic        clk,      // the 5 MHz clock
    input  logic [6:0]  health,   // 0 to 100
    output logic [15:0] led,
    output logic [6:0]  seg,      // {CG, CF, CE, CD, CC, CB, CA}, active low
    output logic        dp,       // decimal point, active low (kept off)
    output logic [7:0]  an        // one per digit, active low; AN[0] is the right-most
);

    // LEDs: one comparison per LED, all at once
    for (genvar i = 0; i < 16; i++) begin : g_led
        assign led[i] = health * 16 > i * 100;
    end

    // Health as three decimal digits. Health is at most 100, so the hundreds
    // digit is 0 or 1; dividing by the constant 10 is built as plain logic.
    logic [6:0] rest;
    logic [3:0] hundreds, tens, ones;
    assign hundreds = (health >= 100) ? 4'd1 : 4'd0;
    assign rest     = (health >= 100) ? health - 7'd100 : health;
    assign tens     = rest / 10;
    assign ones     = rest % 10;

    // Segment patterns, active high, in the order {a, b, c, d, e, f, g}
    localparam logic [6:0] BLANK  = 7'b0000000;
    localparam logic [6:0] LETTER_H = 7'b0110111;
    localparam logic [6:0] LETTER_P = 7'b1100111;

    function automatic logic [6:0] digit_pattern(input logic [3:0] d);
        case (d)
            4'd0: return 7'b1111110;
            4'd1: return 7'b0110000;
            4'd2: return 7'b1101101;
            4'd3: return 7'b1111001;
            4'd4: return 7'b0110011;
            4'd5: return 7'b1011011;
            4'd6: return 7'b1011111;
            4'd7: return 7'b1110000;
            4'd8: return 7'b1111111;
            4'd9: return 7'b1111011;
            default: return BLANK;
        endcase
    endfunction

    // Which digit is lit: the top 3 bits of a 16-bit counter on the 5 MHz
    // clock, so each digit gets 2^13 cycles = 1.6 ms, and all 8 take 13 ms
    logic [15:0] refresh = 16'd0;
    logic [2:0]  which;
    always_ff @(posedge clk)
        refresh <= refresh + 16'd1;
    assign which = refresh[15:13];

    // The pattern for the digit being lit. Digits 7 and 6 (left) spell HP;
    // digits 2, 1 and 0 (right) are the number, with leading zeros left blank.
    logic [6:0] pattern;   // {a, ..., g}, active high
    always_comb begin
        case (which)
            3'd7:    pattern = LETTER_H;
            3'd6:    pattern = LETTER_P;
            3'd2:    pattern = (hundreds != 0) ? digit_pattern(hundreds) : BLANK;
            3'd1:    pattern = (hundreds != 0 || tens != 0) ? digit_pattern(tens) : BLANK;
            3'd0:    pattern = digit_pattern(ones);
            default: pattern = BLANK;
        endcase
    end

    // Outputs, active low. seg is {g, f, e, d, c, b, a}: reverse the pattern.
    assign seg = ~{pattern[0], pattern[1], pattern[2], pattern[3], pattern[4], pattern[5], pattern[6]};
    assign dp  = 1'b1;
    assign an  = ~(8'b1 << which);

endmodule
