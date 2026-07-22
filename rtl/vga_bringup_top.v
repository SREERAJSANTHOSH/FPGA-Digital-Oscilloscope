`default_nettype none

// ADC-independent hardware top for validating the Tang Nano 9K toolchain,
// generated pixel PLL, constraints, VGA wiring, and monitor compatibility.
module vga_bringup_top #(
    parameter [1:0] PATTERN_MODE = 2'd0
) (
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
    wire pattern_enable = display_enable & ~pixel_reset;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;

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
        .hsync          (vga_hsync),
        .vsync          (vga_vsync),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .frame_start    (),
        .frame_end      ()
    );

    vga_test_pattern pattern (
        .display_enable (pattern_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .mode           (PATTERN_MODE),
        .red            (vga_red),
        .green          (vga_green),
        .blue           (vga_blue)
    );

    // LEDs are active-low: LED0 lights only after the PLL locks.
    assign led[0]   = ~pll_lock;
    assign led[5:1] = 5'b11111;
endmodule

`default_nettype wire
