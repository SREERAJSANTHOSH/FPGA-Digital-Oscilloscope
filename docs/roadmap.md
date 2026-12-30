# Roadmap

## Phase 1 — Toolchain and VGA

- [ ] Program an LED blink design
- [ ] Generate and lock the 27 MHz to 25.2 MHz rPLL
- [ ] Build `vga_bringup_top` and show stable bars, grid, geometry, and white
- [ ] Confirm PLL-loss reset and display recovery

Milestone: the monitor remains locked to a clean 640 x 480 image.

## Phase 2 — Renderer without hardware input

- [ ] Generate `rtl/sine_rom.v`
- [ ] Render three sine cycles across 640 columns
- [ ] Verify two-cycle RGB/sync alignment and address-zero bank adoption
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

- [ ] Run all 18 self-checking simulations in CI
- [ ] Confirm a 640-sample bank is published atomically
- [ ] Confirm every publication receives exactly one display acknowledgement
- [ ] Test sine and square-wave frequencies selected to show at least two cycles
      in each timebase's record duration
- [ ] Confirm stable rising-edge display on every timebase

Milestone: a repeatable periodic input appears stationary.

## Phase 5 — Measurement and polish

- [x] Add trigger hysteresis and auto trigger (simulation only)
- [ ] Add run-time trigger level control
- [ ] Add volts/div and seconds/div calibration
- [ ] Measure frequency and peak-to-peak value
- [ ] Add on-screen text
- [ ] Record a demo GIF/video
- [ ] Publish measured bandwidth and limitations
- [x] Choose a repository license (MIT)

Milestone: first document hardware-functional behavior, then separately mark
the project calibrated/characterized only after gain, offset, timebase, noise,
bandwidth, aliasing, and safe input limits have measured evidence.

## Stretch goals

- Pre-trigger history
- Falling-edge and single-shot trigger modes
- UART sample export and Python plotting
- Averaging or FIR filtering
- HDMI output
- Second channel
- Formal checks for counters and capture length
