`default_nettype none

// Deterministic one-bit RGB patterns for display-path bring-up. This module is
// combinational, so its RGB outputs align directly with the raw VGA sync from
// vga_controller.
module vga_test_pattern (
    input  wire       display_enable,
    input  wire [9:0] pixel_x,
    input  wire [9:0] pixel_y,
    input  wire [1:0] mode,
    output reg        red,
    output reg        green,
    output reg        blue
);
    wire vertical_grid = (pixel_x[5:0] == 6'd0);
    wire horizontal_grid = (pixel_y == 10'd0)   ||
                           (pixel_y == 10'd60)  ||
                           (pixel_y == 10'd120) ||
                           (pixel_y == 10'd180) ||
                           (pixel_y == 10'd240) ||
                           (pixel_y == 10'd300) ||
                           (pixel_y == 10'd360) ||
                           (pixel_y == 10'd420);
    wire center_line = (pixel_y == 10'd240);
    wire border = (pixel_x == 10'd0)   || (pixel_x == 10'd639) ||
                  (pixel_y == 10'd0)   || (pixel_y == 10'd479);

    wire [11:0] pixel_x_times_three =
        {2'b00, pixel_x} + ({2'b00, pixel_x} << 1);
    wire [9:0] diagonal_y = pixel_x_times_three[11:2];
    wire diagonal = (pixel_y == diagonal_y) ||
                    (pixel_y == diagonal_y + 10'd1);

    always @* begin
        red   = 1'b0;
        green = 1'b0;
        blue  = 1'b0;

        if (display_enable) begin
            case (mode)
                2'd0: begin
                    // Eight 80-pixel bars: white, yellow, cyan, green,
                    // magenta, red, blue, black.
                    if (pixel_x < 10'd80)
                        {red, green, blue} = 3'b111;
                    else if (pixel_x < 10'd160)
                        {red, green, blue} = 3'b110;
                    else if (pixel_x < 10'd240)
                        {red, green, blue} = 3'b011;
                    else if (pixel_x < 10'd320)
                        {red, green, blue} = 3'b010;
                    else if (pixel_x < 10'd400)
                        {red, green, blue} = 3'b101;
                    else if (pixel_x < 10'd480)
                        {red, green, blue} = 3'b100;
                    else if (pixel_x < 10'd560)
                        {red, green, blue} = 3'b001;
                end

                2'd1: begin
                    if (center_line)
                        {red, green, blue} = 3'b110;
                    else if (vertical_grid || horizontal_grid)
                        {red, green, blue} = 3'b001;
                end

                2'd2: begin
                    if (border)
                        {red, green, blue} = 3'b100;
                    else if (diagonal)
                        {red, green, blue} = 3'b011;
                end

                default: {red, green, blue} = 3'b111;
            endcase
        end
    end
endmodule

`default_nettype wire
