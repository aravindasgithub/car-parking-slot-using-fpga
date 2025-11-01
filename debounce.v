// debounce.v
// Provides a single-clock-cycle pulse for an active-low input button.
// (This file is identical to the one you provided)

module debounce (
    input wire clk,
    input wire reset_n,
    input wire button_in,
    output wire button_out
);

// 20-bit counter for a ~10ms debounce delay at 12MHz (120,000 cycles)
localparam DLY_MAX = 20'd120000;
reg [19:0] dly_cnt = 20'd0;
reg [2:0] state = 3'd0;

// Shift register to capture button_in asynchronously
reg [1:0] button_sync = 2'b11;

// Single-cycle pulse generation logic
reg button_d = 1'b0;
wire button_raw_pulse;
assign button_raw_pulse = (button_d == 1'b0) && (button_sync[1] == 1'b1);

// Output Register
reg button_out_reg = 1'b0;
assign button_out = button_out_reg;

always @(posedge clk) begin
    // Synchronize the asynchronous input
    button_sync <= {button_sync[0], button_in};
    
    // Default to no pulse
    button_out_reg <= 1'b0;

    if (!reset_n) begin
        dly_cnt <= 20'd0;
        state <= 3'd0;
        button_d <= 1'b0;
    end else begin
        case (state)
            3'd0: begin // IDLE: Waiting for button press (low)
                if (button_sync[1] == 1'b0) begin
                    state <= 3'd1;
                    dly_cnt <= 20'd0;
                end
            end

            3'd1: begin // WAIT_DEBOUNCE: Debouncing period
                if (dly_cnt == DLY_MAX - 1) begin
                    if (button_sync[1] == 1'b0) begin
                        state <= 3'd2; // Stable low: button is pressed
                        button_d <= 1'b1; // Register the press
                    end else begin
                        state <= 3'd0; // Bounced high: reset
                    end
                end else begin
                    dly_cnt <= dly_cnt + 1;
                end
            end

            3'd2: begin // PRESSED: Waiting for release (high)
                if (button_sync[1] == 1'b1) begin
                    state <= 3'd3;
                    dly_cnt <= 20'd0;
                end
            end
            
            3'd3: begin // WAIT_RELEASE: Debouncing release
                if (dly_cnt == DLY_MAX - 1) begin
                    if (button_sync[1] == 1'b1) begin
                        state <= 3'd0; // Stable high: button released
                        button_d <= 1'b0; // Register the release
                        
                        // Output the pulse on the cycle the button is registered as released (rising edge detection)
                        button_out_reg <= 1'b1;
                    end else begin
                        state <= 3'd2; // Bounced low: reset to PRESSED
                    end
                end else begin
                    dly_cnt <= dly_cnt + 1;
                end
            end
            
            default: state <= 3'd0;
        endcase
    end
end

endmodule
