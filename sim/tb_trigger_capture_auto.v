`timescale 1ns/1ps
`default_nettype none

// Checks that a flat signal (no rising edge) is still captured by auto trigger.
module tb_trigger_capture_auto;
    reg clk = 1'b0;
    reg reset = 1'b1;
    wire wr_en, wr_bank, published_bank, frame_ready_toggle, triggered;
    wire [9:0] wr_addr;
    wire [7:0] wr_data;
    integer cycles = 0;
    integer writes = 0;

    trigger_capture #(.SAMPLE_COUNT(8), .AUTO_CYCLES(20)) dut (
        .clk(clk), .reset(reset), .sample(8'd200), .sample_valid(1'b1),
        .trigger_level(8'd128), .rearm(1'b0), .frame_ack(1'b0),
        .wr_en(wr_en), .wr_bank(wr_bank), .wr_addr(wr_addr), .wr_data(wr_data),
        .published_bank(published_bank),
        .frame_ready_toggle(frame_ready_toggle), .triggered(triggered)
    );

    always #5 clk = ~clk;

    always @(posedge clk) if (!reset) begin
        cycles = cycles + 1;
        if (wr_en) begin
            if (cycles <= 20 || wr_addr !== writes[9:0] || wr_data !== 8'd200) begin
                $display("FAIL: bad write at cycle %0d address %0d", cycles, wr_addr);
                $fatal(1);
            end
            writes = writes + 1;
        end
    end

    initial begin
        repeat (3) @(negedge clk);
        reset = 1'b0;
        repeat (60) @(negedge clk);
        if (writes != 8 || frame_ready_toggle !== 1'b1 || triggered !== 1'b1) begin
            $display("FAIL: writes=%0d toggle=%b", writes, frame_ready_toggle);
            $fatal(1);
        end
        $display("ALL TESTS PASSED: tb_trigger_capture_auto");
        $finish;
    end
endmodule

`default_nettype wire
