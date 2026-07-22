# Design decisions

## Keep the ADC clock continuous

The timebase changes capture decimation, not the AD9280 clock. High-speed
pipeline ADC behavior can degrade at unexpectedly low clocks, and changing a
clock also complicates timing. The planned AD9280 is continuously driven at
27 MHz while `sample_tick` selects which conversions enter acquisition.

This decision must be revisited if the chosen module has a different maximum
clock, clock duty-cycle requirement, or output timing.

## Use ping-pong storage

A single 640-byte buffer can be read while it is being overwritten, which may
produce a torn trace. Two banks cost little on a Tang Nano 9K and let one bank
remain visible while the other is captured. A bank is published only after all
640 samples have been stored. The pixel domain switches banks at the final
blank pixel, before the next frame requests address zero. Acquisition is
re-armed only after the pixel domain confirms that it adopted the new bank, so
it cannot overwrite the bank still on screen.

## Make CDC explicit

Dual-clock RAM handles the sample payload, but control signals still need CDC
logic. Acquisition first stores the published bank, then toggles a ready event
one source clock later. The pixel side synchronizes the event and treats the
stable bank bit as bundled data. Its adoption pulse crosses back through a
second toggle synchronizer so a one-pixel pulse is not silently missed by the
27 MHz domain. Loss of PLL lock resets both domains into one ownership epoch.

## Keep one sample cadence per record

A timebase press during capture is queued. The current decimation continues
until the complete record is displayed and acknowledged, then the requested
step takes effect. This prevents one trace from containing samples taken at two
different intervals. If a setting changes while the trigger is only waiting,
the trigger FSM re-arms and discards the ADC pipeline word from the old cadence.

## Align video sync with rendered pixels

The registered dual-clock memory and registered RGB result make the display
path two pixel clocks deep. HSYNC and VSYNC pass through a matching fixed
two-clock pipeline. Any future renderer pipeline change must update this delay
and its test together.

## Generate 25.2 MHz with vendor PLL IP

The board provides a 27 MHz crystal. A 25.2 MHz pixel clock is a convenient
nearby rate for 640 x 480 VGA and yields exactly 60 Hz with the selected totals.
The repository does not check in generated Gowin IP. Generation settings and
the required wrapper name are documented so the file can be reproduced.

## Leave external pins unresolved

The source notes contained example ADC and VGA pin numbers, not a verified map.
Publishing those as ready-to-wire constraints would create avoidable hardware
risk. The template includes only onboard assignments confirmed by Sipeed's
official LED example; external signals remain explicit `TODO`s.

## Avoid claiming full AD9280 input range

The AD9280 supports configurable references, spans, offsets, and single-ended
or differential drive. Breakout modules may add their own regulators,
references, amplifiers, connectors, or voltage dividers. Therefore the analog
front end is specified as module-dependent rather than as a generic 0-3.3 V
input.

## Use one-bit VGA color initially

One FPGA output per color is enough for a green trace, blue grid, yellow center
line, and black background. It reduces pin count and makes initial bring-up
easier. A resistor network must be selected for the monitor's nominal 75-ohm
termination and the FPGA's drive capability.
