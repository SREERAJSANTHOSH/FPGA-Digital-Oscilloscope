`timescale 1ns/1ps
`default_nettype none

module tb_trigger_capture;
    localparam integer TEST_SAMPLES = 8;

    reg clk;
    reg reset;
    reg [7:0] sample;
    reg sample_valid;
    reg [7:0] trigger_level;
    reg rearm;
    reg frame_ack;

    wire wr_en;
    wire wr_bank;
    wire [9:0] wr_addr;
    wire [7:0] wr_data;
    wire published_bank;
    wire frame_ready_toggle;
    wire triggered;

    integer write_count;
    integer expected_addr;
    reg expected_bank;

    trigger_capture #(
        .SAMPLE_COUNT(TEST_SAMPLES)
    ) dut (
        .clk            (clk),
        .reset          (reset),
        .sample         (sample),
        .sample_valid   (sample_valid),
        .trigger_level  (trigger_level),
        .rearm          (rearm),
        .frame_ack      (frame_ack),
        .wr_en          (wr_en),
        .wr_bank        (wr_bank),
        .wr_addr        (wr_addr),
        .wr_data        (wr_data),
        .published_bank (published_bank),
        .frame_ready_toggle(frame_ready_toggle),
        .triggered      (triggered)
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (wr_en) begin
            if (wr_bank !== expected_bank) begin
                $display("FAIL: bank %0d, expected %0d", wr_bank, expected_bank);
                $fatal(1);
            end
            if (wr_addr !== expected_addr[9:0]) begin
                $display("FAIL: address %0d, expected %0d", wr_addr, expected_addr);
                $fatal(1);
            end
            write_count = write_count + 1;
            expected_addr = expected_addr + 1;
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

    task acknowledge_frame;
        begin
            @(negedge clk);
            frame_ack = 1'b1;
            @(negedge clk);
            frame_ack = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        sample = 8'd0;
        sample_valid = 1'b0;
        trigger_level = 8'd100;
        rearm = 1'b0;
        frame_ack = 1'b0;
        write_count = 0;
        expected_addr = 0;
        expected_bank = 1'b1;

        $dumpfile("trigger_capture.vcd");
        $dumpvars(0, tb_trigger_capture);

        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        // A timebase change flushes a crossing already waiting in the ADC
        // pipeline, preventing sample zero from using the previous cadence.
        push_sample(8'd90);
        @(negedge clk);
        sample = 8'd110;
        sample_valid = 1'b1;
        rearm = 1'b1;
        @(negedge clk);
        sample_valid = 1'b0;
        rearm = 1'b0;
        repeat (2) @(posedge clk);
        if (write_count != 0 || triggered !== 1'b0) begin
            $display("FAIL: rearm did not flush a pipelined crossing");
            $fatal(1);
        end

        // Arm again, then capture the crossing plus 7 samples.
        push_sample(8'd90);
        @(negedge clk);
        sample = 8'd110;
        sample_valid = 1'b1;
        #1;
        if (triggered !== 1'b1) begin
            $display("FAIL: triggered did not freeze the timebase on the crossing cycle");
            $fatal(1);
        end
        @(negedge clk);
        sample_valid = 1'b0;
        push_sample(8'd111);
        push_sample(8'd112);
        push_sample(8'd113);
        push_sample(8'd114);
        push_sample(8'd115);
        push_sample(8'd116);
        push_sample(8'd117);

        repeat (2) @(posedge clk);
        if (write_count != TEST_SAMPLES) begin
            $display("FAIL: captured %0d samples, expected %0d",
                     write_count, TEST_SAMPLES);
            $fatal(1);
        end
        if (published_bank !== 1'b1 || triggered !== 1'b1) begin
            $display("FAIL: first frame was not published and held");
            $fatal(1);
        end
        if (frame_ready_toggle !== 1'b1) begin
            $display("FAIL: first frame did not toggle ready");
            $fatal(1);
        end

        // Extra samples must not modify the held frame.
        push_sample(8'd120);
        if (write_count != TEST_SAMPLES) begin
            $display("FAIL: write occurred while capture was held");
            $fatal(1);
        end
        if (frame_ready_toggle !== 1'b1) begin
            $display("FAIL: ready toggled more than once while held");
            $fatal(1);
        end

        // Frame acknowledgement re-arms acquisition on the other bank.
        acknowledge_frame();
        expected_addr = 0;
        expected_bank = 1'b0;
        push_sample(8'd80);
        push_sample(8'd105);
        push_sample(8'd106);
        push_sample(8'd107);
        push_sample(8'd108);
        push_sample(8'd109);
        push_sample(8'd110);
        push_sample(8'd111);
        push_sample(8'd112);

        repeat (2) @(posedge clk);
        if (write_count != 2 * TEST_SAMPLES) begin
            $display("FAIL: second capture count is %0d", write_count);
            $fatal(1);
        end
        if (published_bank !== 1'b0) begin
            $display("FAIL: second bank was not published");
            $fatal(1);
        end
        if (frame_ready_toggle !== 1'b0) begin
            $display("FAIL: second frame did not toggle ready");
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_trigger_capture");
        $finish;
    end

    initial begin
        #10000;
        $display("FAIL: trigger_capture watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
