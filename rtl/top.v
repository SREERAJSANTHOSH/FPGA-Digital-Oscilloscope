`default_nettype none

// Top-level starter design for the Sipeed Tang Nano 9K.
// Generate the vendor module `Gowin_rPLL` separately in Gowin EDA:
// 27 MHz input, 25.2 MHz output, with `clkout`, `lock`, and `clkin` ports.
module top (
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
    wire acquisition_reset;
    wire pixel_reset;

    Gowin_rPLL pll (
        .clkout (pixel_clk),
        .lock   (pll_lock),
        .clkin  (clk_27m)
    );

    reset_sync acquisition_reset_sync (
        .clk         (clk_27m),
        .async_reset (reset_async),
        .reset       (acquisition_reset)
    );

    reset_sync pixel_reset_sync (
        .clk         (pixel_clk),
        .async_reset (reset_async | ~pll_lock),
        .reset       (pixel_reset)
    );

    // The ADC conversion clock remains constant. Timebase selection decimates
    // which completed conversions are admitted to the capture pipeline.
    assign adc_clk = clk_27m;

    wire timebase_press;
    wire [2:0] timebase_setting;
    wire sample_tick;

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
        .setting     (timebase_setting),
        .sample_tick (sample_tick)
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

    wire frame_start;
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
    wire       capture_triggered;

    trigger_capture capture (
        .clk            (clk_27m),
        .reset          (acquisition_reset),
        .sample         (sample),
        .sample_valid   (sample_valid),
        .trigger_level  (8'd128),
        .frame_ack      (frame_ack_acquisition),
        .wr_en          (buffer_write_enable),
        .wr_bank        (buffer_write_bank),
        .wr_addr        (buffer_write_addr),
        .wr_data        (buffer_write_data),
        .published_bank (published_bank_acquisition),
        .triggered      (capture_triggered)
    );

    wire display_enable;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;

    vga_controller video_timing (
        .pixel_clk      (pixel_clk),
        .reset          (pixel_reset),
        .hsync          (vga_hsync),
        .vsync          (vga_vsync),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .frame_start    (frame_start)
    );

    // The published bank remains stable for a complete acquisition. It is
    // synchronized and only adopted on a display frame boundary, preventing a
    // trace from switching banks halfway through a frame.
    reg published_bank_meta;
    reg published_bank_pixel;
    reg display_bank;
    reg display_bank_adopted_reg;

    assign display_bank_adopted = display_bank_adopted_reg;

    always @(posedge pixel_clk) begin
        if (pixel_reset) begin
            published_bank_meta  <= 1'b0;
            published_bank_pixel <= 1'b0;
            display_bank         <= 1'b0;
            display_bank_adopted_reg <= 1'b0;
        end else begin
            published_bank_meta  <= published_bank_acquisition;
            published_bank_pixel <= published_bank_meta;
            display_bank_adopted_reg <= 1'b0;
            if (frame_start && (published_bank_pixel != display_bank)) begin
                display_bank <= published_bank_pixel;
                display_bank_adopted_reg <= 1'b1;
            end
        end
    end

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
        .rd_addr        (buffer_read_addr),
        .rd_data        (buffer_read_data),
        .red            (vga_red),
        .green          (vga_green),
        .blue           (vga_blue)
    );

    // Tang Nano LEDs are active-low in the official Sipeed example.
    assign led[0]   = ~capture_triggered;
    assign led[3:1] = ~timebase_setting;
    assign led[4]   = pll_lock;
    assign led[5]   = 1'b1;
endmodule

`default_nettype wire
