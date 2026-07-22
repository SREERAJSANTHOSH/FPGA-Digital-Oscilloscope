`timescale 1ns/1ps
`default_nettype none

module tb_reset_sync;
    reg clk;
    reg async_reset;
    wire reset;

    reset_sync dut (
        .clk         (clk),
        .async_reset (async_reset),
        .reset       (reset)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 1'b0;
        async_reset = 1'b1;
        #1;
        if (reset !== 1'b1) begin
            $display("FAIL: reset did not assert asynchronously");
            $fatal(1);
        end

        @(negedge clk);
        async_reset = 1'b0;
        @(posedge clk);
        #1;
        if (reset !== 1'b1) begin
            $display("FAIL: reset released after only one clock");
            $fatal(1);
        end
        @(posedge clk);
        #1;
        if (reset !== 1'b0) begin
            $display("FAIL: reset did not release synchronously after two clocks");
            $fatal(1);
        end

        #3;
        async_reset = 1'b1;
        #1;
        if (reset !== 1'b1) begin
            $display("FAIL: mid-cycle reset assertion was not immediate");
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_reset_sync");
        $finish;
    end

    initial begin
        #1000;
        $display("FAIL: reset_sync watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
