`timescale 1ns/1ps
`default_nettype none

module tb_vga_controller;
    localparam integer H_VISIBLE = 640;
    localparam integer H_FRONT   = 16;
    localparam integer H_SYNC    = 96;
    localparam integer H_BACK    = 48;
    localparam integer H_TOTAL   = H_VISIBLE + H_FRONT + H_SYNC + H_BACK;

    localparam integer V_VISIBLE = 480;
    localparam integer V_FRONT   = 10;
    localparam integer V_SYNC    = 2;
    localparam integer V_BACK    = 33;
    localparam integer V_TOTAL   = V_VISIBLE + V_FRONT + V_SYNC + V_BACK;
    localparam integer FRAME_PIXELS = H_TOTAL * V_TOTAL;

    reg pixel_clk;
    reg reset;

    wire hsync;
    wire vsync;
    wire display_enable;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;
    wire frame_start;
    wire frame_end;

    integer expected_x;
    integer expected_y;
    integer cycle_count;
    integer active_count;
    integer hsync_low_count;
    integer vsync_low_count;
    integer frame_start_count;
    reg expected_hsync;
    reg expected_vsync;
    reg expected_de;

    vga_controller dut (
        .pixel_clk      (pixel_clk),
        .reset          (reset),
        .hsync          (hsync),
        .vsync          (vsync),
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .frame_start    (frame_start),
        .frame_end      (frame_end)
    );

    always #5 pixel_clk = ~pixel_clk;

    task fail;
        input [8*160-1:0] message;
        begin
            $display("FAIL at expected pixel (%0d,%0d): %0s",
                     expected_x, expected_y, message);
            $fatal(1);
        end
    endtask

    task check_current_pixel;
        begin
            expected_hsync = !((expected_x >= H_VISIBLE + H_FRONT) &&
                               (expected_x < H_VISIBLE + H_FRONT + H_SYNC));
            expected_vsync = !((expected_y >= V_VISIBLE + V_FRONT) &&
                               (expected_y < V_VISIBLE + V_FRONT + V_SYNC));
            expected_de = (expected_x < H_VISIBLE) &&
                          (expected_y < V_VISIBLE);

            if (pixel_x !== expected_x[9:0] ||
                pixel_y !== expected_y[9:0])
                fail("pixel counters do not match the 800x525 raster");
            if (hsync !== expected_hsync)
                fail("hsync polarity or pulse boundary is incorrect");
            if (vsync !== expected_vsync)
                fail("vsync polarity or pulse boundary is incorrect");
            if (display_enable !== expected_de)
                fail("display_enable boundary is incorrect");
            if (frame_start !== ((expected_x == 0) && (expected_y == 0)))
                fail("frame_start must be asserted only at pixel (0,0)");
            if (frame_end !== ((expected_x == H_TOTAL - 1) &&
                               (expected_y == V_TOTAL - 1)))
                fail("frame_end must be asserted only at the final blank pixel");

            if (display_enable)
                active_count = active_count + 1;
            if (!hsync)
                hsync_low_count = hsync_low_count + 1;
            if (!vsync)
                vsync_low_count = vsync_low_count + 1;
            if (frame_start)
                frame_start_count = frame_start_count + 1;
        end
    endtask

    initial begin
        pixel_clk = 1'b0;
        reset = 1'b1;
        expected_x = 0;
        expected_y = 0;
        active_count = 0;
        hsync_low_count = 0;
        vsync_low_count = 0;
        frame_start_count = 0;

        repeat (3) @(posedge pixel_clk);
        #1;
        if (pixel_x !== 10'd0 || pixel_y !== 10'd0 ||
            hsync !== 1'b1 || vsync !== 1'b1 ||
            display_enable !== 1'b1 || frame_start !== 1'b1)
            fail("reset state is not the first visible pixel");

        @(negedge pixel_clk);
        reset = 1'b0;

        // Check every pixel in one complete frame, including every timing edge.
        for (cycle_count = 0;
             cycle_count < FRAME_PIXELS;
             cycle_count = cycle_count + 1) begin
            check_current_pixel();

            if (expected_x == H_TOTAL - 1) begin
                expected_x = 0;
                if (expected_y == V_TOTAL - 1)
                    expected_y = 0;
                else
                    expected_y = expected_y + 1;
            end else begin
                expected_x = expected_x + 1;
            end

            @(negedge pixel_clk);
        end

        if (pixel_x !== 10'd0 || pixel_y !== 10'd0 || frame_start !== 1'b1)
            fail("counters did not wrap exactly after one frame");
        if (active_count != H_VISIBLE * V_VISIBLE) begin
            $display("FAIL: active pixel count is %0d, expected %0d",
                     active_count, H_VISIBLE * V_VISIBLE);
            $fatal(1);
        end
        if (hsync_low_count != H_SYNC * V_TOTAL) begin
            $display("FAIL: hsync-low count is %0d, expected %0d",
                     hsync_low_count, H_SYNC * V_TOTAL);
            $fatal(1);
        end
        if (vsync_low_count != V_SYNC * H_TOTAL) begin
            $display("FAIL: vsync-low count is %0d, expected %0d",
                     vsync_low_count, V_SYNC * H_TOTAL);
            $fatal(1);
        end
        if (frame_start_count != 1) begin
            $display("FAIL: frame_start count is %0d, expected 1",
                     frame_start_count);
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_vga_controller");
        $finish;
    end

    initial begin
        #10000000;
        fail("watchdog timeout before a complete frame");
    end
endmodule

`default_nettype wire
