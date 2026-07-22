`timescale 1ns/1ps
`default_nettype none

module tb_timebase_divider;
    reg clk;
    reg reset;
    reg step;
    reg freeze;

    wire [2:0] setting;
    wire sample_tick;
    wire setting_changed;

    integer cycle_index;
    integer tick_count;

    timebase_divider dut (
        .clk         (clk),
        .reset       (reset),
        .step        (step),
        .freeze      (freeze),
        .setting     (setting),
        .sample_tick (sample_tick),
        .setting_changed(setting_changed)
    );

    always #5 clk = ~clk;

    task fail;
        input [8*160-1:0] message;
        begin
            $display("FAIL: %0s", message);
            $fatal(1);
        end
    endtask

    task select_next_setting;
        input [2:0] expected_setting;
        begin
            @(negedge clk);
            step = 1'b1;
            @(negedge clk);
            step = 1'b0;

            if (setting !== expected_setting) begin
                $display("FAIL: setting is %0d, expected %0d",
                         setting, expected_setting);
                $fatal(1);
            end
            if (sample_tick !== 1'b0)
                fail("step must suppress sample_tick and restart the divider");
            if (setting_changed !== 1'b1)
                fail("applied step did not pulse setting_changed");
        end
    endtask

    task verify_divisor;
        input integer divisor;
        begin
            tick_count = 0;
            for (cycle_index = 1;
                 cycle_index <= (2 * divisor);
                 cycle_index = cycle_index + 1) begin
                @(posedge clk);
                #1;
                if ((cycle_index % divisor) == 0) begin
                    if (sample_tick !== 1'b1) begin
                        $display("FAIL: missing tick at cycle %0d for divisor %0d",
                                 cycle_index, divisor);
                        $fatal(1);
                    end
                    tick_count = tick_count + 1;
                end else if (sample_tick !== 1'b0) begin
                    $display("FAIL: early tick at cycle %0d for divisor %0d",
                             cycle_index, divisor);
                    $fatal(1);
                end
            end

            if (tick_count != 2) begin
                $display("FAIL: observed %0d ticks for divisor %0d, expected 2",
                         tick_count, divisor);
                $fatal(1);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        step = 1'b0;
        freeze = 1'b0;

        repeat (3) @(posedge clk);
        #1;
        if (setting !== 3'd2 || sample_tick !== 1'b0 ||
            setting_changed !== 1'b0)
            fail("reset must select divide-by-16 with sample_tick low");

        @(negedge clk);
        reset = 1'b0;
        verify_divisor(16);

        select_next_setting(3'd3);
        verify_divisor(64);

        select_next_setting(3'd4);
        verify_divisor(256);

        select_next_setting(3'd0);
        verify_divisor(1);

        select_next_setting(3'd1);
        verify_divisor(4);

        select_next_setting(3'd2);
        verify_divisor(16);

        // A step during capture must not change the active divider. It is
        // applied once, immediately after the capture releases freeze.
        @(negedge clk);
        freeze = 1'b1;
        step = 1'b1;
        @(negedge clk);
        step = 1'b0;
        repeat (20) @(posedge clk);
        #1;
        if (setting !== 3'd2)
            fail("timebase changed while freeze was asserted");
        @(negedge clk);
        freeze = 1'b0;
        @(posedge clk);
        #1;
        if (setting !== 3'd3 || sample_tick !== 1'b0 ||
            setting_changed !== 1'b1)
            fail("deferred step was not applied after freeze");

        // A second reset must restore the documented power-on timebase.
        @(negedge clk);
        reset = 1'b1;
        repeat (2) @(posedge clk);
        #1;
        if (setting !== 3'd2 || sample_tick !== 1'b0 ||
            setting_changed !== 1'b0)
            fail("reset did not restore divide-by-16");

        $display("ALL TESTS PASSED: tb_timebase_divider");
        $finish;
    end

    initial begin
        #1000000;
        fail("watchdog timeout");
    end
endmodule

`default_nettype wire
