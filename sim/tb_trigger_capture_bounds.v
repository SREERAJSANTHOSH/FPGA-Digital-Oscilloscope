`timescale 1ns/1ps
`default_nettype none

module trigger_capture_case #(
    parameter integer SAMPLE_COUNT = 1
) (
    output reg done
);
    reg clk;
    reg reset;
    reg [7:0] sample;
    reg sample_valid;
    reg frame_ack;

    wire wr_en;
    wire wr_bank;
    wire [9:0] wr_addr;
    wire [7:0] wr_data;
    wire published_bank;
    wire frame_ready_toggle;
    wire triggered;

    integer write_count;
    integer sample_index;

    trigger_capture #(
        .SAMPLE_COUNT(SAMPLE_COUNT),
        .HYSTERESIS(8'd0)
    ) dut (
        .clk               (clk),
        .reset             (reset),
        .sample            (sample),
        .sample_valid      (sample_valid),
        .trigger_level     (8'd100),
        .rearm             (1'b0),
        .frame_ack         (frame_ack),
        .wr_en             (wr_en),
        .wr_bank           (wr_bank),
        .wr_addr           (wr_addr),
        .wr_data           (wr_data),
        .published_bank    (published_bank),
        .frame_ready_toggle(frame_ready_toggle),
        .triggered         (triggered)
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (wr_en) begin
            if (wr_bank !== 1'b1 || wr_addr !== write_count[9:0] ||
                wr_data !== sample) begin
                $display("FAIL: SAMPLE_COUNT=%0d write %0d bank=%0d addr=%0d data=%0d sample=%0d",
                         SAMPLE_COUNT, write_count, wr_bank, wr_addr,
                         wr_data, sample);
                $fatal(1);
            end
            write_count = write_count + 1;
        end
    end

    task push_sample;
        input [7:0] value;
        begin
            @(negedge clk);
            sample = value;
            sample_valid = 1'b1;
            @(negedge clk);
            sample_valid = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        sample = 8'd0;
        sample_valid = 1'b0;
        frame_ack = 1'b0;
        write_count = 0;
        done = 1'b0;

        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        // Above-threshold data cannot trigger until a below-threshold sample
        // arms the rising detector. Invalid gaps must not update trigger state.
        push_sample(8'd120);
        repeat (3) @(posedge clk);
        if (write_count != 0) begin
            $display("FAIL: SAMPLE_COUNT=%0d triggered before arming", SAMPLE_COUNT);
            $fatal(1);
        end

        push_sample(8'd99);
        repeat (2) @(posedge clk);
        push_sample(8'd100); // Exact equality is the crossing and address zero.

        for (sample_index = 1; sample_index < SAMPLE_COUNT;
             sample_index = sample_index + 1) begin
            if ((sample_index % 17) == 0)
                repeat (3) @(posedge clk);
            push_sample(8'd100 + sample_index[7:0]);
        end

        repeat (3) @(posedge clk);
        if (write_count != SAMPLE_COUNT) begin
            $display("FAIL: SAMPLE_COUNT=%0d wrote %0d samples",
                     SAMPLE_COUNT, write_count);
            $fatal(1);
        end
        if (published_bank !== 1'b1 || frame_ready_toggle !== 1'b1 ||
            triggered !== 1'b1) begin
            $display("FAIL: SAMPLE_COUNT=%0d did not publish and hold", SAMPLE_COUNT);
            $fatal(1);
        end

        // Acknowledgement releases the held record without another write.
        @(negedge clk);
        frame_ack = 1'b1;
        @(negedge clk);
        frame_ack = 1'b0;
        repeat (2) @(posedge clk);
        if (triggered !== 1'b0 || write_count != SAMPLE_COUNT) begin
            $display("FAIL: SAMPLE_COUNT=%0d did not re-arm cleanly", SAMPLE_COUNT);
            $fatal(1);
        end

        done = 1'b1;
    end
endmodule

module tb_trigger_capture_bounds;
    wire done_1;
    wire done_2;
    wire done_640;
    wire done_1024;

    trigger_capture_case #(.SAMPLE_COUNT(1)) case_1 (.done(done_1));
    trigger_capture_case #(.SAMPLE_COUNT(2)) case_2 (.done(done_2));
    trigger_capture_case #(.SAMPLE_COUNT(640)) case_640 (.done(done_640));
    trigger_capture_case #(.SAMPLE_COUNT(1024)) case_1024 (.done(done_1024));

    initial begin
        wait (done_1 && done_2 && done_640 && done_1024);
        $display("ALL TESTS PASSED: tb_trigger_capture_bounds");
        $finish;
    end

    initial begin
        #1000000;
        $display("FAIL: trigger_capture bounds watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
