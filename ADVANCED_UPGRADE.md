# FPGA Digital Oscilloscope — Advanced Upgrade Guide

**Target board:** Sipeed Tang Nano 9K (`GW1NR-LV9QN88PC6/I5`)

**Base repository:** FPGA-Digital-Oscilloscope starter package

**Goal:** Evolve the starter into a hardware-validated, two-channel digital
oscilloscope with deep capture memory, measurements, FFT, UART export, and a
front-panel UI.

> [!IMPORTANT]
> This is a development roadmap, not a validated schematic or finished
> instrument. Hardware values, ADC configuration, FPGA pins, I/O-bank voltages,
> timing, resource estimates, and safe input limits must be verified against the
> exact board and module revisions before construction. Do not treat AI output
> or this guide as electrical certification.

Every phase contains four things:

1. What to build
2. A stable module contract
3. A prompt that can be given to an AI coding assistant
4. Acceptance criteria that require simulation or measured hardware evidence

## Contents

1. [Target feature set](#1-target-feature-set)
2. [System architecture](#2-system-architecture)
3. [Hardware concepts](#3-hardware-concepts)
4. [Bill of materials](#4-bill-of-materials)
5. [Pin-constraint strategy](#5-pin-constraint-strategy)
6. [Phase 0 — Bring-up](#phase-0--bring-up-and-hardware-validation)
7. [Phase 1 — Trigger engine](#phase-1--advanced-trigger-engine)
8. [Phase 2 — Deep memory](#phase-2--deep-memory-and-pre-trigger-capture)
9. [Phase 3 — Measurements and cursors](#phase-3--on-screen-measurements-and-cursors)
10. [Phase 4 — FFT](#phase-4--fft-spectrum-analyzer-mode)
11. [Phase 5 — UART and PC app](#phase-5--uart-export-and-pc-companion-app)
12. [Phase 6 — Second channel and XY](#phase-6--second-channel-and-xy-mode)
13. [Phase 7 — Front-panel UI](#phase-7--rotary-encoder-ui-and-on-screen-menu)
14. [Phase 8 — HDMI](#phase-8--hdmi-output-optional)
15. [Verification and CI](#verification-and-ci)
16. [Resource planning](#resource-planning)
17. [Using AI effectively](#using-ai-effectively)
18. [Safety](#safety)
19. [Final definition of done](#final-definition-of-done-v10)

## 1. Target feature set

| Capability | Starter | Advanced target |
| --- | --- | --- |
| Channels | 1 | 2 synchronized channels plus XY mode |
| ADC clock | 27 MHz | 27 MHz continuous clock per ADC |
| Trigger | Rising edge with hysteresis and auto | Rise/fall/either, level, hysteresis, pulse width, auto/normal/single, holdoff |
| Pre-trigger | None | Adjustable 0–100% record position |
| Capture depth | 640 samples | 4096 samples per channel |
| Viewing | One sample/column | Pan plus 1x/2x/4x/8x zoom |
| Measurements | None | Min, max, average, peak-to-peak, period, frequency, duty cycle |
| Cursors | None | Two time and two voltage cursors with delta readout |
| Spectrum | None | 512-point FFT with log-magnitude plot |
| Export | None | Framed UART protocol at a verified high baud rate |
| Controls | Buttons | Rotary encoder, buttons, and on-screen menu |
| Display | 640 x 480 VGA | VGA plus optional DVI-compatible HDMI |
| Calibration | Uncalibrated | Measured volts/div and seconds/div constants |
| Front end | Module-dependent prototype | Documented AC/DC coupling, attenuation, buffer, bias, and protection |

The performance targets are goals, not specifications. Publish measured
bandwidth, noise, channel skew, amplitude error, and trigger behavior only
after bench validation.

## 2. System architecture

```mermaid
flowchart LR
    CH1["CH1 input"] --> FE1["Verified front end"] --> ADC1["ADC 1"]
    CH2["CH2 input"] --> FE2["Verified front end"] --> ADC2["ADC 2"]

    subgraph ACQ["27 MHz acquisition domain"]
        IF1["ADC interface CH1"]
        IF2["ADC interface CH2"]
        TRIG["Advanced trigger engine"]
        CAP1["4096-sample capture CH1"]
        CAP2["4096-sample capture CH2"]
        MEAS["Measurement engine"]
        FFT["Serial 512-point FFT"]
    end

    ADC1 --> IF1 --> TRIG
    ADC2 --> IF2 --> TRIG
    TRIG --> CAP1
    TRIG --> CAP2
    CAP1 --> MEAS
    CAP1 --> FFT

    subgraph PIX["25.2 MHz pixel domain"]
        RENDER["Waveform / spectrum / XY renderer"]
        OSD["Text, cursors, grid, and menu compositor"]
        VGA["VGA timing and RGB output"]
    end

    CAP1 -->|"dual-clock RAM"| RENDER
    CAP2 -->|"dual-clock RAM"| RENDER
    MEAS -->|"CDC snapshot"| OSD
    FFT -->|"result RAM"| RENDER
    RENDER --> OSD --> VGA

    UI["Encoder and buttons"] --> CTRL["UI controller"]
    CTRL -->|"configuration handshake"| ACQ
    UART["UART protocol engine"] <--> ACQ
```

### Clock domains

| Domain | Nominal rate | Source | Users |
| --- | ---: | --- | --- |
| `clk_adc` | 27 MHz | Board oscillator | ADC interface, trigger, capture, measurements, serial FFT |
| `clk_pix` | 25.2 MHz | Gowin rPLL | Renderer, OSD, VGA timing |
| `clk_tmds` | 126 MHz | Vendor PLL, optional | Phase 8 serializer |

### CDC rules

- Use a two-flop synchronizer only for slow, independent single-bit levels.
- Transfer events with a toggle synchronizer or request/acknowledge handshake.
- Transfer sample payloads through dual-clock RAM with explicit ownership.
- Hold multi-bit settings stable while a valid toggle crosses; acknowledge
  before changing the source value again.
- Synchronize reset release separately in every clock domain.
- Write a CDC testbench or assertion for every new crossing.

### Capture-record ownership

A capture RAM is not an unlimited multi-port resource. Plan each channel as a
true-dual-port memory or equivalent verified Gowin mapping:

- Port A belongs to acquisition while recording, then to one arbiter-selected
  scan client at a time: measurement, FFT, or UART.
- Port B belongs to the pixel side and is shared on a scheduled basis between
  waveform display and the XY builder.
- A record manager latches the bank, sequence number, trigger index, channel
  mask, and effective sample interval. It releases the bank to acquisition only
  after every enabled consumer acknowledges that record.
- New captures must never overwrite a record still owned by display, export,
  measurement, FFT, or XY processing. If ping-pong banks are used, define
  whether a third trigger is dropped, queued, or stops acquisition.

Write the arbitration and acknowledgement policy before adding the second
reader. Never infer extra asynchronous RAM reads merely by connecting another
module to the array.

## 3. Hardware concepts

### 3.1 Analog front end per channel

The front end is the highest-risk part of the upgrade. Build it from the
selected ADC module's schematic and data sheet, then simulate and bench-test it
before connecting an FPGA.

```text
safe low-voltage source
        |
        +--> input protection --> AC/DC coupling --> x1/x10 attenuator
                                                    |
                                             wideband buffer
                                                    |
                                         bias / offset network
                                                    |
                                             anti-alias filter
                                                    |
                                               ADC input
```

Design requirements:

- Define input impedance, attenuation, bandwidth, and maximum non-destructive
  input from component ratings and measured clamp currents.
- Configure the ADC reference first; its reference determines the allowed
  analog span and midpoint.
- Use an amplifier stable at the required closed-loop gain, capacitive load,
  supply voltage, common-mode range, and output swing.
- MCP6002-class amplifiers are suitable only for low-bandwidth experiments,
  not a multi-megahertz front end.
- Add current limiting before clamp diodes. Clamp diodes alone do not create a
  safe oscilloscope input.
- Validate attenuation and offset using a current-limited bench supply before
  applying an AC signal.

Conceptual digitally controlled offset:

```text
FPGA PWM ---- R ----+---- buffered offset reference
                    |
                    C
                    |
                   GND
```

The PWM filter, buffer, ripple, settling time, and allowed ADC common-mode
range must be calculated. Do not connect raw PWM directly into the analog path.

### 3.2 ADC integration

For each AD9280-class channel:

```text
27 MHz FPGA clock --------------------------> ADC CLK
ADC D[7:0] ---- short, impedance-controlled paths ----> FPGA inputs
ADC OTR ------------------------------------> optional FPGA input
front-end output ---------------------------> configured ADC analog input
```

Checklist:

- Verify AVDD, DRVDD, grounds, reference pins, standby, and clamp pins from the
  exact AD9280/module schematic. Do not rely on a simplified pin drawing.
- Set the ADC digital-output supply to a level safe for the FPGA I/O bank.
- Place local decoupling according to the data sheet and module design.
- Review conversion latency, clock duty cycle, clock-to-output delay, FPGA
  setup/hold time, and input-delay constraints.
- A solderless breadboard is not a reliable platform for proving full-rate
  27–32 MSPS signal integrity.
- Share a conversion clock between channels only after checking clock fanout,
  loading, edge quality, and channel skew.

### 3.3 VGA output

The starter uses one bit per color. A later two-bit resistor network can be
added only after calculating the loaded output levels with the monitor's
nominal 75-ohm termination and the FPGA driver's output resistance.

```text
FPGA RGB bits --> calculated resistor network --> VGA pins 1/2/3
FPGA HSYNC ----> optional damping resistor ----> VGA pin 13
FPGA VSYNC ----> optional damping resistor ----> VGA pin 14
common ground -------------------------------> VGA grounds
```

Do not copy 510-ohm/1-kilohm ladder values without calculating the resulting
four levels and measuring them. Check FPGA drive current and bank voltage.

### 3.4 Encoder and buttons

```text
encoder A/B/SW ---- pull-ups ---- FPGA inputs
       |                         |
 optional RC filtering      synchronizer + debounce
encoder common ---------------- GND
```

Use a quadrature state table in RTL. An RC filter may reduce contact noise, but
software/RTL debouncing is still required.

### 3.5 UART

```text
FPGA TX --> 3.3 V USB-UART RX
FPGA RX <-- 3.3 V USB-UART TX
GND     --- common ground
```

Verify the adapter uses 3.3 V logic, not RS-232 voltage levels. The onboard
BL702 connection is an option only after checking that its pins are free and
compatible with the chosen board configuration.

### 3.6 Power

Do not assume the Tang Nano regulator can power two ADCs and two wideband
amplifiers. Calculate worst-case current, regulator dissipation, rail noise,
power sequencing, and grounding. An external low-noise supply may be required.

## 4. Bill of materials

This is a planning list. Select exact parts only after the analog and power
designs are reviewed.

| Item | Qty | Notes |
| --- | ---: | --- |
| Tang Nano 9K | 1 | Record exact PCB revision |
| Documented 8-bit ADC module or AD9280 PCB | 2 | One per channel; schematic required |
| Wideband rail-compatible amplifier | 2+ | Choose from measured requirements |
| Input connectors | 2 | BNC or safe low-voltage connector |
| AC/DC and attenuation switches | 4 | Two functions per channel |
| Input protection and current-limiting parts | 2 sets | Calculate energy and clamp currents |
| Precision attenuator resistors | 2 sets | Tolerance and voltage rating matter |
| Decoupling/filter capacitors and ferrites | As required | Follow data sheets/layout guidance |
| EC11-style rotary encoder | 1 | With push switch |
| Tactile buttons | 4 | Active-low with pull-ups |
| VGA connector and resistor network | 1 set | Calculate and measure levels |
| 3.3 V USB-UART adapter | 1 | CP2102/FT232-class, verified logic level |
| Prototype PCB | 1 | Prefer controlled layout over breadboard |

## 5. Pin-constraint strategy

Never let an AI invent physical pin numbers. Start from the official Sipeed
schematic, record both FPGA package pin and header position, then obtain a
second-person or second-pass review.

The official Sipeed LED example confirms the 27 MHz clock on package pin 52,
one active-low button/reset on pin 4, and LEDs on pins 10, 11, 13, 14, 15, and
16. Treat every other assignment—including the second button—as unresolved
until checked for the exact board revision.

```text
// tang_nano_9k_advanced.cst — non-buildable planning template
IO_LOC "clk_27m" 52;
IO_PORT "clk_27m" IO_TYPE=LVCMOS33 PULL_MODE=UP;

IO_LOC "reset_button_n" 4;
IO_PORT "reset_button_n" IO_TYPE=LVCMOS18 PULL_MODE=UP;

// TODO: resolve every signal below from the board schematic and wiring table.
// adc1_d[7:0], adc1_clk, adc1_otr
// adc2_d[7:0], adc2_clk, adc2_otr
// vga_hsync, vga_vsync, vga_r[1:0], vga_g[1:0], vga_b[1:0]
// enc_a, enc_b, enc_sw, button[3:0]
// uart_tx, uart_rx, pwm_offset1, pwm_offset2
```

Do not put placeholder tokens such as `__` into an active `.cst`; keep the
advanced constraint file out of the Gowin project until it is complete.

## Phase 0 — Bring-up and hardware validation

The starter has not been validated on hardware. Complete this phase before
implementing advanced features.

### Tasks

1. Generate the Gowin rPLL: 27 MHz input to 25.2 MHz output.
2. Complete and review the real `.cst` file.
3. Display stable VGA color bars and a grid.
4. Display the generated sine ROM without an ADC.
5. Validate one ADC channel using safe DC levels before applying an AC signal.
6. Display a live waveform and demonstrate a stable triggered 1 kHz sine.
7. Commit `docs/bringup_log.md` with pins, board revisions, reports, photos,
   instruments, and measured voltages.

### AI prompt

```text
I have a Verilog FPGA oscilloscope for the Tang Nano 9K (GW1NR-9).
Write a self-checking bring-up module vga_test_pattern.v using pure
Verilog-2001 and no vendor primitives.

Inputs:
- clk_pix at 25.2 MHz
- pixel_x[9:0], pixel_y[9:0], video_active from my VGA timing module
- mode[1:0]

Outputs:
- red[1:0], green[1:0], blue[1:0]

Modes:
0 = eight vertical color bars
1 = 32-pixel grid
2 = moving diagonal line so animation proves the pixel clock is live
3 = all white

Also write an Icarus Verilog testbench that dumps VCD, checks every color-bar
boundary, checks blanking produces black, and prints ALL TESTS PASSED only when
all assertions pass. Explain pixel-pipeline latency in comments.
```

### Acceptance

- Stable monitor lock and test pattern
- Sine ROM aligned with the grid
- Safe ADC idle code and monotonic DC response
- Photo/video of a stable triggered sine
- Reproducible Gowin reports and documented pins

## Phase 1 — Advanced trigger engine

Replace the fixed rising-edge trigger with edge and pulse-width modes.

### Module contract

```verilog
module trigger_engine (
    input  wire        clk,
    input  wire        reset,
    input  wire [7:0]  sample,
    input  wire        sample_valid,
    input  wire [7:0]  trigger_level,
    input  wire [3:0]  trigger_hysteresis,
    input  wire [1:0]  trigger_slope,   // 0 rise, 1 fall, 2 either
    input  wire [1:0]  trigger_mode,    // 0 auto, 1 normal, 2 single
    input  wire        single_arm,
    input  wire [1:0]  trigger_type,    // 0 edge, 1 pulse width
    input  wire [15:0] pulse_min,
    input  wire [15:0] pulse_max,
    input  wire [15:0] holdoff_samples,
    output reg         triggered,
    output reg         trigger_timeout
);
```

Use saturating arithmetic for `level ± hysteresis` so an 8-bit wrap cannot
create a false threshold. Specify whether pulse width means high time, low time,
or a selected polarity. The auto timeout is counted in `sample_valid` events,
so its wall-clock duration changes with decimation.

### AI prompt

```text
Write a Verilog-2001 trigger_engine with the exact port list above.

Requirements:
1. Rising trigger: arm below a saturating (level-hysteresis) threshold and
   trigger at or above level. Mirror for falling. Either-slope must remember
   which direction armed first.
2. Pulse-width mode: measure sample_valid events beyond the chosen threshold;
   trigger on the closing edge only when pulse_min <= width <= pulse_max.
3. Auto mode forces a trigger_timeout after 65535 valid samples without a
   trigger. Normal waits indefinitely. Single fires once and stays disarmed
   until single_arm.
4. After any trigger, ignore events for holdoff_samples valid samples.
5. All pulses are exactly one clk cycle. Reset behavior and priority between
   single_arm, holdoff, and timeout must be explicit.

Write a self-checking Icarus testbench. Use deterministic noisy periodic data
and assert one trigger per period with hysteresis, correct rise/fall/either
behavior, pulse-window boundaries, auto timeout, holdoff, and single-shot
re-arm. Do not require false triggers when hysteresis is zero because a
particular noise sequence may not produce them. Print ALL TESTS PASSED only
after all checks.
```

### Acceptance

- CI passes boundary and mode tests
- No horizontal jitter larger than one pixel under the documented noise test
- Single-shot captures one externally generated safe pulse and remains held

## Phase 2 — Deep memory and pre-trigger capture

Use a continuously written circular buffer. On trigger, retain a configurable
number of post-trigger samples, freeze the record, then publish it to the pixel
domain.

### Module contract

```verilog
module capture_engine #(
    parameter integer DEPTH = 4096,
    parameter integer ADDRESS_WIDTH = 12
) (
    input  wire                     clk_adc,
    input  wire                     reset_adc,
    input  wire [7:0]               sample,
    input  wire                     sample_valid,
    input  wire                     triggered,
    input  wire [ADDRESS_WIDTH-1:0] pretrigger_count,
    input  wire                     run,
    input  wire                     capture_ack_toggle,
    output reg                      capture_done_toggle,
    output reg [ADDRESS_WIDTH-1:0]  trigger_address,
    input  wire                     clk_pix,
    input  wire [ADDRESS_WIDTH-1:0] read_address,
    output reg [7:0]                read_data
);
```

Define record ordering mathematically before coding. If the oldest displayed
sample is logical index zero, the trigger sample must appear at
`pretrigger_count` unless the chosen convention intentionally differs by one.

### AI prompt

```text
Write Verilog-2001 for capture_engine using the exact interface above.

Behavior:
- Continuously write sample_valid data into a circular, registered-read,
  simple-dual-port RAM suitable for Gowin BSRAM inference.
- Do not accept a trigger until enough pre-trigger history exists.
- After a trigger, store exactly DEPTH-pretrigger_count-1 additional samples
  when the trigger sample itself occupies the trigger slot. Document and test
  this convention.
- Freeze without corrupting the record, latch trigger_address, and toggle
  capture_done_toggle once.
- Re-arm only when run permits and the consumer has acknowledged ownership;
  wait for capture_ack_toggle from the record manager before reusing the bank.
  The manager may toggle it only after all enabled record consumers release the
  published sequence number.
- Clamp or reject pretrigger_count values outside the valid range.

Also write sync_toggle and a self-checking testbench. Feed a ramp, trigger at a
known value, read the complete logical record through the one-cycle-latency
port, and verify ordering for pretrigger counts 0, 1024, 2048, and 4095.
Check no write occurs while the frozen record belongs to the display domain.
Print ALL TESTS PASSED only after all cases.
```

### Renderer upgrade

Display 640 samples selected from the 4096-sample logical record. Implement
`view_offset` for panning and zoom modes with explicitly defined skip/repeat
behavior. Clip every computed address to the record range.

### Acceptance

- Trigger position is correct at all four tested pre-trigger settings
- The display can pan through the frozen record without tearing
- Zoom behavior and record boundaries are covered by simulation

## Phase 3 — On-screen measurements and cursors

Run measurements only against a frozen, immutable record. Publish all results
as one snapshot so the text overlay never combines values from two captures.

### Measurement engine

Scan the 4096-sample record twice: first for extrema and sum, then with the
measured midpoint for crossings and duty. Calculate:

- `vmin`, `vmax`, peak-to-peak, and average ADC code
- rising mid-level crossing count, first crossing, and last crossing
- period in stored-sample intervals when at least two valid crossings exist
- duty cycle, with its threshold and partial-cycle policy documented

`sum >> 12` computes the average only when the record contains exactly 4096
samples. Parameterized designs must divide by `DEPTH`, or restrict `DEPTH` to a
power of two and derive the shift. Use wider accumulators and define rounding.

### AI prompt: measurement engine

```text
Write a synthesizable Verilog-2001 measure_engine for a frozen 4096x8 capture.

Inputs:
- clk, reset, start
- rd_data[7:0] from a synchronous RAM with one-cycle read latency

Outputs:
- rd_address[11:0]
- vmin[7:0], vmax[7:0], vpp[7:0], vavg[7:0]
- period_samples[15:0], duty_permille[9:0]
- period_valid, duty_valid, busy, done

On start, issue and retire exactly 4096 reads while accounting for the RAM
latency. Compute min, max, a 20-bit sum, and the midpoint
(vmin+vmax+1)/2. Because the midpoint is known only after the extrema scan,
use a documented second scan for crossings, or store enough state to prove a
correct alternative. Detect rising crossings with a saturating +/-4 LSB
hysteresis band. Compute period from first/last crossing and crossing count;
never divide by zero. Define whether duty uses the entire record or complete
cycles only and expose a valid flag.

Include a self-checking Icarus testbench for constant, ramp, and eight-cycle
square-wave records. Check first/last addresses, extrema, average, period,
duty, valid flags, start-while-busy behavior, and the final RAM response.
Print ALL TESTS PASSED only after every case succeeds.
```

### Text overlay

Use an 8 x 16 font ROM and a 40 x 4 character buffer for screen rows 416–479.
Generate the font data with `scripts/font_gen.py`; record the font's license
and source beside the generated file. A formatter may use double-dabble
binary-to-BCD conversion, but it should prepare text between frames rather
than stall the pixel pipeline.

### AI prompt: font and statistics overlay

```text
Create three compatible components:

1. scripts/font_gen.py emits font8x16.hex for printable ASCII 32..126, 16
   bytes per glyph. Use only an embedded public-domain or permissively licensed
   font and emit its attribution/license in the generated-file header or a
   neighboring NOTICE file.
2. text_overlay.v renders a 40x4 character RAM at y=416..479. It accepts a
   write port (we, waddr[7:0], wdata[7:0]), uses registered character/font ROM
   reads, compensates pixel coordinates for the declared pipeline latency, and
   outputs text_pixel plus text_active.
3. stats_formatter.v converts vpp, vavg, and freq_hz[19:0] into fixed-width
   ASCII fields such as `VPP=123 LSB F=10.0 kHz`. Do not label ADC codes as
   volts until calibration constants are supplied.

Write self-checking testbenches for address boundaries, blanking, first/last
glyphs, pipeline alignment, decimal conversion, overflow markers, and stable
character-buffer updates.
```

### Cursor overlay

Two vertical time cursors and two horizontal voltage cursors are dashed for
visibility. Convert cursor deltas to time and voltage only from the active
stored-sample interval and calibrated ADC transfer function.

```text
Write Verilog-2001 cursor_overlay. Inputs are pixel_x[9:0], pixel_y[9:0],
t1/t2[9:0], v1/v2[9:0], four enable bits, and video_active. Draw vertical
time cursors and horizontal voltage cursors with a four-pixels-on,
four-pixels-off pattern. Output cursor_pixel and color[1:0] through one
declared pipeline register. Define priority where cursors intersect and test
disabled, edge, intersection, dash-phase, blanking, and latency cases.
```

### Acceptance

- Known simulation records produce exact extrema, average, period, and duty
- The overlay stays aligned through active-video and blanking boundaries
- Frequency agrees with a calibrated generator within 2% over the validated
  range
- Voltage agrees within two ADC-code equivalents only after front-end gain,
  offset, and reference calibration; otherwise display values in ADC codes

## Phase 4 — FFT spectrum-analyzer mode

The target is a 512-point, fixed-point, radix-2 FFT using one time-multiplexed
butterfly. Load every eighth sample from a 4096-sample record, remove the ADC
midpoint, apply a Hann window, and place samples in bit-reversed order. Store
512 complex values as signed 16-bit real and imaginary components.

Convert the centered ADC input to Q1.15 as `(signed(sample)-128) << 8` before
the Q1.15 Hann multiplication, then round and saturate the product back to
Q1.15. This normalization preserves the intended dynamic range; the fixed-
point golden model must use exactly the same operation order.

Scale each of the nine stages by one bit unless a verified block-scaling
scheme replaces it. Approximate magnitude as
`max(abs(re),abs(im)) + min(abs(re),abs(im))/2`, then compute a monotonic log2
code using a leading-one detector and normalized fractional bits. Saturate
absolute value for the most-negative two's-complement input.

### AI prompt

```text
Write a synthesizable Verilog-2001 512-point radix-2 decimation-in-time FFT
for a 27 MHz GW1NR-9 target.

- Use one registered butterfly and an in-place 512x32 synchronous RAM.
- Load every eighth byte from a one-cycle-latency 4096x8 capture interface,
  convert `(signed(sample)-128) << 8` to Q1.15, multiply by a 512x16 Q1.15
  Hann coefficient, round and saturate back to Q1.15, and store in bit-reversed
  order.
- Generate Hann and 256 Q1.15 complex twiddle ROM files with deterministic
  Python scripts. State coefficient rounding and endpoint conventions.
- Sequence all nine stages with explicit read, multiply, write-back latency.
- Use a legal true-dual-port RAM schedule, or a documented multi-cycle schedule
  that fetches both operands and writes both results without assuming four
  operations on a single-port RAM in one cycle.
- Arithmetic-shift each butterfly output by one per stage and define every
  intermediate width, rounding rule, and saturation/wrap policy.
- For bins 0..255, calculate alpha-max-plus-beta-min magnitude and an 8-bit
  monotonic log2 code. Write a 256x8 result RAM and pulse done once.
- Infer DSPs with registered `a * b` expressions; isolate any vendor-specific
  RAM or multiplier wrapper behind a clearly named module.

Include a cycle-accurate testbench and scripts/golden_fft.py. Test DC, impulse,
bin-centered sines at bins 1, 10, and 127, two tones, maximum negative input,
and back-to-back start attempts. Compare selected complex outputs and all
result bins with a fixed-point golden model using explicit tolerances. Assert
that bin 10 is the maximum for its test tone and distant bins meet a justified
relative-level threshold. Print ALL TESTS PASSED only after every comparison.
```

### Spectrum renderer prompt

```text
Write spectrum_renderer.v in the pixel domain. Read a synchronous 256x8
log-magnitude RAM, draw each bin as a two-pixel-wide cyan bar in y=16..400,
and add horizontal grid lines every 32 codes. Support scope, spectrum, and
split-screen modes without changing VGA timing. Account for RAM latency,
clip every coordinate, and test the first/last bins, zero/full-scale bars,
blanking, split-screen clipping, and pipeline alignment.
```

### Acceptance

- Fixed-point simulation agrees with the checked-in golden model
- A bin-centered tone produces the expected dominant bin and documented
  leakage floor
- A hardware frequency sweep moves the peak monotonically through the
  expected bins
- A square-wave test shows dominant odd harmonics; no ideal `1/n` claim is
  made without accounting for windowing, bandwidth, quantization, and clipping

Synthesis reports—not estimates—decide whether the serial FFT fits and meets
timing. Twiddle accuracy, DSP inference, RAM mode, and completion latency must
all be recorded.

The FFT input sample rate is `Fs_fft = Fs_stored / 8`, so the 512-point bin
spacing is `Fs_fft / 512 = Fs_stored / 4096`. `Fs_stored` already includes the
active acquisition decimation. Carry that rate as capture metadata and use it
for the spectrum axis; do not label bins from the raw 27 MHz clock unless the
timebase actually stores every sample.

## Phase 5 — UART export and PC companion app

Use a versioned binary protocol and keep its byte order stable:

```text
0xA5 0x5A | CMD | LEN_L LEN_H | PAYLOAD[LEN] | CRC8
```

CRC-8 uses polynomial `0x07`, initial value `0x00`, no reflection, and no
final XOR. Calculate it over `CMD`, both length bytes, and payload—not the sync
bytes. Multi-byte payload values are little-endian. Cap `LEN` before accepting
a frame.

| Command | Direction | Meaning |
| --- | --- | --- |
| `0x01` | Host to FPGA | Request capture; payload is `channel_mask:u8` |
| `0x02` | Host to FPGA | Request FFT; payload is `channel:u8` |
| `0x03` | Host to FPGA | Request protocol version and current settings |
| `0x10` | Host to FPGA | Set trigger; v1 payload is level, slope, mode, type, hysteresis (`u8` each), then holdoff, pulse-min, pulse-max (`u16` each) |
| `0x11` | Host to FPGA | Set timebase; payload is `timebase_code:u8` |

Version 1 replies use `request CMD | 0x80` on success:

| Reply | Version 1 payload, in order |
| --- | --- |
| `0x81` capture | `version:u8`, `channel_mask:u8`, `sample_count:u16`, `trigger_index:u16`, `adc_clock_hz:u32`, `decimation:u16`, `capture_sequence:u32`, then all CH1 samples if bit 0 is set, followed by all CH2 samples if bit 1 is set |
| `0x82` FFT | `version:u8`, `channel:u8`, `bin_count:u16`, `adc_clock_hz:u32`, `capture_decimation:u16`, `fft_stride:u16`, `capture_sequence:u32`, then log-magnitude bins |
| `0x83` status | `version:u8`, `state_flags:u8`, `channel_mask:u8`, `timebase_code:u8`, `adc_clock_hz:u32`, `decimation:u16`, `trigger_index:u16`, `pretrigger_count:u16`, `capture_sequence:u32` |
| `0x90`, `0x91` acknowledgement | `version:u8`, `status:u8`, `settings_sequence:u32` |
| `0xFF` error | `original_cmd:u8` (zero if unknown), `error_code:u8` |

Define error codes `1=bad CRC`, `2=bad length`, `3=unknown command`, `4=busy`,
`5=invalid value`, and `6=timeout/framing`. A receiver may silently discard a
bad-CRC frame if replying would be ambiguous, but the host must time out and
retry. `state_flags` and channel-mask bits need named constants in both RTL and
Python. Increasing or reordering any payload requires a new protocol version.

Target 921600 baud, 8N1. Because `27 MHz / 921600` is not an integer, use a
fractional phase accumulator and verify sampling margin and accumulated error
in simulation. Lower rates remain useful during bring-up. A 4096-byte record
alone occupies about 44.4 ms of 921600-baud 8N1 line time; two channels occupy
about 88.9 ms before headers. The UI must not imply a faster export refresh
rate, and the UART must own and release the exact capture sequence it streams.

### AI prompt: RTL

```text
Write Verilog-2001 uart_tx.v, uart_rx.v, and proto_engine.v for a 27 MHz clock.

UART requirements:
- Parameterized baud; default 921600, 8N1.
- Fractional phase accumulator rather than a rounded integer divisor.
- RX synchronizer, center sampling, framing-error output, and clean ready/valid
  handshakes. State the accumulator formula and measured simulation error.

Protocol requirements:
- Parse A5 5A | CMD | LEN_L LEN_H | payload | CRC-8/0x07 using the exact CRC
  parameters in this document.
- Reject lengths above a parameterized maximum before writing payload memory.
- Reset parsing after a 10 ms inter-byte timeout, bad CRC, unknown command, or
  framing error, and resynchronize without requiring FPGA reset.
- Command 01 streams a frozen 4096-byte capture through a synchronous RAM read
  port; command 02 streams 256 FFT bytes; 03 returns a versioned settings
  structure; 10 and 11 update shadow registers and publish one settings toggle.
- Implement every Version 1 request/reply payload, ACK/NACK code, channel-mask
  bit, metadata field, and little-endian encoding exactly as documented above.
- Acquire the record manager's scan port before exporting and acknowledge the
  capture sequence only after its final CRC byte has been accepted by UART TX.
- Do not let UART overwrite an in-flight acquisition-domain configuration.

Write self-checking tests with clock/baud mismatch at the documented tolerance,
all byte values, loopback, one-cycle RAM latency, maximum lengths, truncated
frames, overlength, bad CRC, timeout, invalid stop bit, unknown commands, and a
bad frame followed by a good frame. Compare the entire capture reply and CRC.
Print ALL TESTS PASSED only after every case.
```

### AI prompt: PC application

```text
Write scripts/scope_client.py using pyserial, numpy, and matplotlib. Implement
the exact framed protocol and CRC parameters from this guide, with robust sync
search, bounded lengths, timeouts, retries, and clear diagnostics.

Features:
- Live capture plot with sample/time axes and optional calibrated volts from
  --adc-full-scale, --offset, and --gain; default to ADC codes if absent.
- A numpy FFT subplot used to cross-check the FPGA result.
- --single, --save FILE.csv, --port, --baud, and --samplerate options.
- A trigger-setting command matching the versioned CMD 10 payload.
- --fake mode that needs no serial device and deterministic unit tests for CRC,
  frame parsing across arbitrary chunks, corruption recovery, and CSV output.

Do not update matplotlib widgets from a serial-reader thread; pass complete
records through a queue or use a single event loop.
```

### Acceptance

- FPGA capture bytes and saved CSV bytes match exactly
- The PC FFT and FPGA FFT identify the same peak bin for the same frozen record
- Parser fuzz/error tests recover at the next valid frame
- Sustained export never changes RAM while it is owned by the UART reader

## Phase 6 — Second channel and XY mode

Duplicate the documented front end and ADC, then share the conversion clock
only after verifying fanout and edge quality. Capture both channels from the
same `sample_valid` event and the same accepted trigger so sample index `n`
has the same time meaning in both records. Add CH1/CH2 trigger-source selection
and measure residual channel skew on hardware.

Render CH1 in green and CH2 in yellow with independent vertical positions.
For XY mode, map CH1 to X and inverted CH2 to Y in a 256 x 256 one-bit
occupancy buffer.

A one-bit bank supports a complete redraw, not analog-style intensity decay.
True persistence needs multi-bit intensity storage plus a proven decrement
schedule, or a different accumulation method with a measured bandwidth cost.

One 640 x 480 VGA vertical blank contains about 36,000 pixel clocks, but
clearing 65,536 bits and plotting 4,096 points takes at least 69,632 simple
operations. Therefore, do not promise a complete clear-and-plot pass in one
blanking interval. Use two banks and a multi-frame build scheduler, or use a
decay representation whose update bandwidth is proven.

### AI prompt

```text
Write Verilog-2001 xy_renderer.v for two frozen 4096x8 capture RAMs and a
640x480 pixel stream.

- Use two 256x256x1 frame-buffer banks. The active bank is read-only to the
  pixel domain; the inactive bank is cleared and then populated from all 4096
  synchronized sample pairs.
- Acquire the display-side capture read ports through the shared arbiter; do
  not collide with waveform reads or mix channel sequence numbers.
- Treat capture reads and frame-buffer reads/writes as synchronous and declare
  every latency.
- Let the builder run during available clocks across as many video frames as
  required. Never swap until clearing and plotting are both complete, and swap
  only at a frame boundary through a safe ownership handshake.
- Map (ch1, ch2) to (ch1, 255-ch2), then display the completed bank inside the
  256x256 window x=192..447, y=112..367.
- Define what happens when a new capture arrives while a bank is being built;
  do not silently mix records.

Provide a self-checking testbench for bank ownership, full clearing, first and
last addresses, swap timing, capture replacement policy, and sine/cosine input.
Dump the completed occupancy bank as a portable PGM image and assert expected
cardinal points before printing ALL TESTS PASSED.
```

### Acceptance

- Both traces refer to the same capture and remain aligned while panning
- Same-frequency signals with a controlled phase shift produce the expected
  Lissajous family
- No partially cleared or partially plotted XY bank is ever displayed
- The implemented mode is called redraw, not decay/persistence, unless a
  multi-level decay algorithm is separately implemented and verified
- Measured CH1-to-CH2 skew is recorded in `docs/validation.md`

## Phase 7 — Rotary-encoder UI and on-screen menu

The encoder changes the selected field; its push switch advances selection.
Buttons provide Run/Stop, display mode, Single, and Force Trigger. A typical
menu is:

```text
[TIME 5 us] [TRIG rise 128] [MODE auto] [PRE 50%] [CH2 on] [ZOOM 2x]
```

Show trigger level in ADC codes until calibrated volts are available. Keep UI
state in one controller, then transfer an atomic configuration snapshot to the
acquisition domain. UART and local controls must have a defined arbitration
rule. Use one UI step per mechanical detent. Encode pre-trigger choices as
`0, 1024, 2048, 3072, 4095` samples, displayed as `0%, 25%, 50%, 75%, ~100%`;
4095 is the largest legal trigger index in a 4096-sample record.

### AI prompt

```text
Write synthesizable Verilog-2001 modules debounce.v, encoder_decode.v, and
ui_controller.v.

- Synchronize every asynchronous control before debouncing.
- debounce accepts a parameterized number of consecutive stable cycles.
- encoder_decode uses the legal Gray-code transition table, accumulates four
  valid quarter-steps into one x1-per-detent step_up/step_down event, and
  reports illegal transitions without inventing movement.
- ui_controller stores timebase[2:0], trigger_level[7:0],
  trigger_slope[1:0], trigger_mode[1:0], pretrigger selection,
  zoom[1:0], view_offset[11:0], ch2_enable, display_mode[1:0], run, and
  selected_field[3:0]. Clamp or wrap each field according to a table in
  comments.
- Accept an external settings write port from UART. UART writes win if local
  and external changes occur together. Publish only complete settings through
  a request/acknowledge snapshot handshake; never synchronize the bus bitwise.
- Preserve settings across display-mode changes; reset to documented defaults.
- Add menu_formatter.v that writes fixed-width labels and selected-field
  attributes into the text overlay. Its attribute RAM must make the selected
  field visibly distinct without rewriting live character cells mid-frame.

Write tests for clockwise/counterclockwise detents, bounce bursts, illegal and
reversed transitions, held buttons, simultaneous local/UART writes, every
field boundary, selection wrap, reset defaults, and snapshot stability while
the request is in flight. Print ALL TESTS PASSED only after all cases.
```

### Acceptance

- Every setting is controllable from the panel and visibly highlighted
- Bounce never creates an extra detent in the defined test sequences
- UART/local priority and CDC behavior match the documented contract
- Settings survive display-mode changes and reset to known power-on values

## Phase 8 — HDMI output (optional)

Keep VGA as the recovery output. The stretch goal is DVI-compatible video over
the board's HDMI connector; it does not include HDMI audio, HDCP, CEC, or a
claim of HDMI certification.

For 640 x 480 timing near 60 Hz, encode three TMDS channels in the pixel
domain and serialize each 10-bit symbol at ten bits per pixel. A 5x clock with
double-data-rate output is one possible implementation, but the exact PLL,
clock-divider, serializer, differential-buffer primitives, reset sequence,
and placement constraints must follow the installed Gowin toolchain's user
guides and the official Tang Nano 9K schematic/example for the exact revision.
Do not ask an AI to invent connector pins or primitive ports.

An FPGA LVDS output buffer can produce a signal that a particular monitor
accepts without meeting the TMDS electrical specification. Before describing
the output as compliant, verify I/O-bank voltage, output swing, common-mode
behavior, termination, differential pin capability, and the board's coupling
network. Otherwise call it experimental DVI-compatible monitor output.

### AI prompt

```text
Create two separately reviewable parts for DVI-compatible output.

1. tmds_encoder.v: a vendor-independent Verilog-2001 TMDS data-island-free
   video encoder. Implement transition minimization, running disparity, and
   the four blanking control tokens from the DVI specification. Reset disparity
   during control periods as required. Provide a reference-model testbench that
   compares every symbol for exhaustive input bytes under multiple disparity
   histories, checks all control tokens, and bounds running disparity over
   long deterministic random streams.
2. tangnano9k_dvi_wrapper.v: a clearly marked vendor-specific integration
   shell with ports for three 10-bit TMDS symbols, pixel clock, reset, and four
   differential lanes. Leave primitive instances as version-checked TODOs
   unless their names, parameters, and ports are copied from the installed
   Gowin primitive documentation or an official matching Sipeed example.

Document the required pixel/serializer clock relationship and CDC boundary.
Do not provide guessed physical pins. Verify PLL lock/reset sequencing,
generated-clock constraints, lane order, and serializer bit order. Include
simulation of symbol ordering and a hardware bring-up pattern before connecting
the live renderer.
```

### Acceptance

- The reference model agrees with every simulated TMDS symbol and control code
- Gowin clock and timing reports pass with the actual primitive integration
- A hardware test pattern is stable on at least one documented monitor
- VGA continues to work as fallback

## Verification and CI

Every module needs a self-checking testbench, deterministic stimulus, useful
failure messages, and a nonzero simulator exit on failure. A printed `PASS`
string is not sufficient if assertions can fail without changing the exit
status.

At system level, add `sim/tb_system.v` below the physical-pin layer. Model both
clock domains, synchronous RAM latency, ADC sample streams, reset sequencing,
trigger-to-capture ownership, rendering, and UART export. A watchdog must prove
that a transaction completes or fails explicitly instead of hanging forever.

Upgrade the existing workflow only after the current tests remain green:

```text
Update the repository's Makefile and GitHub Actions HDL workflow.

- `make lint` runs Verilator lint on explicit top-level file lists; do not pass
  unrelated modules together in a way that creates false MULTITOP failures.
- `make test` compiles and runs every supported self-checking testbench.
- Each simulation returns nonzero on failure and prints ALL TESTS PASSED only
  at successful completion.
- CI installs pinned or logged Icarus Verilog and Verilator versions, runs lint
  and tests, and uploads VCD/log artifacts only after a failure.
- Do not broadly suppress warnings. Document narrowly justified suppressions
  such as intentionally unused pins at the relevant module or command.
- Add deterministic Python unit tests for ROM generators, the fixed-point FFT
  model, protocol parser, and fake PC-client mode.
```

### Hardware validation record

Commit instruments, configurations, uncertainty, raw observations, and plots
to `docs/validation.md`; do not record only a pass/fail verdict.

| Test | Instrument | Initial target |
| --- | --- | --- |
| Shorted-input noise | Scope input safely shorted | Record peak-to-peak codes and RMS; set a limit from evidence |
| DC transfer | Calibrated low-voltage source/DMM | Monotonic codes; fit offset and gain |
| Amplitude accuracy | Calibrated generator | Within the project's declared post-calibration tolerance |
| Frequency accuracy | Generator and reference counter/scope | Within 2% across the validated range |
| Trigger stability | Noise-added safe sine | No more than one-pixel jitter under the documented test |
| Pre-trigger | Safe single pulse | Correct sample position for all supported percentages |
| FFT | Bin-related sine frequencies | Correct peak and documented leakage/spurs |
| Bandwidth | Amplitude sweep | Record measured -3 dB point; do not assume ADC bandwidth |
| Channel skew | Same source split safely to CH1/CH2 | Record mean and worst-case skew in samples/time |
| UART | Logic analyzer plus host tests | Correct baud, framing, CRC, and full-record payload |

## Resource planning

The table is an estimate, not a fit guarantee. Confirm the exact device
resources in Gowin EDA, then record post-synthesis LUT, register, BSRAM, DSP,
PLL, and timing reports after each phase.

| Block | LUT estimate | 18-Kibit-class BSRAM estimate | DSP estimate | Dedicated resources |
| --- | ---: | ---: | ---: | --- |
| Two-channel acquisition and triggers | 900 | 0 | 0 | — |
| Two 4096 x 8 capture memories | 100 | 4 | 0 | — |
| Waveform renderer, grid, and cursors | 700 | 0 | 0 | — |
| Character buffer and font | 300 | 1–2 | 0 | — |
| Measurement engine | 500 | 0 | 0–1 | — |
| Serial FFT, coefficients, and result RAM | 1,200 | 3–5 | 3–4 | — |
| Two 256 x 256 x 1 XY banks | 150 | about 8 | 0 | — |
| UART and protocol | 400 | 0–1 | 0 | — |
| UI and menu | 400 | 0 | 0 | — |
| VGA pixel-clock generation | about 0 | 0 | 0 | 1 PLL |
| Optional DVI wrapper | 500 | 0 | 0 | likely another clocking resource, divider, and 4 serializer/differential lanes; verify in tools |
| **Planning total** | **about 5,150** | **16–20** | **3–5** | **must be checked for the exact device/tool flow** |

The memory count depends on legal depth/width modes and packing, not just total
bits and legal port modes; arbitration requirements can increase it. If the
build is short on BSRAM, reduce or remove the XY redraw
buffers first, consider 128 x 128 XY storage, or reduce the FFT length. Do not
trade away capture correctness or CDC safety merely to meet an estimate.

## Using AI effectively

1. Work on one module and its testbench at a time. Paste the exact interface
   from this guide.
2. State the target, language, clocks, reset polarity, RAM latency, arithmetic
   widths, and vendor-primitive policy in every prompt.
3. Run the tests yourself. Give the assistant exact compiler output and a
   small relevant waveform description when asking for a correction.
4. Require explanations for CDC ownership, arithmetic overflow, and every
   off-by-one convention.
5. During integration, review widths, signedness, clock domains, reset release,
   RAM latency, and configuration-update atomicity explicitly.
6. Never accept invented FPGA pins, analog limits, primitive ports, or
   electrical component values. Verify them from the exact primary documents
   and bench measurements.
7. Keep `docs/decisions.md` with the chosen option, alternatives, evidence, and
   reason for every material architectural decision.
8. Use one phase per branch or pull request, keep CI green, and tag only
   hardware-verified milestones such as `v0.1-bringup` and `v1.0`.

## Safety

> [!CAUTION]
> This project has no protective isolation and is not a safety-rated test
> instrument. Never connect it to mains wiring, mains-referenced circuits,
> high-energy batteries, motor drives, inverters, or any source whose voltage,
> common-mode level, or fault energy has not been proven safe for the complete
> front end and connected computer.

- During bring-up, use only current-limited, extra-low-voltage sources with a
  shared reference that you understand.
- No maximum input voltage is specified by this guide. Derive one from the
  completed schematic, resistor power/voltage ratings, amplifier/ADC absolute
  maximum ratings, clamp-current limits, PCB spacing, supply state, and fault
  analysis, then validate below that limit.
- Clamp diodes can reduce stress on electronics; they do not protect a person
  and do not create isolation.
- Verify every power rail, polarity, reference voltage, I/O-bank voltage, and
  ground connection with a current-limited supply before installing both ADCs.
- Treat the USB-connected computer as part of the grounding system.
- Stop testing if any component heats unexpectedly, a rail draws excess
  current, or an ADC code clips at an unexplained level.

## Final definition of done (`v1.0`)

- [ ] Phases 0–7 are implemented through reviewed pull requests
- [ ] Every included RTL/Python test is deterministic and green in CI
- [ ] Synthesis, place-and-route, timing, utilization, and CDC reviews pass
- [ ] `docs/validation.md` contains repeatable measured results and uncertainty
- [ ] Channel calibration constants and their valid ranges are documented
- [ ] A demo shows triggered capture, pre-trigger pan/zoom, measurements, FFT,
      two-channel/XY operation, and a verified UART plot
- [ ] Schematics, exact parts, board revisions, wiring, and final constraints
      are committed
- [ ] README status and safety limitations match the evidence; unverified
      caveats are removed only when the corresponding tests exist
- [ ] Optional HDMI, if included, passes its own simulation/timing/hardware
      criteria without removing VGA fallback

When these boxes are backed by committed evidence, the repository has moved
from a starter design to a measured, reproducible instrument project. It is
still a DIY, non-isolated device—not a certified commercial oscilloscope.
