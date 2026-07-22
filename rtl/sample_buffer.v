`default_nettype none

// Two 1024 x 8 banks are used as ping-pong storage. The write and read ports
// are deliberately clocked independently so Gowin can infer dual-port BSRAM.
module sample_buffer (
    input  wire       wr_clk,
    input  wire       wr_en,
    input  wire       wr_bank,
    input  wire [9:0] wr_addr,
    input  wire [7:0] wr_data,
    input  wire       rd_clk,
    input  wire       rd_bank,
    input  wire [9:0] rd_addr,
    output reg  [7:0] rd_data
);
    reg [7:0] memory [0:2047];

    always @(posedge wr_clk) begin
        if (wr_en)
            memory[{wr_bank, wr_addr}] <= wr_data;
    end

    always @(posedge rd_clk) begin
        rd_data <= memory[{rd_bank, rd_addr}];
    end
endmodule

`default_nettype wire
