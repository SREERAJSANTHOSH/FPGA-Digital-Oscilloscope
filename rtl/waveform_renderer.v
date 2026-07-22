`default_nettype none

// Renders a connected trace over a 10 x 8 division grid. The synchronous RAM
// and coordinate stage is followed by registered RGB, for two pixel clocks of
// total latency from the raw timing counters. top.v delays sync to match.
module waveform_renderer (
    input  wire       pixel_clk,
    input  wire       reset,
    input  wire       display_enable,
    input  wire [9:0] pixel_x,
    input  wire [9:0] pixel_y,
    input  wire       trace_valid,
    output wire [9:0] rd_addr,
    input  wire [7:0] rd_data,
    output reg        red,
    output reg        green,
    output reg        blue
);
    reg        de_d;
    reg [9:0]  x_d;
    reg [9:0]  y_d;
    reg [9:0]  previous_trace_y;

    wire [9:0] sample_scaled = {2'b00, rd_data} +
                               {3'b000, rd_data[7:1]};
    wire [9:0] trace_y = 10'd432 - sample_scaled;
    wire [9:0] trace_top = (x_d == 10'd0) ? trace_y :
                           ((trace_y < previous_trace_y) ?
                            trace_y : previous_trace_y);
    wire [9:0] trace_bottom = (x_d == 10'd0) ? trace_y :
                              ((trace_y < previous_trace_y) ?
                               previous_trace_y : trace_y);

    wire vertical_grid = (x_d[5:0] == 6'd0);
    wire horizontal_grid = (y_d == 10'd0)   || (y_d == 10'd60)  ||
                           (y_d == 10'd120) || (y_d == 10'd180) ||
                           (y_d == 10'd240) || (y_d == 10'd300) ||
                           (y_d == 10'd360) || (y_d == 10'd420);
    wire is_grid = vertical_grid || horizontal_grid;
    wire is_center = (y_d == 10'd240);
    wire is_trace = trace_valid &&
                    (y_d >= trace_top) && (y_d <= trace_bottom);

    assign rd_addr = pixel_x;

    always @(posedge pixel_clk) begin
        if (reset) begin
            de_d             <= 1'b0;
            x_d              <= 10'd0;
            y_d              <= 10'd0;
            previous_trace_y <= 10'd240;
            red              <= 1'b0;
            green            <= 1'b0;
            blue             <= 1'b0;
        end else begin
            de_d <= display_enable;
            x_d  <= pixel_x;
            y_d  <= pixel_y;

            if (de_d)
                previous_trace_y <= trace_y;

            if (!de_d) begin
                red   <= 1'b0;
                green <= 1'b0;
                blue  <= 1'b0;
            end else if (is_trace) begin
                red   <= 1'b0;
                green <= 1'b1;
                blue  <= 1'b0;
            end else if (is_center) begin
                red   <= 1'b1;
                green <= 1'b1;
                blue  <= 1'b0;
            end else if (is_grid) begin
                red   <= 1'b0;
                green <= 1'b0;
                blue  <= 1'b1;
            end else begin
                red   <= 1'b0;
                green <= 1'b0;
                blue  <= 1'b0;
            end
        end
    end
endmodule

`default_nettype wire
