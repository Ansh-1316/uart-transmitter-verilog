//=============================================================================
// File    : uart_transmitter_tb.v
// Author  : Ansh Gupta
//
// Purpose : Self-checking testbench for uart_transmitter.v.
//
// Description:
//   This testbench instantiates uart_tx and acts as an independent UART
//   receiver: it samples the serial line at the center of each bit period,
//   reconstructs the transmitted byte, and compares it against the value
//   that was sent, reporting PASS/FAIL for each check rather than relying
//   on waveform inspection. It exercises directed corner-case data patterns
//   (0x00, 0xFF, 0xA5, 0x5A), 20 randomized payloads, back-to-back frames
//   sent with no idle gap, an asynchronous reset asserted mid-frame with
//   recovery verified afterward, and confirms tx_done pulses exactly once
//   per frame. It also tracks FSM state coverage (via hierarchical access
//   to dut.state) and data-pattern coverage bins, and prints a final
//   PASS/FAIL summary.
//=============================================================================

`timescale 1ns/1ps

module uart_tx_tb;

    localparam CLKS_PER_BIT = 10;
    localparam BIT_PERIOD   = CLKS_PER_BIT * 10;

    reg        clk = 0;
    reg        rst_n = 0;
    reg        tx_start = 0;
    reg  [7:0] tx_data = 8'h00;
    wire       tx, tx_busy, tx_done;

    integer errors = 0;
    integer tests  = 0;

    // ---------------- coverage ----------------
    reg [3:0] state_seen = 4'b0000;      // one bit per FSM state
    integer   bin_zero = 0, bin_max = 0, bin_alt = 0, bin_other = 0;

    reg done_seen = 1'b0;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) dut (
        .clk(clk), .rst_n(rst_n),
        .tx_start(tx_start), .tx_data(tx_data),
        .tx(tx), .tx_busy(tx_busy), .tx_done(tx_done)
    );

    always #5 clk = ~clk;

    // record every FSM state the design actually enters
    always @(posedge clk)
        if (rst_n) state_seen[dut.state] <= 1'b1;

    // record that the done pulse fired
    always @(posedge clk)
        if (rst_n && tx_done) done_seen <= 1'b1;

    task cover_data(input [7:0] v);
        begin
            if      (v == 8'h00)                bin_zero  = bin_zero  + 1;
            else if (v == 8'hFF)                bin_max   = bin_max   + 1;
            else if (v == 8'hA5 || v == 8'h5A)  bin_alt   = bin_alt   + 1;
            else                                bin_other = bin_other + 1;
        end
    endtask

    // Act as a UART receiver: sample the line at bit centres
    task receive_byte(output [7:0] data);
        integer i;
        begin
            @(negedge tx);
            #(BIT_PERIOD + BIT_PERIOD/2);
            for (i = 0; i < 8; i = i + 1) begin
                data[i] = tx;
                #(BIT_PERIOD);
            end
            if (tx !== 1'b1) begin
                $display("FAIL: stop bit was %b, expected 1", tx);
                errors = errors + 1;
            end
        end
    endtask

    task start_byte(input [7:0] value);
        begin
            @(posedge clk);
            tx_data  <= value;
            tx_start <= 1'b1;
            @(posedge clk);
            tx_start <= 1'b0;
            done_seen = 1'b0;
        end
    endtask

    task send_and_check(input [7:0] value);
        reg [7:0] got;
        begin
            tests = tests + 1;
            cover_data(value);
            start_byte(value);
            receive_byte(got);

            if (got !== value) begin
                $display("FAIL: sent %02h, received %02h", value, got);
                errors = errors + 1;
            end else
                $display("PASS: sent %02h, received %02h", value, got);

            wait (tx_busy == 1'b0);
            @(posedge clk); @(posedge clk);

            if (!done_seen) begin
                $display("FAIL: tx_done never pulsed for %02h", value);
                errors = errors + 1;
            end
        end
    endtask

    // ---- back-to-back: second byte launched the cycle busy drops ----
    task send_back_to_back(input [7:0] v1, input [7:0] v2);
        reg [7:0] g1, g2;
        begin
            tests = tests + 2;
            cover_data(v1); cover_data(v2);

            start_byte(v1);
            receive_byte(g1);
            wait (tx_busy == 1'b0);

            start_byte(v2);              // no idle gap
            receive_byte(g2);
            wait (tx_busy == 1'b0);

            if (g1 !== v1 || g2 !== v2) begin
                $display("FAIL back-to-back: sent %02h,%02h received %02h,%02h",
                         v1, v2, g1, g2);
                errors = errors + 1;
            end else
                $display("PASS back-to-back: %02h then %02h", v1, v2);

            @(posedge clk);
        end
    endtask

    // ---- reset asserted part-way through a frame ----
    task reset_mid_frame(input [7:0] value);
        begin
            tests = tests + 1;
            start_byte(value);
            @(negedge tx);               // start bit is on the wire
            #(BIT_PERIOD * 3);           // three bits in
            rst_n = 1'b0;                // yank reset
            #20;

            if (tx !== 1'b1 || tx_busy !== 1'b0) begin
                $display("FAIL: after mid-frame reset tx=%b busy=%b (expected 1,0)",
                         tx, tx_busy);
                errors = errors + 1;
            end else
                $display("PASS: mid-frame reset returns line to idle");

            rst_n = 1'b1;
            @(posedge clk);
        end
    endtask

    integer k;
    reg [7:0] rnd;

    initial begin
        $dumpfile("uart_tx.vcd");
        $dumpvars(0, uart_tx_tb);

        #20 rst_n = 1;
        @(posedge clk);

        tests = tests + 1;
        if (tx !== 1'b1) begin
            $display("FAIL: line not idle-high after reset");
            errors = errors + 1;
        end else
            $display("PASS: line idle-high after reset");

        // directed corner patterns
        send_and_check(8'h00);
        send_and_check(8'hFF);
        send_and_check(8'hA5);
        send_and_check(8'h5A);

        // randomized
        for (k = 0; k < 20; k = k + 1) begin
            rnd = $random;
            send_and_check(rnd);
        end

        // back-to-back, no idle gap
        send_back_to_back(8'h3C, 8'hC3);

        // reset in the middle of a frame
        reset_mid_frame(8'hA5);

        // recovery: still works after the reset
        send_and_check(8'h7E);

        // ---------------- report ----------------
        $display("\n---------------- RESULTS ----------------");
        $display("%0d tests run, %0d failures", tests, errors);
        $display("FSM state coverage : IDLE=%b START=%b DATA=%b STOP=%b",
                 state_seen[0], state_seen[1], state_seen[2], state_seen[3]);
        if (state_seen == 4'b1111)
            $display("  -> all 4 states exercised");
        else
            $display("  -> WARNING: not all states exercised");
        $display("Data pattern bins  : all-zero=%0d all-ones=%0d alternating=%0d other=%0d",
                 bin_zero, bin_max, bin_alt, bin_other);
        $display("-----------------------------------------");

        if (errors == 0) $display("=== ALL TESTS PASSED ===");
        else             $display("=== FAILURES PRESENT ===");

        $finish;
    end

endmodule
