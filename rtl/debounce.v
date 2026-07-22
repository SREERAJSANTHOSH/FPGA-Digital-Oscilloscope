`default_nettype none

// Synchronizes and debounces an active-low push button. `press` is asserted for
// one clock when a stable high-to-low transition is accepted.
module debounce #(
    parameter integer COUNTER_BITS = 20
) (
    input  wire clk,
    input  wire reset,
    input  wire button_n,
    output reg  press
);
    reg sync_1;
    reg sync_2;
    reg stable_state;
    reg [COUNTER_BITS-1:0] counter;

    always @(posedge clk) begin
        if (reset) begin
            sync_1      <= 1'b1;
            sync_2      <= 1'b1;
            stable_state <= 1'b1;
            counter     <= {COUNTER_BITS{1'b0}};
            press       <= 1'b0;
        end else begin
            sync_1 <= button_n;
            sync_2 <= sync_1;
            press  <= 1'b0;

            if (sync_2 == stable_state) begin
                counter <= {COUNTER_BITS{1'b0}};
            end else if (&counter) begin
                if (stable_state && !sync_2)
                    press <= 1'b1;
                stable_state <= sync_2;
                counter <= {COUNTER_BITS{1'b0}};
            end else begin
                counter <= counter + {{(COUNTER_BITS-1){1'b0}}, 1'b1};
            end
        end
    end
endmodule

`default_nettype wire
