`timescale 1ns/1ps
`default_nettype none

module tb_vga_sync_pipeline;
    reg pixel_clk;
    reg reset;
    reg hsync_in;
    reg vsync_in;
    wire hsync_out;
    wire vsync_out;

    vga_sync_pipeline dut (
        .pixel_clk (pixel_clk),
        .reset     (reset),
        .hsync_in  (hsync_in),
        .vsync_in  (vsync_in),
        .hsync_out (hsync_out),
        .vsync_out (vsync_out)
    );

    always #5 pixel_clk = ~pixel_clk;

    initial begin
        pixel_clk = 1'b0;
        reset = 1'b1;
        hsync_in = 1'b1;
        vsync_in = 1'b1;
        repeat (2) @(posedge pixel_clk);
        @(negedge pixel_clk);
        reset = 1'b0;

        hsync_in = 1'b0;
        @(posedge pixel_clk);
        #1;
        if (hsync_out !== 1'b1)
            $fatal(1, "FAIL: HSYNC changed after one pipeline edge");
        @(posedge pixel_clk);
        #1;
        if (hsync_out !== 1'b0)
            $fatal(1, "FAIL: HSYNC did not change after two pipeline edges");

        hsync_in = 1'b1;
        vsync_in = 1'b0;
        @(posedge pixel_clk);
        #1;
        if (hsync_out !== 1'b0 || vsync_out !== 1'b1)
            $fatal(1, "FAIL: sync outputs changed before two edges");
        @(posedge pixel_clk);
        #1;
        if (hsync_out !== 1'b1 || vsync_out !== 1'b0)
            $fatal(1, "FAIL: delayed HSYNC/VSYNC values are incorrect");

        $display("ALL TESTS PASSED: tb_vga_sync_pipeline");
        $finish;
    end

    initial begin
        #2000;
        $display("FAIL: vga_sync_pipeline watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
