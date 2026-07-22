`timescale 1ns/1ps
`default_nettype none

module tb_vga_test_pattern;
    reg display_enable;
    reg [9:0] pixel_x;
    reg [9:0] pixel_y;
    reg [1:0] mode;
    wire red;
    wire green;
    wire blue;

    integer bar_index;
    reg [2:0] expected_bar [0:7];

    vga_test_pattern dut (
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .mode           (mode),
        .red            (red),
        .green          (green),
        .blue           (blue)
    );

    task expect_rgb;
        input [2:0] expected;
        input [8*100-1:0] description;
        begin
            #1;
            if ({red, green, blue} !== expected) begin
                $display("FAIL: %0s produced %0b%0b%0b, expected %0b",
                         description, red, green, blue, expected);
                $fatal(1);
            end
        end
    endtask

    initial begin
        expected_bar[0] = 3'b111;
        expected_bar[1] = 3'b110;
        expected_bar[2] = 3'b011;
        expected_bar[3] = 3'b010;
        expected_bar[4] = 3'b101;
        expected_bar[5] = 3'b100;
        expected_bar[6] = 3'b001;
        expected_bar[7] = 3'b000;

        display_enable = 1'b0;
        pixel_x = 10'd0;
        pixel_y = 10'd0;
        mode = 2'd0;
        expect_rgb(3'b000, "blanking");

        display_enable = 1'b1;
        pixel_y = 10'd100;
        for (bar_index = 0; bar_index < 8; bar_index = bar_index + 1) begin
            pixel_x = bar_index * 80;
            expect_rgb(expected_bar[bar_index], "color-bar start boundary");
            pixel_x = (bar_index * 80) + 79;
            expect_rgb(expected_bar[bar_index], "color-bar end boundary");
        end

        mode = 2'd1;
        pixel_x = 10'd64;
        pixel_y = 10'd100;
        expect_rgb(3'b001, "vertical grid");
        pixel_x = 10'd10;
        pixel_y = 10'd240;
        expect_rgb(3'b110, "center reference priority");
        pixel_y = 10'd100;
        expect_rgb(3'b000, "grid background");

        mode = 2'd2;
        pixel_x = 10'd0;
        pixel_y = 10'd200;
        expect_rgb(3'b100, "red border");
        pixel_x = 10'd320;
        pixel_y = 10'd240;
        expect_rgb(3'b011, "cyan diagonal");

        mode = 2'd3;
        pixel_x = 10'd639;
        pixel_y = 10'd479;
        expect_rgb(3'b111, "all-white mode");

        $display("ALL TESTS PASSED: tb_vga_test_pattern");
        $finish;
    end

    initial begin
        #1000;
        $display("FAIL: vga_test_pattern watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
