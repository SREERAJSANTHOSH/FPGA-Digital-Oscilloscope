IVERILOG ?= iverilog
VVP ?= vvp

SIM_BUILD := build/sim
TRIGGER_SIM := $(SIM_BUILD)/tb_trigger_capture

.PHONY: all test test-trigger clean sine-rom

all: test

test: test-trigger

$(SIM_BUILD):
	mkdir -p $(SIM_BUILD)

test-trigger: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_trigger_capture \
		-o $(TRIGGER_SIM) \
		sim/tb_trigger_capture.v rtl/trigger_capture.v
	cd $(SIM_BUILD) && $(VVP) ./tb_trigger_capture

sine-rom:
	python3 scripts/gen_sine_rom.py

clean:
	rm -rf build
