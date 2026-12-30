`default_nettype none

// Rising-edge trigger and fixed-length acquisition controller. A complete
// trace is written to the inactive RAM bank and published atomically when the
// final sample is stored.
module trigger_capture #(
    parameter integer SAMPLE_COUNT = 640,
    // Clock cycles to wait for a trigger before capturing anyway
    // (2,700,000 = 0.1 s at 27 MHz). Set to 0 to disable auto trigger.
    parameter integer AUTO_CYCLES = 2700000,
    // The signal must fall this far below the level before a new trigger is
    // armed, so that noise does not cause false triggers. 0 disables it.
    parameter [7:0]   HYSTERESIS = 8'd4
) (
    input  wire       clk,
    input  wire       reset,
    input  wire [7:0] sample,
    input  wire       sample_valid,
    input  wire [7:0] trigger_level,
    input  wire       rearm,
    input  wire       frame_ack,
    output wire       wr_en,
    output reg        wr_bank,
    output reg  [9:0] wr_addr,
    output wire [7:0] wr_data,
    output reg        published_bank,
    output reg        frame_ready_toggle,
    output wire       triggered
);
    localparam [1:0] STATE_ARM     = 2'd0;
    localparam [1:0] STATE_WAIT    = 2'd1;
    localparam [1:0] STATE_CAPTURE = 2'd2;
    localparam [1:0] STATE_HOLD    = 2'd3;

    reg [1:0] state;
    reg [7:0] previous_sample;
    reg publish_pending;

    localparam [9:0] LAST_ADDR = SAMPLE_COUNT[9:0] - 10'd1;

    // Saturate at zero so a small trigger level cannot wrap around.
    wire [7:0] arm_level = (trigger_level > HYSTERESIS) ?
                           trigger_level - HYSTERESIS : 8'd0;
    wire trigger_crossing = (previous_sample < trigger_level) &&
                            (sample >= trigger_level);

    // Auto trigger: count clocks spent without a trigger. When the time is up,
    // the next valid sample starts a capture, so a flat or slow signal is
    // still shown on screen.
    reg [31:0] auto_count;
    wire auto_expired = (AUTO_CYCLES != 0) && (auto_count >= AUTO_CYCLES);
    wire waiting = (state == STATE_ARM) || (state == STATE_WAIT);
    wire start_capture = !rearm && sample_valid &&
                         (((state == STATE_WAIT) && trigger_crossing) ||
                          (waiting && auto_expired));

    always @(posedge clk) begin
        if (reset || rearm || !waiting || start_capture)
            auto_count <= 32'd0;
        else if (!auto_expired)
            auto_count <= auto_count + 32'd1;
    end

    // In WAIT, the crossing sample is written to address zero. Subsequent
    // samples are written while in CAPTURE.
    assign wr_en = start_capture ||
                   (!rearm && sample_valid && (state == STATE_CAPTURE));
    assign wr_data = sample;
    // Assert on the crossing cycle itself so the timebase divider freezes
    // before that same edge can apply a button step. This keeps the trigger
    // sample and the rest of its record at one cadence.
    assign triggered = (state == STATE_CAPTURE) || (state == STATE_HOLD) ||
                       start_capture;

    always @(posedge clk) begin
        if (reset) begin
            state           <= STATE_ARM;
            previous_sample <= 8'd0;
            wr_bank         <= 1'b1;
            wr_addr         <= 10'd0;
            published_bank  <= 1'b0;
            frame_ready_toggle <= 1'b0;
            publish_pending <= 1'b0;
        end else if (rearm) begin
            // A newly applied timebase invalidates any sample already in the
            // ADC register pipeline. Discard it and require fresh arming at the
            // new cadence before accepting a trigger.
            state           <= STATE_ARM;
            previous_sample <= 8'd0;
            wr_addr         <= 10'd0;
            publish_pending <= 1'b0;
        end else begin
            if (state == STATE_HOLD) begin
                // Hold the bundled bank value stable for a full acquisition
                // clock before publishing the request toggle. This lets the
                // destination synchronize the bank alongside the event.
                if (publish_pending) begin
                    frame_ready_toggle <= ~frame_ready_toggle;
                    publish_pending <= 1'b0;
                end else if (frame_ack) begin
                    state   <= STATE_ARM;
                    wr_bank <= ~published_bank;
                    wr_addr <= 10'd0;
                end
            end else if (sample_valid) begin
                previous_sample <= sample;

                if (start_capture) begin
                    if (SAMPLE_COUNT == 1) begin
                        published_bank <= wr_bank;
                        publish_pending <= 1'b1;
                        state <= STATE_HOLD;
                    end else begin
                        wr_addr <= 10'd1;
                        state <= STATE_CAPTURE;
                    end
                end else case (state)
                    STATE_ARM: begin
                        if (sample < arm_level || arm_level == 8'd0)
                            state <= STATE_WAIT;
                    end

                    STATE_WAIT: begin
                        // Stay here until start_capture.
                    end

                    STATE_CAPTURE: begin
                        if (wr_addr == LAST_ADDR) begin
                            published_bank <= wr_bank;
                            publish_pending <= 1'b1;
                            state <= STATE_HOLD;
                        end else begin
                            wr_addr <= wr_addr + 10'd1;
                        end
                    end

                    default: state <= STATE_ARM;
                endcase
            end
        end
    end
endmodule

`default_nettype wire
