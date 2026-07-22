`timescale 1ns/1ps
`default_nettype none

module tb_top;
    reg clk_27m;
    reg reset_button_n;
    reg timebase_button_n;
    reg [7:0] adc_data;

    wire adc_clk;
    wire vga_hsync;
    wire vga_vsync;
    wire vga_red;
    wire vga_green;
    wire vga_blue;
    wire [5:0] led;

    integer source_phase;
    integer acknowledgement_count;
    integer ready_count;
    integer adoption_count;
    reg previous_ready_toggle;

    top dut (
        .clk_27m          (clk_27m),
        .reset_button_n   (reset_button_n),
        .timebase_button_n(timebase_button_n),
        .adc_data         (adc_data),
        .adc_clk          (adc_clk),
        .vga_hsync        (vga_hsync),
        .vga_vsync        (vga_vsync),
        .vga_red          (vga_red),
        .vga_green        (vga_green),
        .vga_blue         (vga_blue),
        .led              (led)
    );

    // Faster than hardware for simulation; the functional PLL model preserves
    // the 27:25.2 ratio so acquisition and pixel edges drift asynchronously.
    always #5 clk_27m = ~clk_27m;

    // A deterministic offset-binary square wave crosses the fixed threshold.
    always @(posedge clk_27m) begin
        if (!reset_button_n || !dut.pll_lock) begin
            source_phase <= 0;
            adc_data <= 8'd80;
        end else begin
            if (source_phase == 63)
                source_phase <= 0;
            else
                source_phase <= source_phase + 1;

            if (source_phase < 32)
                adc_data <= 8'd80;
            else
                adc_data <= 8'd180;
        end
    end

    // Check ownership using the values sampled by the write port on this edge,
    // before state nonblocking assignments can hide a final write.
    always @(posedge clk_27m) begin
        if (!dut.acquisition_reset && dut.display_valid &&
            dut.buffer_write_enable &&
            (dut.buffer_write_bank == dut.display_bank)) begin
            $display("FAIL: acquisition wrote the displayed bank");
            $fatal(1);
        end
    end

    always @(posedge clk_27m) begin
        #1;
        if (dut.acquisition_reset) begin
            previous_ready_toggle = 1'b0;
        end else begin
            if (dut.frame_ready_toggle_acquisition != previous_ready_toggle)
                ready_count = ready_count + 1;
            previous_ready_toggle = dut.frame_ready_toggle_acquisition;

            if (dut.frame_ack_acquisition)
                acknowledgement_count = acknowledgement_count + 1;
        end
    end

    always @(posedge dut.pixel_clk) begin
        #1;
        if (!dut.pixel_reset && dut.display_bank_adopted)
            adoption_count = adoption_count + 1;
    end

    initial begin
        clk_27m = 1'b0;
        reset_button_n = 1'b0;
        timebase_button_n = 1'b1;
        adc_data = 8'd80;
        source_phase = 0;
        acknowledgement_count = 0;
        ready_count = 0;
        adoption_count = 0;
        previous_ready_toggle = 1'b0;

        repeat (8) @(posedge clk_27m);
        @(negedge clk_27m);
        reset_button_n = 1'b1;

        wait (dut.pll_lock === 1'b1);
        wait (dut.acquisition_reset === 1'b0 && dut.pixel_reset === 1'b0);
        if (adc_clk !== clk_27m) begin
            $display("FAIL: ADC clock is not continuous from clk_27m");
            $fatal(1);
        end

        // A complete capture must become visible and acknowledge exactly
        // through the frame-boundary handshake.
        wait (dut.display_valid === 1'b1);
        wait (dut.frame_ack_acquisition === 1'b1);
        @(negedge clk_27m);
        if (ready_count != 1 || adoption_count != 1 ||
            acknowledgement_count != 1) begin
            $display("FAIL: first handshake counts ready=%0d adopt=%0d ack=%0d",
                     ready_count, adoption_count, acknowledgement_count);
            $fatal(1);
        end

        // Let a second capture reach HOLD, then drop lock before its next frame
        // boundary. This exercises recovery from an unacknowledged publication.
        wait (ready_count == 2);
        if (adoption_count != 1 || acknowledgement_count != 1) begin
            $display("FAIL: second record was acknowledged before its boundary");
            $fatal(1);
        end
        @(negedge clk_27m);
        dut.pll.force_unlock = 1'b1;
        wait (dut.acquisition_reset === 1'b1 && dut.pixel_reset === 1'b1);
        repeat (3) @(posedge clk_27m);
        #1;
        if (dut.display_valid !== 1'b0 || dut.buffer_write_enable !== 1'b0) begin
            $display("FAIL: PLL loss did not clear display/capture ownership");
            $fatal(1);
        end
        if (led[4] !== 1'b1) begin
            $display("FAIL: active-low PLL-lock LED remained on while unlocked");
            $fatal(1);
        end

        @(negedge clk_27m);
        dut.pll.force_unlock = 1'b0;
        wait (dut.pll_lock === 1'b1);
        wait (dut.acquisition_reset === 1'b0 && dut.pixel_reset === 1'b0);
        wait (dut.display_valid === 1'b1);
        wait (dut.frame_ack_acquisition === 1'b1);
        @(negedge clk_27m);

        if (ready_count != 3 || adoption_count != 2 ||
            acknowledgement_count != 2) begin
            $display("FAIL: recovery handshake counts ready=%0d adopt=%0d ack=%0d",
                     ready_count, adoption_count, acknowledgement_count);
            $fatal(1);
        end

        if (led[4] !== 1'b0) begin
            $display("FAIL: active-low PLL-lock LED is not illuminated");
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_top");
        $finish;
    end

    initial begin
        #20000000;
        $display("FAIL: top-level PLL-loss recovery watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
