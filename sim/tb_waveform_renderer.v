`timescale 1ns/1ps
`default_nettype none

module tb_waveform_renderer;
    // From driving a new input pixel just before a rising edge to seeing its
    // RGB result, the current RAM model plus registered renderer takes two
    // rising edges. Keep this named so an intentional pipeline change needs
    // only an explicit expectation update rather than hidden test rewrites.
    localparam integer INPUT_TO_RGB_EDGES = 2;

    reg pixel_clk;
    reg reset;
    reg display_enable;
    reg [9:0] pixel_x;
    reg [9:0] pixel_y;
    reg trace_valid;
    wire [9:0] rd_addr;
    reg [7:0] rd_data;
    wire red;
    wire green;
    wire blue;

    reg [7:0] sample_memory [0:1023];
    integer memory_index;
    integer latency_index;

    waveform_renderer dut (
        .pixel_clk      (pixel_clk),
        .reset          (reset),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .trace_valid    (trace_valid),
        .rd_addr        (rd_addr),
        .rd_data        (rd_data),
        .red            (red),
        .green          (green),
        .blue           (blue)
    );

    always #5 pixel_clk = ~pixel_clk;

    // This is the synchronous-read behavior expected from sample_buffer.
    always @(posedge pixel_clk)
        rd_data <= sample_memory[rd_addr];

    task fail;
        input [8*160-1:0] message;
        begin
            $display("FAIL: %0s", message);
            $fatal(1);
        end
    endtask

    task expect_rgb;
        input expected_red;
        input expected_green;
        input expected_blue;
        input [8*120-1:0] description;
        begin
            if ({red, green, blue} !==
                {expected_red, expected_green, expected_blue}) begin
                $display("FAIL: %0s produced RGB %0b%0b%0b, expected %0b%0b%0b",
                         description, red, green, blue,
                         expected_red, expected_green, expected_blue);
                $fatal(1);
            end
        end
    endtask

    task settle_pixel_and_check;
        input [9:0] x;
        input [9:0] y;
        input [7:0] sample_value;
        input expected_red;
        input expected_green;
        input expected_blue;
        input [8*120-1:0] description;
        begin
            @(negedge pixel_clk);
            sample_memory[x] = sample_value;
            pixel_x = x;
            pixel_y = y;
            display_enable = 1'b1;

            // Hold the directed pixel beyond the documented pipeline so this
            // task checks color classification independently of alignment.
            repeat (INPUT_TO_RGB_EDGES + 1) @(posedge pixel_clk);
            #1;
            expect_rgb(expected_red, expected_green, expected_blue, description);
        end
    endtask

    initial begin
        pixel_clk = 1'b0;
        reset = 1'b1;
        display_enable = 1'b0;
        pixel_x = 10'd0;
        pixel_y = 10'd0;
        trace_valid = 1'b0;
        rd_data = 8'd0;
        for (memory_index = 0; memory_index < 1024;
             memory_index = memory_index + 1)
            sample_memory[memory_index] = 8'd0;

        repeat (3) @(posedge pixel_clk);
        #1;
        expect_rgb(1'b0, 1'b0, 1'b0, "reset blanking");

        @(negedge pixel_clk);
        reset = 1'b0;

        // Until a complete bank is published, trace pixels are suppressed but
        // the known grid/reference display remains available.
        settle_pixel_and_check(10'd10, 10'd240, 8'd128,
                               1'b1, 1'b1, 1'b0,
                               "invalid trace suppressed at center reference");
        trace_valid = 1'b1;

        // rd_addr is a direct lookup mapping and must cover the full 10-bit bus.
        pixel_x = 10'd777;
        #1;
        if (rd_addr !== 10'd777)
            fail("rd_addr does not directly track pixel_x");
        pixel_x = 10'd1023;
        #1;
        if (rd_addr !== 10'd1023)
            fail("rd_addr loses the top address bit");

        // Color priority: trace (green) overrides center (yellow) and grid.
        // sample 128 maps to y = 432 - (128 + 64) = 240.
        settle_pixel_and_check(10'd10, 10'd240, 8'd128,
                               1'b0, 1'b1, 1'b0,
                               "trace priority over center line");

        // Center line overrides the ordinary grid and background.
        settle_pixel_and_check(10'd10, 10'd240, 8'd0,
                               1'b1, 1'b1, 1'b0,
                               "center-line color");

        settle_pixel_and_check(10'd64, 10'd100, 8'd0,
                               1'b0, 1'b0, 1'b1,
                               "vertical grid at x=64");
        settle_pixel_and_check(10'd10, 10'd60, 8'd0,
                               1'b0, 1'b0, 1'b1,
                               "horizontal grid at y=60");
        settle_pixel_and_check(10'd10, 10'd100, 8'd0,
                               1'b0, 1'b0, 1'b0,
                               "background color");

        // A low-to-high sample transition maps from y=432 to y=50. At the
        // second x coordinate the renderer must fill between adjacent samples.
        @(negedge pixel_clk);
        sample_memory[10'd20] = 8'd0;
        pixel_x = 10'd20;
        pixel_y = 10'd200;
        display_enable = 1'b1;
        repeat (INPUT_TO_RGB_EDGES + 1) @(posedge pixel_clk);
        #1;
        expect_rgb(1'b0, 1'b0, 1'b0, "first point before connected transition");

        @(negedge pixel_clk);
        sample_memory[10'd21] = 8'd255;
        pixel_x = 10'd21;
        pixel_y = 10'd200;
        repeat (INPUT_TO_RGB_EDGES) @(posedge pixel_clk);
        #1;
        expect_rgb(1'b0, 1'b1, 1'b0, "connected transition segment");

        // Move onto the exact second sample so the active RGB remains green;
        // this isolates the following latency check from the line-history state.
        settle_pixel_and_check(10'd21, 10'd50, 8'd255,
                               1'b0, 1'b1, 1'b0,
                               "steady trace before blanking latency check");

        // x=0 is the start of a new trace row/frame and must not connect to
        // the previous sample. The surviving vertical-grid color proves that
        // the stale y=50 point was not joined to the new y=432 point.
        @(negedge pixel_clk);
        sample_memory[10'd0] = 8'd0;
        pixel_x = 10'd0;
        pixel_y = 10'd200;
        repeat (INPUT_TO_RGB_EDGES) @(posedge pixel_clk);
        #1;
        expect_rgb(1'b0, 1'b0, 1'b1,
                   "x=0 must break the previous connected segment");

        // Restore a persistent trace pixel for an unambiguous blanking test.
        settle_pixel_and_check(10'd21, 10'd50, 8'd255,
                               1'b0, 1'b1, 1'b0,
                               "steady trace before pipeline measurement");

        // Measure alignment independently: blanking driven before a rising
        // edge must not affect RGB before INPUT_TO_RGB_EDGES edges, and must
        // take effect exactly on that edge.
        @(negedge pixel_clk);
        display_enable = 1'b0;
        for (latency_index = 1;
             latency_index < INPUT_TO_RGB_EDGES;
             latency_index = latency_index + 1) begin
            @(posedge pixel_clk);
            #1;
            expect_rgb(1'b0, 1'b1, 1'b0,
                       "renderer changed RGB before expected pipeline latency");
        end
        @(posedge pixel_clk);
        #1;
        expect_rgb(1'b0, 1'b0, 1'b0,
                   "blanking at expected pipeline latency");

        repeat (3) @(posedge pixel_clk);
        #1;
        expect_rgb(1'b0, 1'b0, 1'b0, "sustained blanking");

        $display("ALL TESTS PASSED: tb_waveform_renderer");
        $finish;
    end

    initial begin
        #100000;
        fail("watchdog timeout");
    end
endmodule

`default_nettype wire
