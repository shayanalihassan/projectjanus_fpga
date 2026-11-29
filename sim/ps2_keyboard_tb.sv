`timescale 1ns / 1ps

// ps2_keyboard_tb: pretends to be a keyboard. Sends real PS/2 bytes on the two
// wires (11 bits each, data changing while the clock is high, read on the
// falling edge) and checks which keys ps2_keyboard says are held.

module ps2_keyboard_tb;

    logic clk = 0;                  // 5 MHz, as on the board
    always #100 clk = ~clk;

    logic ps2_clk = 1, ps2_data = 1;
    logic key_left, key_right, key_up, key_down, key_fire, key_reset;
    int   errors = 0;

    ps2_keyboard uut (
        .clk(clk), .ps2_clk(ps2_clk), .ps2_data(ps2_data),
        .key_left(key_left), .key_right(key_right), .key_up(key_up),
        .key_down(key_down), .key_fire(key_fire), .key_reset(key_reset)
    );

    // One PS/2 bit: 40 us low and 40 us high, about 12.5 kHz like a real keyboard
    task automatic send_bit(input logic b);
        ps2_data = b;
        #20000 ps2_clk = 0;
        #40000 ps2_clk = 1;
        #20000;
    endtask

    // One byte: start bit, 8 data bits lowest first, odd parity, stop bit
    task automatic send_byte(input logic [7:0] value);
        send_bit(1'b0);
        for (int i = 0; i < 8; i++) send_bit(value[i]);
        send_bit(~^value);
        send_bit(1'b1);
        #100000;                    // a gap between bytes
    endtask

    task automatic check(input string what, input logic [4:0] expected);
        logic [4:0] got;
        got = {key_left, key_right, key_up, key_down, key_fire};
        if (got !== expected) begin
            $display("FAIL %-28s held {left,right,up,down,fire} = %b, expected %b", what, got, expected);
            errors++;
        end else begin
            $display("ok   %-28s held = %b", what, got);
        end
    endtask

    initial begin
        #10000;
        check("nothing pressed", 5'b00000);

        send_byte(8'hE0); send_byte(8'h74);                     // right arrow down
        check("right arrow pressed", 5'b01000);
        send_byte(8'h29);                                       // space down
        check("space as well", 5'b01001);
        send_byte(8'hE0); send_byte(8'hF0); send_byte(8'h74);   // right arrow up
        check("right arrow released", 5'b00001);
        send_byte(8'hF0); send_byte(8'h29);                     // space up
        check("space released", 5'b00000);

        send_byte(8'h1C);                                       // A down
        check("A (left) pressed", 5'b10000);
        send_byte(8'h1D);                                       // W down
        check("W (up) as well", 5'b10100);
        send_byte(8'hF0); send_byte(8'h1C);                     // A up
        send_byte(8'hF0); send_byte(8'h1D);                     // W up
        check("A and W released", 5'b00000);

        send_byte(8'hE0); send_byte(8'h75);                     // up arrow down
        send_byte(8'h1B);                                       // S down
        check("up arrow and S", 5'b00110);
        send_byte(8'hE0); send_byte(8'hF0); send_byte(8'h75);
        send_byte(8'hF0); send_byte(8'h1B);
        check("both released", 5'b00000);

        send_byte(8'h74);                                       // 74 WITHOUT E0 is keypad 6, not an arrow
        check("keypad 6 is ignored", 5'b00000);

        // A byte cut off after 4 bits (as if the keyboard were unplugged),
        // then more than 1 ms of silence, then a normal key press
        send_bit(1'b0); send_bit(1'b1); send_bit(1'b0); send_bit(1'b1);
        #1500000;
        send_byte(8'h23);                                       // D down
        check("D after a broken byte", 5'b01000);

        send_byte(8'hF0); send_byte(8'h23);                     // D up
        send_byte(8'h2D);                                       // R down: reset
        if (key_reset !== 1'b1) begin $display("FAIL R (reset) pressed"); errors++; end
        else $display("ok   R (reset) pressed");
        send_byte(8'hF0); send_byte(8'h2D);                     // R up
        if (key_reset !== 1'b0) begin $display("FAIL R (reset) released"); errors++; end
        else $display("ok   R (reset) released");

        if (errors == 0) $display("ps2_keyboard_tb: PASS");
        else             $display("ps2_keyboard_tb: FAIL with %0d errors", errors);
        $finish;
    end

endmodule
