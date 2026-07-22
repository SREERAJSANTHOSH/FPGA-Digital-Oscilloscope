`default_nettype none

// Transfers an event between unrelated clock domains with a toggle. Source
// events must be separated long enough for the destination's two-flop
// synchronizer to observe each toggle.
module event_cdc (
    input  wire src_clk,
    input  wire src_reset,
    input  wire src_pulse,
    input  wire dst_clk,
    input  wire dst_reset,
    output reg  dst_pulse
);
    reg src_toggle;
    reg dst_meta;
    reg dst_sync;
    reg dst_sync_d;

    always @(posedge src_clk) begin
        if (src_reset)
            src_toggle <= 1'b0;
        else if (src_pulse)
            src_toggle <= ~src_toggle;
    end

    always @(posedge dst_clk) begin
        if (dst_reset) begin
            dst_meta   <= 1'b0;
            dst_sync   <= 1'b0;
            dst_sync_d <= 1'b0;
            dst_pulse  <= 1'b0;
        end else begin
            dst_meta   <= src_toggle;
            dst_sync   <= dst_meta;
            dst_sync_d <= dst_sync;
            dst_pulse  <= dst_sync ^ dst_sync_d;
        end
    end
endmodule

`default_nettype wire
