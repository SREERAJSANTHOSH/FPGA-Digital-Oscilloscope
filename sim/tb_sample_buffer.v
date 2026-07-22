`timescale 1ns/1ps
`default_nettype none

module tb_sample_buffer;
    reg wr_clk;
    reg wr_en;
    reg wr_bank;
    reg [9:0] wr_addr;
    reg [7:0] wr_data;

    reg rd_clk;
    reg rd_bank;
    reg [9:0] rd_addr;
    wire [7:0] rd_data;

    integer address_index;
    reg [7:0] expected_data;

    sample_buffer dut (
        .wr_clk  (wr_clk),
        .wr_en   (wr_en),
        .wr_bank (wr_bank),
        .wr_addr (wr_addr),
        .wr_data (wr_data),
        .rd_clk  (rd_clk),
        .rd_bank (rd_bank),
        .rd_addr (rd_addr),
        .rd_data (rd_data)
    );

    // Deliberately unrelated clock periods exercise the independent ports.
    always #5 wr_clk = ~wr_clk;
    always #7 rd_clk = ~rd_clk;

    task write_word;
        input bank;
        input [9:0] address;
        input [7:0] data;
        begin
            @(negedge wr_clk);
            wr_en = 1'b1;
            wr_bank = bank;
            wr_addr = address;
            wr_data = data;
            @(negedge wr_clk);
            wr_en = 1'b0;
        end
    endtask

    task attempt_disabled_write;
        input bank;
        input [9:0] address;
        input [7:0] data;
        begin
            @(negedge wr_clk);
            wr_en = 1'b0;
            wr_bank = bank;
            wr_addr = address;
            wr_data = data;
            @(negedge wr_clk);
        end
    endtask

    task read_and_check;
        input bank;
        input [9:0] address;
        input [7:0] expected;
        begin
            @(negedge rd_clk);
            rd_bank = bank;
            rd_addr = address;
            // rd_data is synchronous: the value is valid after the next
            // rd_clk rising edge, observed here at the following falling edge.
            @(negedge rd_clk);
            if (rd_data !== expected) begin
                $display("FAIL: bank %0d address %0d read %02x, expected %02x",
                         bank, address, rd_data, expected);
                $fatal(1);
            end
        end
    endtask

    initial begin
        wr_clk = 1'b0;
        wr_en = 1'b0;
        wr_bank = 1'b0;
        wr_addr = 10'd0;
        wr_data = 8'd0;
        rd_clk = 1'b0;
        rd_bank = 1'b0;
        rd_addr = 10'd0;

        // Fill both complete banks with different, address-dependent patterns.
        for (address_index = 0;
             address_index < 1024;
             address_index = address_index + 1)
            write_word(1'b0, address_index[9:0],
                       address_index[7:0] ^ 8'h5a);

        for (address_index = 0;
             address_index < 1024;
             address_index = address_index + 1)
            write_word(1'b1, address_index[9:0],
                       ~(address_index[7:0] ^ 8'ha5));

        // Read every location back through the independent synchronous port.
        for (address_index = 0;
             address_index < 1024;
             address_index = address_index + 1) begin
            expected_data = address_index[7:0] ^ 8'h5a;
            read_and_check(1'b0, address_index[9:0], expected_data);
        end

        for (address_index = 0;
             address_index < 1024;
             address_index = address_index + 1) begin
            expected_data = ~(address_index[7:0] ^ 8'ha5);
            read_and_check(1'b1, address_index[9:0], expected_data);
        end

        // wr_en must protect existing data, including the bank boundaries.
        attempt_disabled_write(1'b0, 10'd0, 8'hff);
        attempt_disabled_write(1'b1, 10'd1023, 8'h00);
        read_and_check(1'b0, 10'd0, 8'h5a);
        read_and_check(1'b1, 10'd1023, ~(8'hff ^ 8'ha5));

        // Rewriting one bank must not alias the same address in the other bank.
        write_word(1'b0, 10'd511, 8'h3c);
        read_and_check(1'b0, 10'd511, 8'h3c);
        read_and_check(1'b1, 10'd511, ~(8'hff ^ 8'ha5));

        // Exercise both independent ports concurrently on different banks.
        fork
            write_word(1'b0, 10'd700, 8'haa);
            read_and_check(1'b1, 10'd700, ~(8'hbc ^ 8'ha5));
        join
        read_and_check(1'b0, 10'd700, 8'haa);
        read_and_check(1'b1, 10'd700, ~(8'hbc ^ 8'ha5));

        $display("ALL TESTS PASSED: tb_sample_buffer");
        $finish;
    end

    initial begin
        #1000000;
        $display("FAIL: sample_buffer watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
