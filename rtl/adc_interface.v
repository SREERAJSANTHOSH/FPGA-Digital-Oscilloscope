`default_nettype none

// Captures the ADC's parallel output in the same domain that drives adc_clk.
// This register does not replace input timing constraints. Check the selected
// ADC module's clock-to-output timing and FPGA setup/hold margins.
module adc_interface (
    input  wire       clk,
    input  wire       reset,
    input  wire       sample_tick,
    input  wire [7:0] adc_data,
    output reg  [7:0] sample,
    output reg        sample_valid
);
    always @(posedge clk) begin
        if (reset) begin
            sample       <= 8'd0;
            sample_valid <= 1'b0;
        end else begin
            sample_valid <= sample_tick;
            if (sample_tick)
                sample <= adc_data;
        end
    end
endmodule

`default_nettype wire
