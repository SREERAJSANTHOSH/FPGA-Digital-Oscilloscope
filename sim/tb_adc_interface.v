`timescale 1ns/1ps
`default_nettype none

module tb_adc_interface;
    reg clk;
    reg reset;
    reg sample_tick;
    reg [7:0] adc_data;
    wire [7:0] sample;
    wire sample_valid;

    adc_interface dut (
        .clk          (clk),
        .reset        (reset),
        .sample_tick  (sample_tick),
        .adc_data     (adc_data),
        .sample       (sample),
        .sample_valid (sample_valid)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        sample_tick = 1'b0;
        adc_data = 8'h12;

        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;
        adc_data = 8'h34;
        repeat (2) @(posedge clk);
        #1;
        if (sample !== 8'h00 || sample_valid !== 1'b0) begin
            $display("FAIL: ADC data changed without sample_tick");
            $fatal(1);
        end

        @(negedge clk);
        sample_tick = 1'b1;
        adc_data = 8'ha5;
        @(posedge clk);
        #1;
        if (sample !== 8'ha5 || sample_valid !== 1'b1) begin
            $display("FAIL: selected ADC sample was not registered");
            $fatal(1);
        end

        @(negedge clk);
        sample_tick = 1'b0;
        adc_data = 8'h5a;
        @(posedge clk);
        #1;
        if (sample !== 8'ha5 || sample_valid !== 1'b0) begin
            $display("FAIL: sample hold or valid pulse length is incorrect");
            $fatal(1);
        end

        @(negedge clk);
        reset = 1'b1;
        @(posedge clk);
        #1;
        if (sample !== 8'h00 || sample_valid !== 1'b0) begin
            $display("FAIL: ADC interface reset values are incorrect");
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_adc_interface");
        $finish;
    end

    initial begin
        #2000;
        $display("FAIL: adc_interface watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
