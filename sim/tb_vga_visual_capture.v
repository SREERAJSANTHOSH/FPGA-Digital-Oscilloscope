`timescale 1ns/1ps
`default_nettype none

// Documentation-only simulation harness. It samples the combinational
// vga_test_pattern RTL at half resolution and writes one 2x2 PPM contact sheet:
// mode 0 / mode 1 on the top row and mode 2 / mode 3 on the bottom row.
module tb_vga_visual_capture;
    localparam integer OUTPUT_WIDTH  = 640;
    localparam integer OUTPUT_HEIGHT = 480;
    localparam integer PANEL_WIDTH   = OUTPUT_WIDTH / 2;
    localparam integer PANEL_HEIGHT  = OUTPUT_HEIGHT / 2;

    reg        display_enable;
    reg  [9:0] pixel_x;
    reg  [9:0] pixel_y;
    reg  [1:0] mode;
    wire       red;
    wire       green;
    wire       blue;

    integer output_file;
    integer output_x;
    integer output_y;
    integer red_code;
    integer green_code;
    integer blue_code;

    vga_test_pattern dut (
        .display_enable (display_enable),
        .pixel_x        (pixel_x),
        .pixel_y        (pixel_y),
        .mode           (mode),
        .red            (red),
        .green          (green),
        .blue           (blue)
    );

    initial begin
        display_enable = 1'b1;
        pixel_x = 10'd0;
        pixel_y = 10'd0;
        mode = 2'd0;

        output_file = $fopen("vga_test_patterns.ppm", "w");
        if (output_file == 0) begin
            $display("FAIL: could not create vga_test_patterns.ppm");
            $fatal(1);
        end

        // P3 is intentionally simple and portable. Python converts this
        // simulator-produced image to a compact PNG after the run.
        $fwrite(output_file, "P3\n%0d %0d\n255\n",
                OUTPUT_WIDTH, OUTPUT_HEIGHT);

        for (output_y = 0; output_y < OUTPUT_HEIGHT;
             output_y = output_y + 1) begin
            for (output_x = 0; output_x < OUTPUT_WIDTH;
                 output_x = output_x + 1) begin
                mode = ((output_y >= PANEL_HEIGHT) ? 2'd2 : 2'd0) +
                       ((output_x >= PANEL_WIDTH) ? 2'd1 : 2'd0);
                // Half resolution, but keep the last column and row (639, 479) so
                // the right and bottom borders appear.
                pixel_x = (output_x % PANEL_WIDTH == PANEL_WIDTH - 1) ?
                          10'd639 : (output_x % PANEL_WIDTH) * 2;
                pixel_y = (output_y % PANEL_HEIGHT == PANEL_HEIGHT - 1) ?
                          10'd479 : (output_y % PANEL_HEIGHT) * 2;
                #1;

                red_code   = red   ? 255 : 0;
                green_code = green ? 255 : 0;
                blue_code  = blue  ? 255 : 0;
                $fwrite(output_file, "%0d %0d %0d\n",
                        red_code, green_code, blue_code);
            end
        end

        $fclose(output_file);
        $display("VISUAL ARTIFACT WRITTEN: vga_test_patterns.ppm");
        $finish;
    end

    initial begin
        #400000;
        $display("FAIL: VGA visual capture watchdog timeout");
        $fatal(1);
    end
endmodule

`default_nettype wire
