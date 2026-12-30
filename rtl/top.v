`default_nettype none

// Corrected design-stage baseline for the Sipeed Tang Nano 9K.
// Generate the vendor module `Gowin_rPLL` separately in Gowin EDA:
// 27 MHz input, 25.2 MHz output, with `clkout`, `lock`, and `clkin` ports.
module top #(
    // ADC code where the rising-edge trigger fires (128 = mid-scale).
    parameter [7:0] TRIGGER_LEVEL = 8'd128
) (
    input  wire       clk_27m,
    input  wire       reset_button_n,
    input  wire       timebase_button_n,

    input  wire [7:0] adc_data,
    output wire       adc_clk,

    output wire       vga_hsync,
    output wire       vga_vsync,
    output wire       vga_red,
    output wire       vga_green,
    output wire       vga_blue,

    output wire [5:0] led
);
    wire pixel_clk;
    wire pll_lock;
    wire reset_async = ~reset_button_n;
    wire system_reset_async;
    wire acquisition_reset;
    wire pixel_reset;

    Gowin_rPLL pll (
        .clkout (pixel_clk),
        .lock   (pll_lock),
        .clkin  (clk_27m)
    );

    // Acquisition and display cooperate through a toggle acknowledgement.
    // Reset both sides if the pixel PLL unlocks so resetting the source toggle
    // cannot be mistaken for a valid event in the acquisition domain.
    assign system_reset_async = reset_async | ~pll_lock;

    reset_sync acquisition_reset_sync (
        .clk         (clk_27m),
        .async_reset (system_reset_async),
        .reset       (acquisition_reset)
    );

    reset_sync pixel_reset_sync (
        .clk         (pixel_clk),
        .async_reset (system_reset_async),
        .reset       (pixel_reset)
    );

    // The ADC conversion clock remains constant. Timebase selection decimates
    // which completed conversions are admitted to the capture pipeline.
    assign adc_clk = clk_27m;

    wire timebase_press;
    wire [2:0] timebase_setting;
    wire sample_tick;
    wire timebase_changed;
    wire capture_triggered;

    debounce timebase_debounce (
        .clk      (clk_27m),
        .reset    (acquisition_reset),
        .button_n (timebase_button_n),
        .press    (timebase_press)
    );

    timebase_divider timebase (
        .clk         (clk_27m),
        .reset       (acquisition_reset),
        .step        (timebase_press),
        .freeze      (capture_triggered),
        .setting     (timebase_setting),
        .sample_tick (sample_tick),
        .setting_changed(timebase_changed)
    );

    wire [7:0] sample;
    wire sample_valid;

    adc_interface adc_input (
        .clk          (clk_27m),
        .reset        (acquisition_reset),
        .sample_tick  (sample_tick),
        .adc_data     (adc_data),
        .sample       (sample),
        .sample_valid (sample_valid)
    );

    wire frame_end;
    wire frame_ack_acquisition;
    wire display_bank_adopted;

    event_cdc frame_ack_cdc (
        .src_clk   (pixel_clk),
        .src_reset (pixel_reset),
        .src_pulse (display_bank_adopted),
        .dst_clk   (clk_27m),
        .dst_reset (acquisition_reset),
        .dst_pulse (frame_ack_acquisition)
    );

    wire       buffer_write_enable;
    wire       buffer_write_bank;
    wire [9:0] buffer_write_addr;
    wire [7:0] buffer_write_data;
    wire       published_bank_acquisition;
    wire       frame_ready_toggle_acquisition;

    trigger_capture capture (
        .clk            (clk_27m),
        .reset          (acquisition_reset),
        .sample         (sample),
        .sample_valid   (sample_valid),
        .trigger_level  (TRIGGER_LEVEL),
        .rearm          (timebase_changed),
        .frame_ack      (frame_ack_acquisition),
        .wr_en          (buffer_write_enable),
        .wr_bank        (buffer_write_bank),
        .wr_addr        (buffer_write_addr),
        .wr_data        (buffer_write_data),
        .published_bank (published_bank_acquisition),
        .frame_ready_toggle(frame_ready_toggle_acquisition),
        .triggered      (capture_triggered)
    );

    wire display_enable;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;
    wire vga_hsync_raw;
    wire vga_vsync_raw;

    vga_controller video_timing (
        .pixel_clk      (pixel_clk),
        .reset          (pixel_reset),
        .hsync          (vga_hsync_raw),
        .vsync          (vga_vsync_raw),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .frame_start    (),
        .frame_end      (frame_end)
    );

    // The published bank is bundled with an explicit ready toggle and remains
    // stable while capture is held. Adopt it on the last blank pixel so the
    // address-zero RAM request of the next frame uses the new bank.
    wire display_bank;
    wire display_valid;

    display_bank_controller bank_controller (
        .pixel_clk           (pixel_clk),
        .reset               (pixel_reset),
        .frame_boundary      (frame_end),
        .published_bank_async(published_bank_acquisition),
        .frame_ready_toggle_async(frame_ready_toggle_acquisition),
        .display_bank        (display_bank),
        .display_valid       (display_valid),
        .bank_adopted        (display_bank_adopted)
    );

    wire [9:0] buffer_read_addr;
    wire [7:0] buffer_read_data;

    sample_buffer samples (
        .wr_clk  (clk_27m),
        .wr_en   (buffer_write_enable),
        .wr_bank (buffer_write_bank),
        .wr_addr (buffer_write_addr),
        .wr_data (buffer_write_data),
        .rd_clk  (pixel_clk),
        .rd_bank (display_bank),
        .rd_addr (buffer_read_addr),
        .rd_data (buffer_read_data)
    );

    waveform_renderer renderer (
        .pixel_clk      (pixel_clk),
        .reset          (pixel_reset),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .trace_valid    (display_valid),
        .rd_addr        (buffer_read_addr),
        .rd_data        (buffer_read_data),
        .red            (vga_red),
        .green          (vga_green),
        .blue           (vga_blue)
    );

    // Match raw sync to the synchronous-RAM plus registered-RGB latency.
    vga_sync_pipeline sync_pipeline (
        .pixel_clk (pixel_clk),
        .reset     (pixel_reset),
        .hsync_in  (vga_hsync_raw),
        .vsync_in  (vga_vsync_raw),
        .hsync_out (vga_hsync),
        .vsync_out (vga_vsync)
    );

    // Tang Nano LEDs are active-low in the official Sipeed example.
    assign led[0]   = ~capture_triggered;
    assign led[3:1] = ~timebase_setting;
    assign led[4]   = ~pll_lock;
    assign led[5]   = 1'b1;
endmodule

`default_nettype wire
