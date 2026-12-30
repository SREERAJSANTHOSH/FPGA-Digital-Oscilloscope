`default_nettype none

// 640 x 480 timing using conventional 800 x 525 totals. A 25.2 MHz pixel
// clock produces a nominal 60.000 Hz frame rate.
module vga_controller (
    input  wire       pixel_clk,
    input  wire       reset,
    output wire       hsync,
    output wire       vsync,
    output wire       display_enable,
    output wire [9:0] pixel_x,
    output wire [9:0] pixel_y,
    output wire       frame_start,
    output wire       frame_end
);
    localparam [9:0] H_VISIBLE = 10'd640;
    localparam [9:0] H_FRONT   = 10'd16;
    localparam [9:0] H_SYNC    = 10'd96;
    localparam [9:0] H_BACK    = 10'd48;
    localparam [9:0] H_TOTAL   = H_VISIBLE + H_FRONT + H_SYNC + H_BACK;

    localparam [9:0] V_VISIBLE = 10'd480;
    localparam [9:0] V_FRONT   = 10'd10;
    localparam [9:0] V_SYNC    = 10'd2;
    localparam [9:0] V_BACK    = 10'd33;
    localparam [9:0] V_TOTAL   = V_VISIBLE + V_FRONT + V_SYNC + V_BACK;

    reg [9:0] horizontal_count;
    reg [9:0] vertical_count;

    always @(posedge pixel_clk) begin
        if (reset) begin
            horizontal_count <= 10'd0;
            vertical_count   <= 10'd0;
        end else if (horizontal_count == H_TOTAL - 10'd1) begin
            horizontal_count <= 10'd0;
            if (vertical_count == V_TOTAL - 10'd1)
                vertical_count <= 10'd0;
            else
                vertical_count <= vertical_count + 10'd1;
        end else begin
            horizontal_count <= horizontal_count + 10'd1;
        end
    end

    assign hsync = ~((horizontal_count >= H_VISIBLE + H_FRONT) &&
                     (horizontal_count < H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync = ~((vertical_count >= V_VISIBLE + V_FRONT) &&
                     (vertical_count < V_VISIBLE + V_FRONT + V_SYNC));
    assign display_enable = (horizontal_count < H_VISIBLE) &&
                            (vertical_count < V_VISIBLE);
    assign pixel_x = horizontal_count;
    assign pixel_y = vertical_count;
    assign frame_start = (horizontal_count == 10'd0) &&
                         (vertical_count == 10'd0);
    assign frame_end = (horizontal_count == H_TOTAL - 10'd1) &&
                       (vertical_count == V_TOTAL - 10'd1);

endmodule

`default_nettype wire
