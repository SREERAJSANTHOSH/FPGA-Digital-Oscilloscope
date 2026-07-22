# Roadmap

## Phase 1 — Toolchain and VGA

- [ ] Program an LED blink design
- [ ] Generate and lock the 27 MHz to 25.2 MHz rPLL
- [ ] Show a stable solid color and color bars
- [ ] Show the oscilloscope grid

Milestone: the monitor remains locked to a clean 640 x 480 image.

## Phase 2 — Renderer without hardware input

- [ ] Generate `rtl/sine_rom.v`
- [ ] Render three sine cycles across 640 columns
- [ ] Verify one-cycle RAM/pixel alignment
- [ ] Capture a README-quality image

Milestone: a connected green sine trace is aligned to the grid.

## Phase 3 — ADC electrical bring-up

- [ ] Select and document the exact ADC module
- [ ] Confirm supply rails, reference mode, input span, and logic levels
- [ ] Build and measure the input-conditioning network
- [ ] Complete/review the external GPIO constraints
- [ ] Verify the 27 MHz ADC clock and digital bus timing

Milestone: raw codes respond monotonically to a safe known input.

## Phase 4 — Triggered acquisition

- [ ] Run the trigger simulation in CI
- [ ] Confirm a 640-sample bank is published atomically
- [ ] Test a 500 Hz sine and a square wave
- [ ] Confirm stable rising-edge display on every timebase

Milestone: a repeatable periodic input appears stationary.

## Phase 5 — Measurement and polish

- [ ] Add adjustable trigger level and hysteresis
- [ ] Add volts/div and seconds/div calibration
- [ ] Measure frequency and peak-to-peak value
- [ ] Add on-screen text
- [ ] Record a demo GIF/video
- [ ] Publish measured bandwidth and limitations
- [x] Choose a repository license (MIT)

## Stretch goals

- Pre-trigger history
- Falling/auto/single-shot trigger modes
- UART sample export and Python plotting
- Averaging or FIR filtering
- HDMI output
- Second channel
- Formal checks for counters and capture length
