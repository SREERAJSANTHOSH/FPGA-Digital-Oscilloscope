`timescale 1ns/1ps
`default_nettype none

// Checks that small noise around the level does not trigger, and that a real
// rise from below (level - HYSTERESIS) does.
module tb_trigger_capture_hysteresis;
    reg clk = 1'b0;
    reg reset = 1'b1;
    reg [7:0] sample = 8'd130;
    reg sample_valid = 1'b0;
    wire wr_en, wr_bank, published_bank, frame_ready_toggle, triggered;
    wire [9:0] wr_addr;
    wire [7:0] wr_data;

    trigger_capture #(.SAMPLE_COUNT(8), .AUTO_CYCLES(0), .HYSTERESIS(8'd4)) dut (
        .clk(clk), .reset(reset), .sample(sample), .sample_valid(sample_valid),
        .trigger_level(8'd128), .rearm(1'b0), .frame_ack(1'b0),
        .wr_en(wr_en), .wr_bank(wr_bank), .wr_addr(wr_addr), .wr_data(wr_data),
        .published_bank(published_bank),
        .frame_ready_toggle(frame_ready_toggle), .triggered(triggered)
    );

    always #5 clk = ~clk;

    task push;
        input [7:0] value;
        input expected;
        begin
            @(negedge clk);
            sample = value;
            sample_valid = 1'b1;
            #1;
            if (triggered !== expected) begin
                $display("FAIL: sample %0d triggered=%b", value, triggered);
                $fatal(1);
            end
            @(negedge clk);
            sample_valid = 1'b0;
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        reset = 1'b0;
        push(8'd126, 1'b0); push(8'd129, 1'b0);  // noise
        push(8'd124, 1'b0); push(8'd130, 1'b0);  // exactly level-4: not armed
        push(8'd123, 1'b0); push(8'd126, 1'b0);  // armed, still below level
        push(8'd128, 1'b1);                      // real crossing
        $display("ALL TESTS PASSED: tb_trigger_capture_hysteresis");
        $finish;
    end
endmodule

`default_nettype wire
