`timescale 1ns/1ps
`default_nettype none

// Functional simulation model only. It models the 27:25.2 clock ratio;
// hardware must use the generated Gowin 27 MHz to 25.2 MHz rPLL.
module Gowin_rPLL (
    output reg  clkout,
    output reg  lock,
    input  wire clkin
);
    reg force_unlock;
    integer stable_cycles;

    initial begin
        clkout = 1'b0;
        lock = 1'b0;
        force_unlock = 1'b0;
        stable_cycles = 0;
    end

    // tb_top drives clkin with a 10 ns period. A 10.714 ns output period keeps
    // the hardware 27:25.2 clock ratio while ensuring genuinely asynchronous
    // clock phases in the CDC integration test.
    always #5.357 clkout = ~clkout;

    always @(posedge clkin) begin
        if (force_unlock) begin
            lock <= 1'b0;
            stable_cycles <= 0;
        end else if (!lock) begin
            if (stable_cycles == 4)
                lock <= 1'b1;
            else
                stable_cycles <= stable_cycles + 1;
        end
    end
endmodule

`default_nettype wire
