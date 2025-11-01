// uart_tx.v
// UART Transmitter module using 9600 baud rate for a 12MHz clock.
// Generates a single-cycle tx_ready pulse when transmission is complete.
// (This file is identical to the one you provided)

module uart_tx (
    input wire clk,       // 12MHz system clock
    input wire reset_n,   // Asynchronous active-low reset
    input wire tx_start,  // Single-cycle pulse to start transmission
    input wire [7:0] tx_data, // 8-bit data byte to send
    output wire tx_ready, // Single-cycle pulse indicating transmission finished
    output reg tx_pin     // UART output pin (TX)
);

// Constants for 9600 baud @ 12MHz:
localparam BAUD_RATE_MAX = 11'd1250 - 1; // 1250 cycles per bit time

reg [10:0] baud_cnt = 11'd0; // Counter for one bit time
reg [3:0] bit_cnt = 4'd0;    // Counter for start, 8 data, and stop bits (0-10)

// State Definitions:
// 0: IDLE (TX pin is high)
// 1: Start Bit
// 2-9: Data bits (LSB first)
// 10: Stop bit
// 11: Ready pulse
localparam IDLE_STATE = 4'd0;
localparam START_BIT = 4'd1;
localparam STOP_BIT = 4'd10;
localparam READY_PULSE = 4'd11;

reg [7:0] tx_buffer = 8'd0; // Shift register for data

// --- Combined State Machine, Counter, and Output Logic ---
always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
        // Asynchronous Reset
        baud_cnt <= 11'd0;
        bit_cnt <= IDLE_STATE;
        tx_pin <= 1'b1; 
        tx_buffer <= 8'd0;
    end else begin
        
        // Default assignments (in case no state logic overwrites them)
        tx_pin <= tx_pin;
        
        if (bit_cnt == IDLE_STATE) begin
            // --- IDLE State Logic ---
            baud_cnt <= 11'd0; // Reset baud counter in IDLE
            tx_pin <= 1'b1;    // Ensure TX pin is high when idle

            if (tx_start) begin
                // New transmission requested - Synchronous start
                tx_buffer <= tx_data;
                bit_cnt <= START_BIT; // Go to Start Bit state
            end
        end else begin
            // --- Active Transmission Logic (bit_cnt > 0) ---
            if (baud_cnt == BAUD_RATE_MAX) begin
                // Time to move to the next bit state
                baud_cnt <= 11'd0;
                bit_cnt <= bit_cnt + 1;

                case (bit_cnt)
                    START_BIT: begin
                        tx_pin <= 1'b0; // Start bit is LOW
                    end
                    
                    // Data bits (2 through 9)
                    4'd2, 4'd3, 4'd4, 4'd5, 4'd6, 4'd7, 4'd8, 4'd9: begin
                        tx_pin <= tx_buffer[0]; // Send LSB
                        tx_buffer <= tx_buffer >> 1; // Shift right
                    end

                    STOP_BIT: begin
                        tx_pin <= 1'b1; // Stop bit is HIGH
                    end
                    
                    READY_PULSE: begin
                        // Transmission finished, reset to IDLE
                        bit_cnt <= IDLE_STATE; 
                    end
                    default: begin
                        // Should not happen, force reset
                        bit_cnt <= IDLE_STATE;
                    end
                endcase
            end else begin
                // Still counting the bit time
                baud_cnt <= baud_cnt + 1;
            end
        end

    end
end

// tx_ready signal: High only on the clock cycle the FSM is finishing the last bit time, 
// when the bit_cnt is in the READY_PULSE state, and the baud_cnt has reached the MAX value.
assign tx_ready = (bit_cnt == READY_PULSE) && (baud_cnt == BAUD_RATE_MAX);

endmodule
