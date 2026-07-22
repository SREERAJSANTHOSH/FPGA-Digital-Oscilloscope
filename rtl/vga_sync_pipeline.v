`default_nettype none

// Matches raw VGA sync to the two-cycle RAM/renderer RGB pipeline.
module vga_sync_pipeline (
    input  wire pixel_clk,
    input  wire reset,
    input  wire hsync_in,
    input  wire vsync_in,
    output reg  hsync_out,
    output reg  vsync_out
);
    reg hsync_delay_1;
    reg vsync_delay_1;

    always @(posedge pixel_clk) begin
        if (reset) begin
            hsync_delay_1 <= 1'b1;
            hsync_out     <= 1'b1;
            vsync_delay_1 <= 1'b1;
            vsync_out     <= 1'b1;
        end else begin
            hsync_delay_1 <= hsync_in;
            hsync_out     <= hsync_delay_1;
            vsync_delay_1 <= vsync_in;
            vsync_out     <= vsync_delay_1;
        end
    end
endmodule

`default_nettype wire
