// ps2_keyboard: reads a USB keyboard plugged into the Nexys A7's "USB HOST"
// port, and says which game keys are held down.
//
// The board's USB helper chip turns the keyboard into the old PS/2 signal: two
// wires, a clock (PS2_CLK) and data (PS2_DATA), both driven by the keyboard
// and high when idle. The keyboard sends one byte at a time as 11 bits:
//
//     start (0), 8 data bits (lowest first), parity, stop (1)
//
// and the data is valid on each FALLING edge of PS2_CLK (about 10-17 kHz).
//
// Each key press sends the key's "scan code"; releasing it sends F0 and then
// the same code. Arrow keys send E0 first (so releasing one is E0 F0 code).
// This module keeps one "held" flag per game key:
//
//     left:  left arrow (E0 6B) or A (1C)      right: right arrow (E0 74) or D (23)
//     up:    up arrow   (E0 75) or W (1D)      down:  down arrow  (E0 72) or S (1B)
//     fire:  space (29)                         reset: R (2D)
//
// The two wires come from outside the FPGA and change at any time, so each
// goes through two flip-flops first (a synchroniser), as for any outside
// signal. If a byte stops half way (for example the keyboard is unplugged),
// the bit count starts over after 1 ms with no clock edges.

module ps2_keyboard (
    input  logic clk,        // the 5 MHz clock
    input  logic ps2_clk,
    input  logic ps2_data,
    output logic key_left,
    output logic key_right,
    output logic key_up,
    output logic key_down,
    output logic key_fire,
    output logic key_reset
);

    // Synchronisers, then the last value of the clock to find falling edges
    logic [1:0] clk_sync  = 2'b11;
    logic [1:0] data_sync = 2'b11;
    logic       clk_prev  = 1'b1;
    always_ff @(posedge clk) begin
        clk_sync  <= {clk_sync[0], ps2_clk};
        data_sync <= {data_sync[0], ps2_data};
        clk_prev  <= clk_sync[1];
    end

    logic fall;
    assign fall = clk_prev && !clk_sync[1];

    // Collect the 11 bits of a byte
    logic [3:0]  bit_count = 4'd0;
    logic [10:0] frame     = 11'd0;   // filled from the top, so bit 0 ends up as the start bit
    logic [12:0] idle      = 13'd0;   // 5 MHz cycles since the last clock edge
    logic        got_byte  = 1'b0;    // a whole byte arrived on the last cycle
    logic [7:0]  byte_in   = 8'd0;

    always_ff @(posedge clk) begin
        got_byte <= 1'b0;
        if (fall) begin
            idle  <= 13'd0;
            frame <= {data_sync[1], frame[10:1]};
            if (bit_count == 4'd10) begin
                bit_count <= 4'd0;
                // frame[1] is the start bit after this shift; keep the byte if
                // the start bit is 0 and the stop bit (arriving now) is 1
                if (!frame[1] && data_sync[1]) begin
                    got_byte <= 1'b1;
                    byte_in  <= frame[9:2];
                end
            end else begin
                bit_count <= bit_count + 4'd1;
            end
        end else if (idle == 13'd5000) begin
            bit_count <= 4'd0;           // 1 ms without a clock edge: start over
        end else begin
            idle <= idle + 13'd1;
        end
    end

    // Turn bytes into held keys. "extended" remembers an E0, "release" an F0;
    // both apply to the next code byte only.
    logic extended = 1'b0;
    logic release_ = 1'b0;
    logic held_left = 1'b0, held_right = 1'b0, held_up = 1'b0, held_down = 1'b0, held_fire = 1'b0;
    logic held_reset = 1'b0;
    assign key_left  = held_left;
    assign key_right = held_right;
    assign key_up    = held_up;
    assign key_down  = held_down;
    assign key_fire  = held_fire;
    assign key_reset = held_reset;

    always_ff @(posedge clk) begin
        if (got_byte) begin
            if (byte_in == 8'hE0) begin
                extended <= 1'b1;
            end else if (byte_in == 8'hF0) begin
                release_ <= 1'b1;
            end else begin
                // A key code: pressed unless F0 came just before it
                case ({extended, byte_in})
                    {1'b1, 8'h6B}, {1'b0, 8'h1C}: held_left  <= !release_;
                    {1'b1, 8'h74}, {1'b0, 8'h23}: held_right <= !release_;
                    {1'b1, 8'h75}, {1'b0, 8'h1D}: held_up    <= !release_;
                    {1'b1, 8'h72}, {1'b0, 8'h1B}: held_down  <= !release_;
                    {1'b0, 8'h29}:                held_fire  <= !release_;
                    {1'b0, 8'h2D}:                held_reset <= !release_;
                    default: ;
                endcase
                extended <= 1'b0;
                release_ <= 1'b0;
            end
        end
    end

endmodule
