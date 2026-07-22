`default_nettype none

// Rising-edge trigger and fixed-length acquisition controller. A complete
// trace is written to the inactive RAM bank and published atomically when the
// final sample is stored.
module trigger_capture #(
    parameter integer SAMPLE_COUNT = 640
) (
    input  wire       clk,
    input  wire       reset,
    input  wire [7:0] sample,
    input  wire       sample_valid,
    input  wire [7:0] trigger_level,
    input  wire       frame_ack,
    output wire       wr_en,
    output reg        wr_bank,
    output reg  [9:0] wr_addr,
    output wire [7:0] wr_data,
    output reg        published_bank,
    output wire       triggered
);
    localparam [1:0] STATE_ARM     = 2'd0;
    localparam [1:0] STATE_WAIT    = 2'd1;
    localparam [1:0] STATE_CAPTURE = 2'd2;
    localparam [1:0] STATE_HOLD    = 2'd3;

    reg [1:0] state;
    reg [7:0] previous_sample;

    wire trigger_crossing = (previous_sample < trigger_level) &&
                            (sample >= trigger_level);

    // In WAIT, the crossing sample is written to address zero. Subsequent
    // samples are written while in CAPTURE.
    assign wr_en = sample_valid &&
                   (((state == STATE_WAIT) && trigger_crossing) ||
                    (state == STATE_CAPTURE));
    assign wr_data = sample;
    assign triggered = (state == STATE_CAPTURE) || (state == STATE_HOLD);

    always @(posedge clk) begin
        if (reset) begin
            state           <= STATE_ARM;
            previous_sample <= 8'd0;
            wr_bank         <= 1'b1;
            wr_addr         <= 10'd0;
            published_bank  <= 1'b0;
        end else begin
            if (state == STATE_HOLD) begin
                if (frame_ack) begin
                    state   <= STATE_ARM;
                    wr_bank <= ~published_bank;
                    wr_addr <= 10'd0;
                end
            end else if (sample_valid) begin
                previous_sample <= sample;

                case (state)
                    STATE_ARM: begin
                        if (sample < trigger_level)
                            state <= STATE_WAIT;
                    end

                    STATE_WAIT: begin
                        if (trigger_crossing) begin
                            if (SAMPLE_COUNT == 1) begin
                                published_bank <= wr_bank;
                                state <= STATE_HOLD;
                            end else begin
                                wr_addr <= 10'd1;
                                state <= STATE_CAPTURE;
                            end
                        end
                    end

                    STATE_CAPTURE: begin
                        if (wr_addr == SAMPLE_COUNT - 1) begin
                            published_bank <= wr_bank;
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
