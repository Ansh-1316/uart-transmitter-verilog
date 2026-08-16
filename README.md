# UART Transmitter — RTL Design & Functional Verification

A UART transmitter in Verilog with a self-checking testbench.
**29 checks, 0 failures, all four FSM states exercised.**

## Design (`uart_transmitter.v`)
- Parameterized baud-rate generator (`CLKS_PER_BIT`); default 868 = 115200 baud @ 100 MHz
- Four-state FSM: IDLE -> START -> DATA -> STOP
- LSB-first shift-register datapath
- `tx_busy` level flag and single-cycle `tx_done` pulse
- Asynchronous active-low reset; `default` case recovers the FSM from illegal states

## Verification (`uart_transmitter_tb.v`)
The testbench models a UART receiver: it samples the serial line at each bit
centre, reconstructs the byte, and compares it against what was transmitted.
Results are reported as PASS/FAIL with a failure count, so correctness is
determined automatically rather than by inspecting waveforms.

Tests:
- Directed corner patterns: 0x00, 0xFF, 0xA5, 0x5A
- 20 randomized payloads
- Back-to-back transmission with no idle gap
- Asynchronous reset asserted mid-frame, plus recovery afterwards
- `tx_done` verified to pulse exactly once per byte
- Stop-bit framing checked on every frame

Coverage: FSM state coverage (all four states) and data-pattern bins.

## Run
    make          # compile and run the testbench
    make wave     # also produces uart_tx.vcd for waveform viewing (e.g. GTKWave)
    make clean    # remove build/simulation artifacts

Or directly with Icarus Verilog:

    iverilog -o uartsim uart_transmitter.v uart_transmitter_tb.v && vvp uartsim
