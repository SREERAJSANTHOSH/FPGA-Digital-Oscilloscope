`default_nettype none

// Keeps the ADC clock continuous while selecting which conversions are stored.
// Divisors are 1, 4, 16, 64, and 256.
module timebase_divider (
    input  wire       clk,
    input  wire       reset,
    input  wire       step,
    output reg  [2:0] setting,
    output reg        sample_tick
);
    reg [7:0] counter;
    reg [7:0] terminal_count;

    always @* begin
        case (setting)
            3'd0: terminal_count = 8'd0;
            3'd1: terminal_count = 8'd3;
            3'd2: terminal_count = 8'd15;
            3'd3: terminal_count = 8'd63;
            default: terminal_count = 8'd255;
        endcase
    end

    always @(posedge clk) begin
        if (reset) begin
            setting     <= 3'd2;
            counter     <= 8'd0;
            sample_tick <= 1'b0;
        end else if (step) begin
            setting     <= (setting == 3'd4) ? 3'd0 : setting + 3'd1;
            counter     <= 8'd0;
            sample_tick <= 1'b0;
        end else if (counter >= terminal_count) begin
            counter     <= 8'd0;
            sample_tick <= 1'b1;
        end else begin
            counter     <= counter + 8'd1;
            sample_tick <= 1'b0;
        end
    end
endmodule

`default_nettype wire
