`default_nettype none

// Bring-up top that draws a stored sine wave with the real renderer, without
// an ADC. Create sine_rom.v first: python3 scripts/gen_sine_rom.py
module vga_sine_top (
    input  wire       clk_27m,
    input  wire       reset_button_n,
    output wire       vga_hsync,
    output wire       vga_vsync,
    output wire       vga_red,
    output wire       vga_green,
    output wire       vga_blue,
    output wire [5:0] led
);
    wire pixel_clk;
    wire pll_lock;
    wire pixel_reset;
    wire display_enable;
    wire hsync_raw;
    wire vsync_raw;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;
    wire [9:0] rd_addr;
    wire [7:0] rd_data;

    Gowin_rPLL pll (
        .clkout (pixel_clk),
        .lock   (pll_lock),
        .clkin  (clk_27m)
    );

    reset_sync pixel_reset_sync (
        .clk         (pixel_clk),
        .async_reset (~reset_button_n | ~pll_lock),
        .reset       (pixel_reset)
    );

    vga_controller video_timing (
        .pixel_clk      (pixel_clk),
        .reset          (pixel_reset),
        .hsync          (hsync_raw),
        .vsync          (vsync_raw),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .frame_start    (),
        .frame_end      ()
    );

    // The ROM holds 640 values. Keep the address in range during blanking.
    sine_rom wave (
        .clk  (pixel_clk),
        .addr ((rd_addr < 10'd640) ? rd_addr : 10'd0),
        .data (rd_data)
    );

    waveform_renderer renderer (
        .pixel_clk      (pixel_clk),
        .reset          (pixel_reset),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .trace_valid    (1'b1),
        .rd_addr        (rd_addr),
        .rd_data        (rd_data),
        .red            (vga_red),
        .green          (vga_green),
        .blue           (vga_blue)
    );

    vga_sync_pipeline sync_pipeline (
        .pixel_clk (pixel_clk),
        .reset     (pixel_reset),
        .hsync_in  (hsync_raw),
        .vsync_in  (vsync_raw),
        .hsync_out (vga_hsync),
        .vsync_out (vga_vsync)
    );

    // LEDs are active-low: LED0 lights only after the PLL locks.
    assign led[0]   = ~pll_lock;
    assign led[5:1] = 5'b11111;
endmodule

`default_nettype wire
