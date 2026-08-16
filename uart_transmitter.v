//=============================================================================
// File    : uart_transmitter.v
// Author  : Ansh Gupta
//
// Purpose : UART transmitter (serializer) with a configurable baud rate.
//           Takes a parallel byte on tx_data and shifts it out on tx as an
//           8-N-1 frame (1 start bit, 8 data bits LSB-first, 1 stop bit).
//
// Description:
//   This module implements the transmit side of a UART link as a simple
//   Moore-style FSM driven by a free-running clock. A tx_start pulse latches
//   tx_data into an internal shift register and begins the frame; the FSM
//   then walks through START -> DATA -> STOP, holding each bit on the line
//   for CLKS_PER_BIT clock cycles before advancing. tx_busy is asserted for
//   the duration of the frame and tx_done pulses for exactly one clock cycle
//   once the stop bit has been sent, so a downstream block can detect
//   completion without polling tx_busy. Reset is asynchronous and
//   active-low, returning the line to its idle state (tx = 1) immediately
//   regardless of clock activity.
//
// Ports:
//   clk       - system clock
//   rst_n     - asynchronous active-low reset
//   tx_start  - pulse high for one cycle to begin sending tx_data
//   tx_data   - byte to transmit, latched on tx_start
//   tx        - serial output line (idles high)
//   tx_busy   - high for the duration of the frame (start bit .. stop bit)
//   tx_done   - single-cycle pulse when the frame completes
//
// FSM states:
//   IDLE  - line held high; waits for tx_start, then latches tx_data
//   START - drives the start bit (0) for CLKS_PER_BIT cycles
//   DATA  - shifts out 8 data bits LSB-first, CLKS_PER_BIT cycles each
//   STOP  - drives the stop bit (1) for CLKS_PER_BIT cycles, then pulses
//           tx_done and returns to IDLE
//
//   State transition diagram:
//
//        tx_start
//     +-----------+
//     |           v
//   +------+   +-------+   +------+   +------+
//   | IDLE |-->| START |-->| DATA |-->| STOP |
//   +------+   +-------+   +------+   +------+
//      ^                                  |
//      |            tx_done pulse         |
//      +----------------------------------+
//
//   Each of START / DATA / STOP holds for CLKS_PER_BIT cycles before
//   advancing; DATA additionally loops on itself 8 times (bit_index 0..7)
//   before moving on to STOP.
//=============================================================================

module uart_tx #(
    parameter CLKS_PER_BIT = 868      // 100MHz / 115200 baud
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_start,       // pulse high to send
    input  wire [7:0] tx_data,        // byte to send
    output reg        tx,             // the serial line
    output reg        tx_busy,        // high while transmitting
    output reg        tx_done         // one-cycle pulse when finished
);

    localparam IDLE  = 2'd0,
               START = 2'd1,
               DATA  = 2'd2,
               STOP  = 2'd3;

    reg [1:0]  state;
    reg [15:0] clk_count;
    reg [2:0]  bit_index;
    reg [7:0]  shift_reg;

    // Async reset: force the line idle-high immediately, independent of
    // clk, so downstream logic never samples a glitching/undriven tx.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= IDLE;
            tx        <= 1'b1;        // idle high
            tx_busy   <= 1'b0;
            tx_done   <= 1'b0;
            clk_count <= 16'd0;
            bit_index <= 3'd0;
            shift_reg <= 8'd0;
        end else begin
            tx_done <= 1'b0;          // default low; pulses for 1 cycle only

            case (state)

                IDLE: begin
                    tx        <= 1'b1;
                    tx_busy   <= 1'b0;
                    clk_count <= 16'd0;
                    bit_index <= 3'd0;
                    if (tx_start) begin
                        shift_reg <= tx_data;   // latch the byte
                        tx_busy   <= 1'b1;
                        state     <= START;
                    end
                end

                START: begin
                    tx <= 1'b0;                 // start bit
                    // Hold each bit for CLKS_PER_BIT cycles so the frame's
                    // bit rate matches the target baud rate regardless of
                    // system clock frequency.
                    if (clk_count < CLKS_PER_BIT-1)
                        clk_count <= clk_count + 1'b1;
                    else begin
                        clk_count <= 16'd0;
                        state     <= DATA;
                    end
                end

                DATA: begin
                    tx <= shift_reg[0];         // LSB first, per UART framing
                    if (clk_count < CLKS_PER_BIT-1)
                        clk_count <= clk_count + 1'b1;
                    else begin
                        clk_count <= 16'd0;
                        // Shift right so bit 0 (already sent) drops off and
                        // the next bit to send lands back in bit 0.
                        shift_reg <= {1'b0, shift_reg[7:1]};
                        if (bit_index < 3'd7)
                            bit_index <= bit_index + 1'b1;
                        else begin
                            bit_index <= 3'd0;
                            state     <= STOP;
                        end
                    end
                end

                STOP: begin
                    tx <= 1'b1;                 // stop bit
                    if (clk_count < CLKS_PER_BIT-1)
                        clk_count <= clk_count + 1'b1;
                    else begin
                        clk_count <= 16'd0;
                        // Pulse tx_done for exactly this one cycle (it was
                        // defaulted low above) so completion reads as an
                        // edge, not a level a consumer could miss or double-count.
                        tx_done   <= 1'b1;
                        tx_busy   <= 1'b0;
                        state     <= IDLE;
                    end
                end

                default: state <= IDLE;         // recover from an illegal state

            endcase
        end
    end

endmodule
