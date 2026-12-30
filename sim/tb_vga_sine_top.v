`timescale 1ns/1ps
`default_nettype none

// Runs just over one frame and checks that a green trace appears in most
// visible columns, only inside the vertical range of the sine wave.
module tb_vga_sine_top;
    reg clk_27m = 1'b0;
    reg reset_button_n = 1'b0;
    wire vga_hsync, vga_vsync, vga_red, vga_green, vga_blue;
    wire [5:0] led;
    reg [639:0] seen = 640'd0;
    reg [9:0] x1, x2, y1, y2;
    reg de1 = 1'b0, de2 = 1'b0;
    integer column, count;

    vga_sine_top dut (
        .clk_27m(clk_27m), .reset_button_n(reset_button_n),
        .vga_hsync(vga_hsync), .vga_vsync(vga_vsync), .vga_red(vga_red),
        .vga_green(vga_green), .vga_blue(vga_blue), .led(led)
    );

    always #5 clk_27m = ~clk_27m;

    // Coordinates delayed by the same two clocks as the RGB output.
    always @(posedge dut.pixel_clk) begin
        x1 <= dut.pixel_x; x2 <= x1;
        y1 <= dut.pixel_y; y2 <= y1;
        de1 <= dut.display_enable & ~dut.pixel_reset; de2 <= de1;
    end

    always @(negedge dut.pixel_clk) begin
        if (de2 && vga_green && !vga_red && !vga_blue) begin
            // Sine codes 28..228 map to screen rows 90..390.
            if (y2 < 10'd90 || y2 > 10'd390) begin
                $display("FAIL: trace outside range at x=%0d y=%0d", x2, y2);
                $fatal(1);
            end
            seen[x2] = 1'b1;
        end
    end

    initial begin
        repeat (8) @(negedge clk_27m);
        reset_button_n = 1'b1;
        wait (dut.pixel_reset === 1'b0);
        repeat (800 * 530) @(posedge dut.pixel_clk);
        count = 0;
        for (column = 0; column < 640; column = column + 1)
            count = count + seen[column];
        if (count != 640) begin
            $display("FAIL: trace seen in only %0d columns", count);
            $fatal(1);
        end
        $display("ALL TESTS PASSED: tb_vga_sine_top");
        $finish;
    end
endmodule

`default_nettype wire
