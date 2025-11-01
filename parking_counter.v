// parking_counter.v
// Top-level module for an 8-bit parking slot down-counter.
//
// - Starts with 255 slots.
// - btn1_n (Pin 10) decrements the counter.
// - enc_sw (Pin 43) prints the remaining slots to UART (PuTTY).

module main (
    input wire clk,       // 12MHz Clock (Pin 35)
    output wire tx,       // UART Transmit (Pin 9)

    // Inputs (Active Low)
    input wire btn1_n,    // Decrement slot counter (Pin 10)
    input wire enc_sw,    // Show Results (Pin 43)

    // Status LEDs (Active Low)
    output wire led_blue_n,  // Decrement confirmation LED (Pin 11)
    output wire led_amber_n, // Print confirmation LED (Pin 37)
    output wire led_rgb_red_n // UART TX Busy LED (Pin 40)
);

// --- LED Pulse Extender / Confirmation Logic ---
// Flashes an LED for ~16ms when a pulse is detected
localparam PULSE_DLY_MAX = 18'd200000;
reg [17:0] pulse_delay_cnt = 18'd0;
reg decrement_flash = 1'b0;
reg print_flash = 1'b0;

always @(posedge clk) begin
    if (decrement_flash || print_flash) begin
        if (pulse_delay_cnt == PULSE_DLY_MAX) begin
            pulse_delay_cnt <= 18'd0;
            decrement_flash <= 1'b0;
            print_flash <= 1'b0;
        end else begin
            pulse_delay_cnt <= pulse_delay_cnt + 1;
        end
    end else begin
        pulse_delay_cnt <= 18'd0; 
    end

    // Start a flash cycle if a pulse is detected
    if (decrement_pulse) decrement_flash <= 1'b1;
    if (print_pulse)     print_flash <= 1'b1;
end

// LED control (Active Low)
assign led_blue_n  = !decrement_flash;
assign led_amber_n = !print_flash;

// --- UART Busy Indicator (RED RGB LED) ---
// This LED is ON (Low) when the FSM is actively transmitting
assign led_rgb_red_n = (tx_byte_index == 5'd0) ? 1'b1 : 1'b0; 

// --- Internal Signals and Parameters ---
reg [7:0] remaining_slots = 8'd255; // 8-bit down-counter, starts full

wire decrement_pulse;
wire print_pulse;

reg [7:0] tx_data_reg = 8'd0;
wire tx_ready;
reg tx_start_fsm; // FSM pulse to start transmission

// "remainging slot = " (18) + "###" (3) + "\r\n" (2) = 23 bytes
localparam NUM_BYTES = 23;
reg [4:0] tx_byte_index = 5'd0; // FSM state index (0 to 23)

// The actual 0-based index for data lookup (0 to 22)
wire [4:0] byte_idx = tx_byte_index - 5'd1;

// ASCII character definitions
localparam
    C_r = 8'h72, C_e = 8'h65, C_m = 8'h6D, C_a = 8'h61, C_i = 8'h69,
    C_n = 8'h6E, C_g = 8'h67, C_s = 8'h73, C_l = 8'h6C, C_o = 8'h6F,
    C_t = 8'h74, C_SPACE = 8'h20, C_EQ = 8'h3D, C_CR = 8'h0D,
    C_LF = 8'h0A, C_0 = 8'h30;

// --- Instantiations (debounce.v and uart_tx.v) ---

// 1. Debouncers 
debounce db_decrement (
    .clk(clk), 
    .reset_n(1'b1), 
    .button_in(btn1_n), 
    .button_out(decrement_pulse)
);
debounce db_print (
    .clk(clk), 
    .reset_n(1'b1), 
    .button_in(enc_sw), 
    .button_out(print_pulse)
);

// 2. UART Transmitter
uart_tx uart_unit (
    .clk(clk),
    .reset_n(1'b1),
    .tx_start(tx_start_fsm),
    .tx_data(tx_data_reg),
    .tx_ready(tx_ready),
    .tx_pin(tx)
);

// --- Sequential Logic ---

// 3. Parking Slot Counter Logic
always @(posedge clk) begin
    if (decrement_pulse) begin
        if (remaining_slots > 8'd0) begin // Don't go below 0
            remaining_slots <= remaining_slots - 1;
        end
    end
end

// --- Combinational Logic for Data Selection and ASCII Conversion ---

// Function to convert a 4-bit digit to its ASCII character
function [7:0] to_ascii;
    input [3:0] digit;
    begin
        to_ascii = digit + C_0;
    end
endfunction

// Wires for BCD conversion
wire [3:0] slots_h, slots_t, slots_u; 

// Registers to hold the count *at the moment print was pressed*
reg [3:0] reg_slots_h = 4'd0;
reg [3:0] reg_slots_t = 4'd0;
reg [3:0] reg_slots_u = 4'd0;

// Combinational logic to split 8-bit count into 3 BCD digits
assign slots_h = remaining_slots / 8'd100;
assign slots_t = (remaining_slots % 8'd100) / 8'd10;
assign slots_u = remaining_slots % 8'd10;


// --- UART Output Sequence FSM ---
// Index 0: IDLE
// Index 1-23: Send data (Byte 0 to Byte 22)

always @(posedge clk) begin
    tx_start_fsm <= 1'b0;

    // State 0: IDLE / START (Button Press)
    if (print_pulse && tx_byte_index == 5'd0) begin
        // 1. Capture BCD values from combinational logic
        reg_slots_h <= slots_h;
        reg_slots_t <= slots_t;
        reg_slots_u <= slots_u;

        // 2. Advance FSM index to 1 (first byte). byte_idx becomes 0.
        tx_byte_index <= 5'd1;

        // 3. Pulse start in the same cycle. Data is stable via combinatorial lookup.
        tx_start_fsm <= 1'b1; 
    end

    // State 1-23: SEQUENCING
    else if (tx_ready && tx_byte_index > 5'd0) begin
        
        // 1. Check if we just finished the string (index 23 = final byte '\n')
        if (tx_byte_index == NUM_BYTES) begin 
            // End of the string, reset index to IDLE (0)
            tx_byte_index <= 5'd0;
        end else begin
            // 2. Advance index to the NEXT state.
            tx_byte_index <= tx_byte_index + 1;

            // 3. Pulse start for the NEW index.
            tx_start_fsm <= 1'b1; 
        end
    end
end

// Map the 0-based byte index to the correct output byte (Combinational)
// byte_idx runs from 0 ('r') to 22 ('\n').
always @(*) begin
    tx_data_reg = 8'd0; 
    case (byte_idx)
        // "remainging slot = " (Bytes 0-17)
        5'd0:  tx_data_reg = C_r;
        5'd1:  tx_data_reg = C_e;
        5'd2:  tx_data_reg = C_m;
        5'd3:  tx_data_reg = C_a;
        5'd4:  tx_data_reg = C_i;
        5'd5:  tx_data_reg = C_n;
        5'd6:  tx_data_reg = C_g;
        5'd7:  tx_data_reg = C_i; // Second 'i'
        5'd8:  tx_data_reg = C_n; // Second 'n'
        5'd9:  tx_data_reg = C_g; // Second 'g'
        5'd10: tx_data_reg = C_SPACE;
        5'd11: tx_data_reg = C_s;
        5'd12: tx_data_reg = C_l;
        5'd13: tx_data_reg = C_o;
        5'd14: tx_data_reg = C_t;
        5'd15: tx_data_reg = C_SPACE;
        5'd16: tx_data_reg = C_EQ;
        5'd17: tx_data_reg = C_SPACE;

        // "###" (Bytes 18-20)
        5'd18: tx_data_reg = to_ascii(reg_slots_h); // Hundreds
        5'd19: tx_data_reg = to_ascii(reg_slots_t); // Tens
        5'd20: tx_data_reg = to_ascii(reg_slots_u); // Units

        // "\r\n" (Bytes 21-22)
        5'd21: tx_data_reg = C_CR;      // \r
        5'd22: tx_data_reg = C_LF;      // \n

        default: tx_data_reg = C_SPACE; 
    endcase
end

endmodule
