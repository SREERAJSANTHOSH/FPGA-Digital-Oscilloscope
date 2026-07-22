`default_nettype none

// Asynchronous assertion, synchronous deassertion for one clock domain.
module reset_sync (
    input  wire clk,
    input  wire async_reset,
    output wire reset
);
    reg [1:0] sync_ff;

    always @(posedge clk or posedge async_reset) begin
        if (async_reset)
            sync_ff <= 2'b11;
        else
            sync_ff <= {sync_ff[0], 1'b0};
    end

    assign reset = sync_ff[1];
endmodule

`default_nettype wire
