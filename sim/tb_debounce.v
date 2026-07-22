`timescale 1ns/1ps
`default_nettype none

module tb_debounce;
    reg clk;
    reg reset;
    reg button_n;
    wire press;

    integer press_count;
    reg previous_press;

    debounce #(
        .COUNTER_BITS(3)
    ) dut (
        .clk      (clk),
        .reset    (reset),
        .button_n (button_n),
        .press    (press)
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        #1;
        if (press && previous_press) begin
            $display("FAIL: press lasted more than one clock");
            $fatal(1);
        end
        if (press)
            press_count = press_count + 1;
        previous_press = press;
    end

    task hold_button;
        input value;
        input integer clocks;
        begin
            @(negedge clk);
            button_n = value;
            repeat (clocks) @(posedge clk);
            #2;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        button_n = 1'b1;
        press_count = 0;
        previous_press = 1'b0;

        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        // Short alternating contacts must not reach the stable counter limit.
        hold_button(1'b0, 2);
        hold_button(1'b1, 2);
        hold_button(1'b0, 3);
        hold_button(1'b1, 4);
        if (press_count != 0) begin
            $display("FAIL: bounce created a false press");
            $fatal(1);
        end

        hold_button(1'b0, 14);
        if (press_count != 1) begin
            $display("FAIL: stable press count is %0d, expected 1", press_count);
            $fatal(1);
        end

        hold_button(1'b0, 12);
        if (press_count != 1) begin
            $display("FAIL: held button repeated the press event");
            $fatal(1);
        end

        hold_button(1'b1, 14);
        hold_button(1'b0, 14);
        if (press_count != 2) begin
            $display("FAIL: second stable press count is %0d, expected 2",
                     press_count);
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_debounce");
        $finish;
    end

    initial begin
        #10000;
        $display("FAIL: debounce watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
