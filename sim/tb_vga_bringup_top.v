`timescale 1ns/1ps
`default_nettype none

module tb_vga_bringup_top;
    reg clk_27m;
    reg reset_button_n;

    wire vga_hsync;
    wire vga_vsync;
    wire vga_red;
    wire vga_green;
    wire vga_blue;
    wire [5:0] led;

    vga_bringup_top #(
        .PATTERN_MODE(2'd0)
    ) dut (
        .clk_27m       (clk_27m),
        .reset_button_n(reset_button_n),
        .vga_hsync     (vga_hsync),
        .vga_vsync     (vga_vsync),
        .vga_red       (vga_red),
        .vga_green     (vga_green),
        .vga_blue      (vga_blue),
        .led           (led)
    );

    always #5 clk_27m = ~clk_27m;

    task wait_for_pixel;
        input [9:0] expected_x;
        input [9:0] expected_y;
        begin
            wait ((dut.pixel_x == expected_x) &&
                  (dut.pixel_y == expected_y));
            #1;
        end
    endtask

    initial begin
        clk_27m = 1'b0;
        reset_button_n = 1'b0;

        repeat (5) @(posedge clk_27m);
        if ({vga_red, vga_green, vga_blue} !== 3'b000) begin
            $display("FAIL: bring-up RGB was not blank during reset");
            $fatal(1);
        end

        @(negedge clk_27m);
        reset_button_n = 1'b1;
        wait (dut.pll_lock === 1'b1);
        wait (dut.pixel_reset === 1'b0);

        wait_for_pixel(10'd0, 10'd0);
        if ({vga_red, vga_green, vga_blue} !== 3'b111 ||
            vga_hsync !== 1'b1 || vga_vsync !== 1'b1) begin
            $display("FAIL: first color bar or idle sync is incorrect");
            $fatal(1);
        end

        wait_for_pixel(10'd80, 10'd0);
        if ({vga_red, vga_green, vga_blue} !== 3'b110) begin
            $display("FAIL: second color bar is not yellow");
            $fatal(1);
        end
        if (led[0] !== 1'b0 || led[5:1] !== 5'b11111) begin
            $display("FAIL: bring-up LED polarity is incorrect while locked");
            $fatal(1);
        end

        @(negedge clk_27m);
        dut.pll.force_unlock = 1'b1;
        wait (dut.pixel_reset === 1'b1);
        #1;
        if ({vga_red, vga_green, vga_blue} !== 3'b000 || led[0] !== 1'b1) begin
            $display("FAIL: PLL loss did not blank RGB and release the lock LED");
            $fatal(1);
        end

        @(negedge clk_27m);
        dut.pll.force_unlock = 1'b0;
        wait (dut.pll_lock === 1'b1);
        wait (dut.pixel_reset === 1'b0);
        wait_for_pixel(10'd0, 10'd0);
        if ({vga_red, vga_green, vga_blue} !== 3'b111) begin
            $display("FAIL: bring-up pattern did not recover after PLL relock");
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_vga_bringup_top");
        $finish;
    end

    initial begin
        #100000;
        $display("FAIL: vga_bringup_top watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
