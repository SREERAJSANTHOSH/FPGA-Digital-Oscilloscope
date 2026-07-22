`timescale 1ns/1ps
`default_nettype none

module tb_event_cdc;
    reg src_clk;
    reg src_reset;
    reg src_pulse;
    reg dst_clk;
    reg dst_reset;

    wire dst_pulse;

    integer event_count;
    integer wait_cycles;
    integer event_index;
    reg previous_dst_pulse;

    event_cdc dut (
        .src_clk   (src_clk),
        .src_reset (src_reset),
        .src_pulse (src_pulse),
        .dst_clk   (dst_clk),
        .dst_reset (dst_reset),
        .dst_pulse (dst_pulse)
    );

    // Clocks have unrelated periods and a phase offset.
    always #5 src_clk = ~src_clk;
    initial begin
        #2;
        forever #7 dst_clk = ~dst_clk;
    end

    always @(posedge dst_clk) begin
        #1;
        if (dst_reset) begin
            previous_dst_pulse = 1'b0;
        end else begin
            if (dst_pulse && previous_dst_pulse) begin
                $display("FAIL: dst_pulse remained high for multiple dst clocks");
                $fatal(1);
            end
            if (dst_pulse)
                event_count = event_count + 1;
            previous_dst_pulse = dst_pulse;
        end
    end

    task send_source_event;
        begin
            @(negedge src_clk);
            src_pulse = 1'b1;
            @(negedge src_clk);
            src_pulse = 1'b0;
        end
    endtask

    task wait_for_event_count;
        input integer target_count;
        begin
            wait_cycles = 0;
            while ((event_count < target_count) && (wait_cycles < 12)) begin
                @(negedge dst_clk);
                wait_cycles = wait_cycles + 1;
            end
            if (event_count != target_count) begin
                $display("FAIL: received %0d events, expected %0d within timeout",
                         event_count, target_count);
                $fatal(1);
            end
        end
    endtask

    task ensure_no_additional_event;
        input integer expected_count;
        input integer destination_cycles;
        begin
            repeat (destination_cycles) @(negedge dst_clk);
            if (event_count != expected_count) begin
                $display("FAIL: unexpected duplicate event; count %0d, expected %0d",
                         event_count, expected_count);
                $fatal(1);
            end
        end
    endtask

    initial begin
        src_clk = 1'b0;
        src_reset = 1'b1;
        src_pulse = 1'b0;
        dst_clk = 1'b0;
        dst_reset = 1'b1;
        event_count = 0;
        previous_dst_pulse = 1'b0;

        repeat (4) @(posedge src_clk);
        @(negedge src_clk);
        src_reset = 1'b0;
        @(negedge dst_clk);
        dst_reset = 1'b0;

        ensure_no_additional_event(0, 5);

        // Each sufficiently separated source event must become exactly one
        // single-cycle destination pulse despite the asynchronous clocks.
        for (event_index = 1; event_index <= 6; event_index = event_index + 1) begin
            send_source_event();
            wait_for_event_count(event_index);
            ensure_no_additional_event(event_index, 4);
        end

        // Pulses asserted while the source domain is reset must be ignored.
        @(negedge src_clk);
        src_reset = 1'b1;
        send_source_event();
        repeat (2) @(posedge src_clk);
        @(negedge src_clk);
        src_reset = 1'b0;
        ensure_no_additional_event(6, 8);

        // Reset both domains and prove that event transfer starts cleanly again.
        @(negedge src_clk);
        src_reset = 1'b1;
        @(negedge dst_clk);
        dst_reset = 1'b1;
        event_count = 0;
        repeat (3) @(posedge src_clk);
        @(negedge src_clk);
        src_reset = 1'b0;
        repeat (3) @(posedge dst_clk);
        @(negedge dst_clk);
        dst_reset = 1'b0;
        send_source_event();
        wait_for_event_count(1);
        ensure_no_additional_event(1, 5);

        $display("ALL TESTS PASSED: tb_event_cdc");
        $finish;
    end

    initial begin
        #100000;
        $display("FAIL: event_cdc watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
