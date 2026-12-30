IVERILOG ?= iverilog
VVP ?= vvp
PYTHON ?= python3

SIM_BUILD := build/sim
TRIGGER_SIM := $(SIM_BUILD)/tb_trigger_capture
TRIGGER_BOUNDS_SIM := $(SIM_BUILD)/tb_trigger_capture_bounds
TRIGGER_AUTO_SIM := $(SIM_BUILD)/tb_trigger_capture_auto
TRIGGER_HYST_SIM := $(SIM_BUILD)/tb_trigger_capture_hysteresis
SINE_SIM := $(SIM_BUILD)/tb_vga_sine_top
TIMEBASE_SIM := $(SIM_BUILD)/tb_timebase_divider
VGA_SIM := $(SIM_BUILD)/tb_vga_controller
BUFFER_SIM := $(SIM_BUILD)/tb_sample_buffer
CDC_SIM := $(SIM_BUILD)/tb_event_cdc
RENDERER_SIM := $(SIM_BUILD)/tb_waveform_renderer
DISPLAY_BANK_SIM := $(SIM_BUILD)/tb_display_bank_controller
PATTERN_SIM := $(SIM_BUILD)/tb_vga_test_pattern
RESET_SIM := $(SIM_BUILD)/tb_reset_sync
DEBOUNCE_SIM := $(SIM_BUILD)/tb_debounce
ADC_SIM := $(SIM_BUILD)/tb_adc_interface
SYNC_PIPE_SIM := $(SIM_BUILD)/tb_vga_sync_pipeline
VGA_BRINGUP_SIM := $(SIM_BUILD)/tb_vga_bringup_top
TOP_SIM := $(SIM_BUILD)/tb_top
VISUAL_CAPTURE_SIM := $(SIM_BUILD)/tb_vga_visual_capture
DOC_IMAGE_DIR := docs/images

.PHONY: all test test-trigger test-trigger-bounds test-trigger-auto test-trigger-hysteresis test-vga-sine test-timebase test-vga test-buffer test-cdc \
	test-renderer test-display-bank test-pattern test-reset test-debounce test-adc \
	test-sync-pipeline test-vga-bringup test-top test-visual-capture \
	simulation-artifacts docs-images clean sine-rom

all: test

test: test-trigger test-trigger-bounds test-trigger-auto test-trigger-hysteresis test-vga-sine test-timebase test-vga test-buffer test-cdc test-renderer \
	test-display-bank test-pattern test-reset test-debounce test-adc test-sync-pipeline \
	test-vga-bringup test-top
	@echo "ALL TESTS PASSED"

$(SIM_BUILD):
	mkdir -p $(SIM_BUILD)

test-trigger: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_trigger_capture \
		-o $(TRIGGER_SIM) \
		sim/tb_trigger_capture.v rtl/trigger_capture.v
	cd $(SIM_BUILD) && $(VVP) ./tb_trigger_capture

test-trigger-bounds: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_trigger_capture_bounds \
		-o $(TRIGGER_BOUNDS_SIM) \
		sim/tb_trigger_capture_bounds.v rtl/trigger_capture.v
	cd $(SIM_BUILD) && $(VVP) ./tb_trigger_capture_bounds

test-trigger-auto: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_trigger_capture_auto \
		-o $(TRIGGER_AUTO_SIM) \
		sim/tb_trigger_capture_auto.v rtl/trigger_capture.v
	cd $(SIM_BUILD) && $(VVP) ./tb_trigger_capture_auto

test-trigger-hysteresis: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_trigger_capture_hysteresis \
		-o $(TRIGGER_HYST_SIM) \
		sim/tb_trigger_capture_hysteresis.v rtl/trigger_capture.v
	cd $(SIM_BUILD) && $(VVP) ./tb_trigger_capture_hysteresis

test-vga-sine: | $(SIM_BUILD)
	$(PYTHON) scripts/gen_sine_rom.py --output $(SIM_BUILD)/sine_rom.v
	$(IVERILOG) -g2012 -Wall -s tb_vga_sine_top \
		-o $(SINE_SIM) \
		sim/tb_vga_sine_top.v sim/Gowin_rPLL_model.v $(SIM_BUILD)/sine_rom.v \
		rtl/vga_sine_top.v rtl/reset_sync.v rtl/vga_controller.v \
		rtl/waveform_renderer.v rtl/vga_sync_pipeline.v
	cd $(SIM_BUILD) && $(VVP) ./tb_vga_sine_top

test-timebase: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_timebase_divider \
		-o $(TIMEBASE_SIM) \
		sim/tb_timebase_divider.v rtl/timebase_divider.v
	cd $(SIM_BUILD) && $(VVP) ./tb_timebase_divider

test-vga: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_vga_controller \
		-o $(VGA_SIM) \
		sim/tb_vga_controller.v rtl/vga_controller.v
	cd $(SIM_BUILD) && $(VVP) ./tb_vga_controller

test-buffer: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_sample_buffer \
		-o $(BUFFER_SIM) \
		sim/tb_sample_buffer.v rtl/sample_buffer.v
	cd $(SIM_BUILD) && $(VVP) ./tb_sample_buffer

test-cdc: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_event_cdc \
		-o $(CDC_SIM) \
		sim/tb_event_cdc.v rtl/event_cdc.v
	cd $(SIM_BUILD) && $(VVP) ./tb_event_cdc

test-renderer: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_waveform_renderer \
		-o $(RENDERER_SIM) \
		sim/tb_waveform_renderer.v rtl/waveform_renderer.v
	cd $(SIM_BUILD) && $(VVP) ./tb_waveform_renderer

test-display-bank: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_display_bank_controller \
		-o $(DISPLAY_BANK_SIM) \
		sim/tb_display_bank_controller.v rtl/display_bank_controller.v
	cd $(SIM_BUILD) && $(VVP) ./tb_display_bank_controller

test-pattern: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_vga_test_pattern \
		-o $(PATTERN_SIM) \
		sim/tb_vga_test_pattern.v rtl/vga_test_pattern.v
	cd $(SIM_BUILD) && $(VVP) ./tb_vga_test_pattern

test-reset: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_reset_sync \
		-o $(RESET_SIM) \
		sim/tb_reset_sync.v rtl/reset_sync.v
	cd $(SIM_BUILD) && $(VVP) ./tb_reset_sync

test-debounce: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_debounce \
		-o $(DEBOUNCE_SIM) \
		sim/tb_debounce.v rtl/debounce.v
	cd $(SIM_BUILD) && $(VVP) ./tb_debounce

test-adc: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_adc_interface \
		-o $(ADC_SIM) \
		sim/tb_adc_interface.v rtl/adc_interface.v
	cd $(SIM_BUILD) && $(VVP) ./tb_adc_interface

test-sync-pipeline: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_vga_sync_pipeline \
		-o $(SYNC_PIPE_SIM) \
		sim/tb_vga_sync_pipeline.v rtl/vga_sync_pipeline.v
	cd $(SIM_BUILD) && $(VVP) ./tb_vga_sync_pipeline

test-vga-bringup: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_vga_bringup_top \
		-o $(VGA_BRINGUP_SIM) \
		sim/tb_vga_bringup_top.v sim/Gowin_rPLL_model.v \
		rtl/vga_bringup_top.v rtl/reset_sync.v rtl/vga_controller.v \
		rtl/vga_test_pattern.v
	cd $(SIM_BUILD) && $(VVP) ./tb_vga_bringup_top

test-top: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_top \
		-o $(TOP_SIM) \
		sim/tb_top.v sim/Gowin_rPLL_model.v \
		rtl/top.v rtl/reset_sync.v rtl/debounce.v rtl/timebase_divider.v \
		rtl/adc_interface.v rtl/event_cdc.v rtl/trigger_capture.v \
		rtl/vga_controller.v rtl/display_bank_controller.v \
		rtl/sample_buffer.v rtl/waveform_renderer.v rtl/vga_sync_pipeline.v
	cd $(SIM_BUILD) && $(VVP) ./tb_top

test-visual-capture: | $(SIM_BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_vga_visual_capture \
		-o $(VISUAL_CAPTURE_SIM) \
		sim/tb_vga_visual_capture.v rtl/vga_test_pattern.v
	cd $(SIM_BUILD) && $(VVP) ./tb_vga_visual_capture

simulation-artifacts: test-trigger test-visual-capture
	mkdir -p $(DOC_IMAGE_DIR)
	$(PYTHON) scripts/render_vcd_svg.py \
		$(SIM_BUILD)/trigger_capture.vcd \
		$(DOC_IMAGE_DIR)/trigger-capture-simulation.svg
	$(PYTHON) scripts/ppm_to_png.py \
		$(SIM_BUILD)/vga_test_patterns.ppm \
		$(DOC_IMAGE_DIR)/vga-test-patterns.png

docs-images:
	mkdir -p $(DOC_IMAGE_DIR)
	$(PYTHON) scripts/generate_visual_docs.py $(DOC_IMAGE_DIR)

sine-rom:
	$(PYTHON) scripts/gen_sine_rom.py

clean:
	rm -rf build
