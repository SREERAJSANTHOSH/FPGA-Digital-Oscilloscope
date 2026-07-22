`default_nettype none

// Synchronizes a capture-ready toggle and its stable bundled bank value into
// the pixel domain, then adopts that bank only at a safe frame boundary.
//
// The producer must set published_bank_async before toggling
// frame_ready_toggle_async, then hold the bank stable until bank_adopted has
// crossed back. Both sides of the ready/acknowledge channel must share a reset
// epoch; top.v resets them together when the pixel PLL is unlocked.
module display_bank_controller (
    input  wire pixel_clk,
    input  wire reset,
    input  wire frame_boundary,
    input  wire published_bank_async,
    input  wire frame_ready_toggle_async,
    output reg  display_bank,
    output reg  display_valid,
    output reg  bank_adopted
);
    reg published_bank_meta;
    reg published_bank_sync;
    reg frame_ready_meta;
    reg frame_ready_sync;
    reg frame_ready_seen;

    always @(posedge pixel_clk) begin
        if (reset) begin
            published_bank_meta <= 1'b0;
            published_bank_sync <= 1'b0;
            frame_ready_meta    <= 1'b0;
            frame_ready_sync    <= 1'b0;
            frame_ready_seen    <= 1'b0;
            display_bank        <= 1'b0;
            display_valid       <= 1'b0;
            bank_adopted        <= 1'b0;
        end else begin
            published_bank_meta <= published_bank_async;
            published_bank_sync <= published_bank_meta;
            frame_ready_meta    <= frame_ready_toggle_async;
            frame_ready_sync    <= frame_ready_meta;
            bank_adopted        <= 1'b0;

            if (frame_boundary &&
                (frame_ready_sync != frame_ready_seen)) begin
                display_bank     <= published_bank_sync;
                display_valid    <= 1'b1;
                frame_ready_seen <= frame_ready_sync;
                bank_adopted     <= 1'b1;
            end
        end
    end
endmodule

`default_nettype wire
