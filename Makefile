SIM    := uartsim
SRC    := uart_transmitter.v uart_transmitter_tb.v
VCD    := uart_tx.vcd

.PHONY: all wave clean

all: $(SIM)
	vvp $(SIM)

wave: all
	@echo "VCD written to $(VCD) (dumped by \$$dumpfile in uart_transmitter_tb.v)"

$(SIM): $(SRC)
	iverilog -o $(SIM) $(SRC)

clean:
	rm -f $(SIM) $(VCD)
