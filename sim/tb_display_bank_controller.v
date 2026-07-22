`timescale 1ns/1ps
`default_nettype none

module tb_display_bank_controller;
    reg pixel_clk;
    reg reset;
    reg frame_boundary;
    reg published_bank_async;
    reg frame_ready_toggle_async;

    wire display_bank;
    wire display_valid;
    wire bank_adopted;

    integer adoption_count;
    reg previous_bank_adopted;

    display_bank_controller dut (
        .pixel_clk               (pixel_clk),
        .reset                   (reset),
        .frame_boundary          (frame_boundary),
        .published_bank_async    (published_bank_async),
        .frame_ready_toggle_async(frame_ready_toggle_async),
        .display_bank            (display_bank),
        .display_valid           (display_valid),
        .bank_adopted            (bank_adopted)
    );

    always #5 pixel_clk = ~pixel_clk;

    always @(posedge pixel_clk) begin
        #1;
        if (reset) begin
            previous_bank_adopted = 1'b0;
        end else begin
            if (bank_adopted && previous_bank_adopted) begin
                $display("FAIL: bank_adopted lasted more than one pixel clock");
                $fatal(1);
            end
            if (bank_adopted)
                adoption_count = adoption_count + 1;
            previous_bank_adopted = bank_adopted;
        end
    end

    task pulse_boundary;
        begin
            @(negedge pixel_clk);
            frame_boundary = 1'b1;
            @(negedge pixel_clk);
            frame_boundary = 1'b0;
            repeat (2) @(posedge pixel_clk);
            #1;
        end
    endtask

    task publish_record;
        input bank;
        input ready_toggle;
        begin
            // Bundled data is made stable before the request toggle.
            @(negedge pixel_clk);
            published_bank_async = bank;
            repeat (2) @(posedge pixel_clk);
            @(negedge pixel_clk);
            frame_ready_toggle_async = ready_toggle;
            // Allow both two-flop synchronizers to settle.
            repeat (4) @(posedge pixel_clk);
            #1;
        end
    endtask

    task expect_adoptions;
        input integer expected;
        begin
            if (adoption_count != expected) begin
                $display("FAIL: adoption count %0d, expected %0d",
                         adoption_count, expected);
                $fatal(1);
            end
        end
    endtask

    initial begin
        pixel_clk = 1'b0;
        reset = 1'b1;
        frame_boundary = 1'b0;
        published_bank_async = 1'b0;
        frame_ready_toggle_async = 1'b0;
        adoption_count = 0;
        previous_bank_adopted = 1'b0;

        repeat (3) @(posedge pixel_clk);
        @(negedge pixel_clk);
        reset = 1'b0;

        // No request means no adoption and no read of uninitialized memory.
        pulse_boundary();
        expect_adoptions(0);
        if (display_valid !== 1'b0) begin
            $display("FAIL: display became valid before a complete capture");
            $fatal(1);
        end

        // A request can synchronize mid-frame but must wait for the explicit
        // final-blank-pixel boundary before changing the display bank.
        publish_record(1'b1, 1'b1);
        expect_adoptions(0);
        if (display_bank !== 1'b0 || display_valid !== 1'b0) begin
            $display("FAIL: first record was adopted outside the boundary");
            $fatal(1);
        end

        pulse_boundary();
        expect_adoptions(1);
        if (display_bank !== 1'b1 || display_valid !== 1'b1) begin
            $display("FAIL: first record was not adopted correctly");
            $fatal(1);
        end

        pulse_boundary();
        expect_adoptions(1);

        publish_record(1'b0, 1'b0);
        expect_adoptions(1);
        if (display_bank !== 1'b1) begin
            $display("FAIL: second record changed the bank mid-frame");
            $fatal(1);
        end

        pulse_boundary();
        expect_adoptions(2);
        if (display_bank !== 1'b0) begin
            $display("FAIL: second record selected the wrong bank");
            $fatal(1);
        end

        // The top-level contract resets both sides of the handshake together
        // on button reset or PLL loss. That reset must not emit a false ack.
        @(negedge pixel_clk);
        reset = 1'b1;
        published_bank_async = 1'b0;
        frame_ready_toggle_async = 1'b0;
        repeat (3) @(posedge pixel_clk);
        @(negedge pixel_clk);
        reset = 1'b0;
        repeat (4) @(posedge pixel_clk);
        pulse_boundary();
        expect_adoptions(2);
        if (display_valid !== 1'b0) begin
            $display("FAIL: reset retained a stale valid record");
            $fatal(1);
        end

        publish_record(1'b1, 1'b1);
        pulse_boundary();
        expect_adoptions(3);
        if (display_bank !== 1'b1 || display_valid !== 1'b1) begin
            $display("FAIL: handshake did not recover after shared reset");
            $fatal(1);
        end

        $display("ALL TESTS PASSED: tb_display_bank_controller");
        $finish;
    end

    initial begin
        #10000;
        $display("FAIL: display_bank_controller watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
