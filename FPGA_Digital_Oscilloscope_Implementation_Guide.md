# FPGA Digital Oscilloscope — Implementation Guide

**Target:** Sipeed Tang Nano 9K (`GW1NR-LV9QN88PC6/I5`)

**Design stage:** Corrected RTL baseline; physical hardware not yet validated

**Purpose:** Turn the repository into a reproducible, safely tested,
single-channel FPGA oscilloscope before attempting the features in
[ADVANCED_UPGRADE.md](ADVANCED_UPGRADE.md).

> [!WARNING]
> This project is a non-isolated development instrument. It is not safe for
> mains, mains-referenced circuits, motor drives, inverters, automotive power,
> high-energy batteries, or unknown sources. Start only with current-limited,
> extra-low-voltage bench signals whose ground relationship is understood.

![FPGA digital oscilloscope system overview](docs/images/system-overview.svg)

## Contents

1. [What this guide implements](#1-what-this-guide-implements)
2. [System architecture](#2-system-architecture)
3. [Analog and electrical design](#3-analog-and-electrical-design)
4. [Clock, reset, memory, and CDC design](#4-clock-reset-memory-and-cdc-design)
5. [RTL module guide](#5-rtl-module-guide)
6. [Tang Nano constraints](#6-tang-nano-constraints)
7. [Simulation workflow](#7-simulation-workflow)
8. [Step-by-step hardware bring-up](#8-step-by-step-hardware-bring-up)
9. [Calibration and characterization](#9-calibration-and-characterization)
10. [Troubleshooting](#10-troubleshooting)
11. [Known limitations](#11-known-limitations)
12. [Definition of done](#12-definition-of-done)

## 1. What this guide implements

The checked-in base design has these intended properties:

| Item | Base implementation |
| --- | --- |
| FPGA board | Sipeed Tang Nano 9K |
| FPGA input clock | 27 MHz onboard oscillator |
| ADC interface | One 8-bit parallel, AD9280-class module |
| ADC conversion clock | Continuous 27 MHz output from the FPGA |
| Stored-sample decimation | 1, 4, 16, 64, or 256 |
| Capture | Rising-edge trigger, 640 samples |
| Memory | Two 1024 x 8 ping-pong banks |
| Display | 640 x 480 VGA timing from a 25.2 MHz pixel clock |
| Color depth | One bit each for red, green, and blue |
| Verification | 18/18 self-checking Icarus Verilog benches pass in GitHub Actions; reproducible visual artifacts included |

The design is deliberately small. The following choices are **not** valid for
this repository:

- Basys 3/Nexys A7/DE10-Lite device selections and Xilinx `.xdc` pins
- A 100 MHz ADC clock derived by directly assigning a board clock
- A 25 MHz toggle-flop divider presented as a 25.175/25.2 MHz VGA clock
- Guaranteed 100 MSPS operation
- A generic `0–3.3 V` ADC input range
- A claimed `+/-30 V` input range or protection created only by clamp diodes
- Xilinx `ram_style` attributes as proof that Gowin BSRAM will be inferred

Use Gowin EDA reports, the exact Tang Nano schematic, the exact ADC-module
schematic, and measured bench results as the sources of truth.

### Base milestone

The base project is complete only when a safe periodic signal produces a
stationary trace, the build is reproducible, and the actual pins, input span,
calibration, timing, and measured limitations are committed. Advanced trigger,
deep memory, FFT, UART, second-channel, XY, UI, and DVI work comes afterward.

## 2. System architecture

```mermaid
flowchart LR
    SRC["Safe low-voltage source"] --> COUPLE["Verified AC/DC coupling"]
    COUPLE --> ATTEN["Attenuation / buffer / bias"]
    ATTEN --> FILTER["Anti-alias network"]
    FILTER --> ADC["Documented 8-bit ADC module"]

    subgraph ACQ["27 MHz acquisition domain"]
        ADCIF["adc_interface"] --> DEC["timebase sample enable"]
        DEC --> TRIG["trigger_capture"]
    end

    ADC -->|"D0-D7"| ADCIF
    ACQCLK["continuous adc_clk"] --> ADC
    TRIG -->|"write inactive bank"| RAM["sample_buffer\n2 x 1024 x 8"]

    subgraph PIX["25.2 MHz pixel domain"]
        BANK["display_bank_controller"] --> RENDER["waveform_renderer"]
        TIMING["vga_controller"] -->|"coordinates"| RENDER
        TIMING --> SYNC["vga_sync_pipeline"]
    end

    TRIG -->|"ready toggle + stable bank"| BANK
    RAM -->|"registered read"| RENDER
    SYNC -->|"aligned HSYNC + VSYNC"| VGA["VGA output"]
    RENDER -->|"RGB"| VGA
    BANK -->|"bank-adopted pulse"| CDC["event_cdc"]
    CDC --> TRIG
```

### Signal sequence

1. The FPGA continuously drives the ADC conversion clock at 27 MHz.
2. `timebase_divider` produces a one-cycle `sample_tick` at the selected
   decimation rate; it does not stop or divide the ADC conversion clock.
3. `adc_interface` registers an ADC code when `sample_tick` is asserted.
4. `trigger_capture` first observes a sample below code 124, then accepts a
   rising crossing at or above 128, or captures anyway after 0.1 s.
5. The crossing sample is written at address zero, followed by 639 samples.
6. The completed bank is published, held stable, and announced by toggling
   `frame_ready_toggle` one acquisition clock later.
7. The pixel domain adopts the bank at the final blank pixel of the frame, so
   the first visible-column read already uses the new bank.
8. The adoption acknowledgement crosses back to the acquisition domain, which
   then arms the next capture in the other bank.

This ownership protocol prevents a trace from changing halfway through a
video frame. The inferred memory and CDC structure still require synthesis and
timing-report inspection.

## 3. Analog and electrical design

An FPGA GPIO is not an analog input. The complete path ahead of the ADC must be
designed for the selected source, ADC module, bandwidth, and supply rails.

```text
input connector
      |
      +-- current limiting / protection
      |
      +-- AC or DC coupling
      |
      +-- attenuation and/or gain
      |
      +-- buffer and ADC-compatible bias
      |
      +-- anti-alias network
      |
      +-- ADC analog input
```

### 3.1 Select and document the ADC module

Before buying or wiring parts, record:

- ADC chip and module manufacturer
- Module PCB revision and full schematic
- AVDD, DRVDD, reference, standby, and ground configuration
- Input topology, common-mode voltage, and full-scale span
- Digital-output voltage and whether it is safe for the FPGA I/O bank
- Clock polarity, pipeline latency, and clock-to-output timing
- Output bit order and any overrange indication

An AD9280 data sheet describes the bare converter, not every inexpensive module
sold under its name. Module-level buffers, transformers, references, regulators,
and connector labels can change the valid input and power connections.

### 3.2 Calculate attenuation and bias

For a simple resistive attenuator, the ideal low-frequency ratio is:

```text
A = Rbottom / (Rtop + Rbottom)
```

For a buffered, biased signal path, write the transfer equation before choosing
components:

```text
Vadc = Vbias + G * A * Vin
```

Then prove for every allowed input that:

```text
Vadc_min_allowed <= Vadc <= Vadc_max_allowed
```

Use the ADC's configured operating span, not its absolute-maximum ratings, for
normal operation. Include resistor tolerance, amplifier offset, gain error,
output swing, common-mode range, supply tolerance, reference error, source
impedance, and startup/power-off conditions.

Do not claim a maximum external input voltage until the final schematic has a
fault analysis covering resistor voltage and power ratings, clamp current,
amplifier/ADC absolute maximums, PCB spacing, connector rating, and ground
faults. Clamp diodes protect components only within a calculated current range;
they do not provide isolation or protect a person.

### 3.3 AC coupling

AC coupling blocks steady-state DC only under its rated conditions. It does not
make a high-DC or high-energy source safe. The coupling high-pass corner is:

```text
f_high_pass = 1 / (2 * pi * Req * Ccoupling)
```

`Req` is the actual resistance seen by the capacitor, including bias and source
networks. Choose capacitance, dielectric, voltage rating, leakage, polarity,
and settling behavior from the intended low-frequency limit. A fixed `0.1 uF`
value is not universally correct.

### 3.4 Buffer and level shift

Choose an amplifier only after checking:

- gain-bandwidth and required closed-loop gain
- input common-mode range and output swing on the real rails
- settling time and slew rate at the largest allowed signal
- stability with the ADC's switched-capacitor input and any capacitive load
- input bias current, voltage/current noise, and distortion
- output current and recovery from clamps or overload

TL081- and MCP6002-class parts are not drop-in solutions for a multi-megahertz,
single-supply ADC front end. OPA350 is also only an example family; a complete
design must confirm all operating conditions.

### 3.5 Anti-alias filtering

A sampled system aliases content above half the **stored** sample rate into the
displayed band. Decimation without a corresponding digital or analog filter
can therefore alias even when the ADC conversion clock remains 27 MHz.

A single RC pole may be useful for initial low-frequency testing, but it is not
automatically an adequate anti-alias filter. State the desired passband,
stopband, attenuation, source/load impedance, and decimation modes, then
simulate and measure the chosen network.

### 3.6 ADC digital interface

- Keep clock and D0-D7 short and referenced to a continuous ground plane.
- Do not rely on a solderless breadboard to prove 27–32 MSPS integrity.
- Confirm D0/D7 order and offset-binary versus two's-complement coding.
- Check FPGA setup/hold against ADC clock-to-output delay and PCB skew.
- Add timing constraints from measured/documented interface timing.
- Use a level translator if the ADC output voltage is incompatible with the
  chosen FPGA bank; never rely on input protection diodes as translation.

### 3.7 VGA electrical interface

The monitor's color inputs are nominally 75-ohm terminated and expect about
0.7 V at full scale. Calculate a separate series resistor for red, green, and
blue using the FPGA bank voltage, driver resistance, current limit, and load.
Approximately 270–330 ohms is only a starting range for an idealized 3.3 V
source; verify actual levels.

HSYNC and VSYNC are digital signals. Verify connector orientation, grounds,
signal assignments, and any desired damping resistors. Never assume a front
view and solder-side view of a DE-15 connector have the same pin order.

## 4. Clock, reset, memory, and CDC design

### 4.1 Clock domains

| Domain | Nominal clock | Responsibilities |
| --- | ---: | --- |
| Acquisition | 27 MHz | ADC clock, controls, decimation, sample register, trigger, writes |
| Pixel | 25.2 MHz | VGA counters, buffer reads, trace rasterization |

Generate the pixel clock with a Gowin rPLL configured for 27 MHz input and
25.2 MHz output. A toggle flip-flop can divide by two; it cannot synthesize the
required non-integer 27-to-25.2 MHz ratio. Do not gate either clock with normal
RTL logic.

The repository intentionally does not contain a guessed generated PLL file.
Generate `Gowin_rPLL` in the installed Gowin EDA version and confirm that its
`clkin`, `clkout`, and `lock` ports match [rtl/top.v](rtl/top.v).

### 4.2 Reset behavior

The external button asserts reset asynchronously. Loss of PLL lock also asserts
the shared system reset, so acquisition ownership, the pixel display state, and
the handshake return to the same reset epoch. [rtl/reset_sync.v](rtl/reset_sync.v)
then releases reset synchronously in each domain after the button is released
and the PLL reports lock.

Required rules:

- Every domain gets its own reset synchronizer.
- State machines, ownership bits, and event toggles start from compatible
  states.
- PLL loss resets both cooperating domains rather than only the pixel side.
- Test reset and PLL loss during idle, capture, hold, and frame boundaries;
  require a clean new capture after relock.

### 4.3 Ping-pong memory

[rtl/sample_buffer.v](rtl/sample_buffer.v) describes two logical 1024 x 8
banks as one 2048 x 8 memory. Acquisition writes one bank while the renderer
reads the published bank through an independent, registered clocked port.

The renderer consumes only addresses 0–639 in the base design; the remaining
locations are reserved by the physical memory shape and are not extra capture
history. A synchronous read means data for address `n` arrives one read-clock
cycle later. Coordinate and video-enable pipelines must match that latency.

The behavioral RTL is intended to infer Gowin BSRAM, but simulation cannot
prove that mapping. After synthesis, inspect the technology report:

- the report shows memory mapped to Gowin BSRAM rather than thousands of flip-flops
- read and write clocks/ports use a supported configuration
- no write occurs to the displayed bank
- read-during-write behavior is irrelevant by ownership, not by assumption

### 4.4 Clock-domain crossing

The memory carries the sample payload. Control crosses separately:

1. Acquisition stores `published_bank`, waits one source clock for it to
   settle, and toggles `frame_ready_toggle`.
2. Pixel-domain registers synchronize both the ready toggle and its bundled,
   stable one-bit bank value.
3. `display_bank_controller` adopts a new bank only at `frame_end`, the final
   blank pixel before the next frame, and asserts `display_valid` after the
   first complete record.
4. `event_cdc` converts the one-cycle `bank_adopted` pulse into a toggle,
   synchronizes it, and reconstructs exactly one `frame_ack` pulse in the
   acquisition domain.

![Capture-to-display bank handshake](docs/images/cdc-bank-handshake.svg)

A two-flop synchronizer is suitable for a stable single-bit level, not an
arbitrary multi-bit sample bus. The ready toggle supplies the event; the bank
bit is bundled data that remains stable until acknowledgement. If the design
later adds a trigger address, settings bus, or measurement snapshot, use a
stable-payload handshake or RAM; do not synchronize each bit independently.
RTL simulation checks the protocol, but cannot model analog metastability or
replace CDC constraints and timing analysis.

## 5. RTL module guide

The checked-in source is authoritative. Do not replace these files with
generic modules written for Xilinx boards.

| File | Clock | Responsibility | Current status |
| --- | --- | --- | --- |
| [rtl/reset_sync.v](rtl/reset_sync.v) | Each domain | Async assertion, synchronous reset release | Included |
| [rtl/debounce.v](rtl/debounce.v) | 27 MHz | Synchronize/debounce timebase button | Included |
| [rtl/timebase_divider.v](rtl/timebase_divider.v) | 27 MHz | Stored-sample enable; deferred changes during capture | Included |
| [rtl/adc_interface.v](rtl/adc_interface.v) | 27 MHz | Register selected ADC words | Included; board timing unverified |
| [rtl/trigger_capture.v](rtl/trigger_capture.v) | 27 MHz | Arm, rising trigger, bounded writes, bank publication | Included; boundary tests exist |
| [rtl/sample_buffer.v](rtl/sample_buffer.v) | Both | Two-bank dual-clock sample memory | Included; inference unverified |
| [rtl/event_cdc.v](rtl/event_cdc.v) | Both | Display-bank adoption acknowledgement | Included |
| [rtl/display_bank_controller.v](rtl/display_bank_controller.v) | 25.2 MHz | Ready/bank synchronization and boundary-safe adoption | Included |
| [rtl/vga_controller.v](rtl/vga_controller.v) | 25.2 MHz | 800 x 525 raster, frame boundary, and raw sync | Included |
| [rtl/waveform_renderer.v](rtl/waveform_renderer.v) | 25.2 MHz | Grid, center line, connected trace, validity gating | Included |
| [rtl/vga_sync_pipeline.v](rtl/vga_sync_pipeline.v) | 25.2 MHz | Align HSYNC/VSYNC with two-cycle RGB path | Included |
| [rtl/vga_test_pattern.v](rtl/vga_test_pattern.v) | Combinational | ADC-independent bars, grid, and geometry patterns | Included |
| [rtl/vga_bringup_top.v](rtl/vga_bringup_top.v) | 25.2 MHz | Minimal PLL/VGA hardware bring-up top | Included; generated PLL required |
| [rtl/top.v](rtl/top.v) | Both | PLL, reset, controls, ownership, and integration | Included; generated PLL required |

### 5.1 `timebase_divider`

The ADC always converts at 27 MHz. Only stored samples are decimated:

| Setting | Decimation | Stored-sample rate | Nominal acquisition time `640/Fs` |
| ---: | ---: | ---: | ---: |
| 0 | 1 | 27.000 MHz | 23.70 us |
| 1 | 4 | 6.750 MHz | 94.81 us |
| 2 | 16 | 1.6875 MHz | 379.26 us |
| 3 | 64 | 421.875 kHz | 1.517 ms |
| 4 | 256 | 105.469 kHz | 6.068 ms |

These are nominal digital intervals, not calibrated seconds/div values. The
time from the first sample to the last is `639/Fs`; `640/Fs` is the acquisition
time including all sample intervals. A timebase-button change during an active
capture is queued and applied after the capture is acknowledged, so one record
never mixes two decimation rates. An immediate change while waiting for a
trigger pulses `setting_changed`; `trigger_capture` discards any code already
in the ADC register pipeline and arms again at the new cadence. The analog
bandwidth and aliasing behavior do not automatically follow the selected
stored-sample rate.

### 5.2 `trigger_capture`

The base state sequence is:

```mermaid
stateDiagram-v2
    [*] --> Arm
    Arm --> Wait: valid sample below level minus 4
    Arm --> Capture: auto timeout
    Wait --> Capture: rising crossing or auto timeout
    Capture --> Hold: final sample written
    Hold --> Arm: displayed bank acknowledged
```

Important conventions:

- `trigger_level` is set by the `TRIGGER_LEVEL` parameter of `top` (default 128).
- A crossing is `previous_sample < level` and `sample >= level`.
- The crossing sample occupies address zero.
- `SAMPLE_COUNT=640`; addresses 0–639 must be written exactly once.
- No writes are allowed in `Hold`.
- `published_bank` changes only when the complete record exists.
- `frame_ready_toggle` announces that complete record after the bundled bank
  value has been stable for one acquisition clock.
- The next write bank is the opposite of the last published bank.

The base controller has a 4-code hysteresis (a new trigger arms only after a
sample below code 124) and an auto trigger that captures after 0.1 s without a
rising crossing. It has no pre-trigger history, falling-edge selection, or
single-shot input. Those belong to the advanced
roadmap and must not be claimed as implemented.

### 5.3 `vga_controller`

The timing totals are:

| Parameter | Horizontal | Vertical |
| --- | ---: | ---: |
| Visible | 640 | 480 |
| Front porch | 16 | 10 |
| Sync | 96 | 2 |
| Back porch | 48 | 33 |
| Total | 800 | 525 |

At 25.2 MHz this is exactly 60.000 Hz from the nominal digital clocks and totals.
HSYNC and VSYNC are active-low. Test every interval, `frame_start`, and
`frame_end` before relying on monitor tolerance.

### 5.4 `waveform_renderer`

The renderer requests buffer address `pixel_x`, delays pixel coordinates and
display enable for the registered memory response, and connects adjacent
sample heights with a vertical segment. RGB has two pixel clocks of total
latency relative to the raw raster, so `vga_sync_pipeline` delays HSYNC and
VSYNC by the same amount. The trace is suppressed until `display_valid` proves
that a complete capture has been adopted; the deterministic grid remains
visible during startup. Its current one-bit colors are:

- green trace
- blue grid
- yellow center reference
- black background and blanking

Mapping uses integer arithmetic from ADC code 0–255 to approximately y=432–50.
When changing the mapping, explicitly extend operands and use signed arithmetic
where appropriate. Expressions such as `sample_data - 8'd128` can underflow in
unsigned Verilog, and `center_y - signed_delta` needs enough width for both
ends of the range.

## 6. Tang Nano constraints

Use the Gowin `.cst` template at
[constraints/tangnano9k.cst.example](constraints/tangnano9k.cst.example).
Use the timing template at
[constraints/tangnano9k.sdc.example](constraints/tangnano9k.sdc.example) for
the known 27 MHz input constraint and explicit PLL/ADC/CDC review items.
Do not add Basys 3 `.xdc` constraints; those package pins
belong to a different board and vendor.

The template includes only onboard assignments already tied to an official
Sipeed example:

| Function | FPGA package pin |
| --- | ---: |
| 27 MHz clock | 52 |
| One active-low button/reset | 4 |
| Six active-low LEDs | 10, 11, 13, 14, 15, 16 |

Every external ADC, VGA, and second-button pin remains a `TODO`. Resolve it
from the exact Tang Nano PCB revision and a written wiring worksheet.

### Constraint procedure

1. Copy the template to a working `constraints/tangnano9k.cst`.
2. Record both FPGA package pin and physical header position for every signal.
3. Check bank voltage, special functions, onboard flash/HDMI/JTAG sharing, and
   the external module's logic voltage.
4. Add timing constraints for the 27 MHz input and generated 25.2 MHz clock.
5. Once ADC timing is known, constrain its input relationship to `adc_clk`.
6. Build and reject any result with unconstrained top-level ports or unexpected
   clock warnings.
7. Compare the final pin report with the worksheet before applying power.

Never use placeholder pin tokens in an active Gowin project, and never let an
AI assistant invent physical pin assignments.

## 7. Simulation workflow

### 7.1 Automated test suite

Install Icarus Verilog and run:

```sh
make test
```

The aggregate runs 18 self-checking benches:

| Testbench | Principal checks |
| --- | --- |
| `tb_reset_sync.v` | Asynchronous assertion and synchronous release |
| `tb_debounce.v` | Stable-level filtering and one-cycle press pulse |
| `tb_adc_interface.v` | Sample-valid gating and registered ADC code |
| `tb_timebase_divider.v` | All five intervals, wrap, reset, deferred change, change pulse |
| `tb_trigger_capture.v` | Trigger, pipeline rearm, exact writes, hold, ready/ack, banks |
| `tb_trigger_capture_auto.v` | Capture of a flat signal after the auto timeout |
| `tb_trigger_capture_hysteresis.v` | Noise rejection around the trigger level |
| `tb_vga_sine_top.v` | Stored sine wave drawn across all 640 columns |
| `tb_trigger_capture_bounds.v` | Counts 1, 2, 640, and 1024; gaps and threshold edges |
| `tb_sample_buffer.v` | Bank isolation and registered dual-clock reads |
| `tb_event_cdc.v` | Toggle event transfer without duplication |
| `tb_display_bank_controller.v` | Bundled ready/bank adoption, validity, and reset epoch |
| `tb_vga_controller.v` | Complete raster, porches, sync polarity, and boundary pulses |
| `tb_waveform_renderer.v` | Two-cycle latency, colors, blanking, validity, connected trace |
| `tb_vga_sync_pipeline.v` | Exact two-clock HSYNC/VSYNC alignment |
| `tb_vga_test_pattern.v` | Deterministic bars, grid, border, and blanking |
| `tb_vga_bringup_top.v` | PLL/reset integration, RGB blanking, bars, and recovery |
| `tb_top.v` | Capture-to-display integration, bank safety, PLL loss and recovery |

Every bench has a watchdog and exits nonzero on a failed assertion. The
aggregate expected final line is:

```text
ALL TESTS PASSED
```

The trigger simulation produces `build/sim/trigger_capture.vcd` for optional
GTKWave inspection. GitHub Actions runs `make -k test` on pushes and pull
requests; keep-going mode reports any later failing bench too. Successful runs
also upload the raw VCD, simulator version, checksums, and rendered images.

Generate those documentation artifacts locally with:

```sh
make simulation-artifacts
```

![Trigger and capture simulation waveform](docs/images/trigger-capture-simulation.svg)

The waveform is generated from the real passing VCD rather than recreated by
hand. A machine without Icarus Verilog cannot claim a local runtime pass; use
the live GitHub Actions run and its manifest as the remote execution evidence.

Passing RTL simulation is a functional gate only. It does not prove analog CDC
metastability margins, FPGA timing closure, BSRAM inference, PLL implementation,
ADC source-synchronous timing, electrical safety, or calibrated hardware.

### 7.2 Synthetic ADC waveform

For simulation, use either [scripts/gen_sine_rom.py](scripts/gen_sine_rom.py)
or a correctly declared lookup-table array:

```verilog
reg [7:0] sine_lut [0:63];
reg [5:0] sine_index;
```

A declaration such as `reg [7:0] lut_sine;` creates one byte, not 64 bytes;
assignments such as `lut_sine[63] = 128` are invalid. A self-checking test must
also have assertions, a watchdog, a nonzero exit on failure, and a final pass
message. Merely running a sine wave for an unspecified time does not verify the
design.

## 8. Step-by-step hardware bring-up

Do not skip gates. Record the repository commit, board/module revisions,
instruments, settings, reports, and photos for every pass.

### Gate 0 — Freeze the hardware definition

Before connecting anything:

1. Record the exact Tang Nano 9K PCB revision.
2. Select one ADC module and obtain its schematic.
3. Fill the worksheet in [docs/wiring.md](docs/wiring.md).
4. Draw the complete analog, power, reference, and protection schematic.
5. Calculate worst-case rail currents and confirm the intended supply can
   provide them without excessive noise or heating.
6. Define a safe initial source: current-limited, low voltage, and known ground.
7. Have a second person or independent review verify the pin map and power
   connections.

Pass evidence: completed worksheet and schematics with no unresolved power,
reference, input-range, DRVDD, or FPGA-bank questions.

### Gate 1 — Simulate the digital baseline

Run:

```sh
make test
```

Inspect the VCD if the test does not end with the expected pass line. Do not
proceed by removing assertions or weakening sample-count checks.

Pass evidence: command, simulator version, output log, and passing commit.

### Gate 2 — Prove the FPGA toolchain

Create a separate minimal LED-blink project for the exact device
`GW1NR-LV9QN88PC6/I5`. Build, program, power-cycle, and repeat.

This isolates:

- device and package selection
- USB/JTAG drivers and programmer
- board power and cable
- clock/reset pin interpretation
- bitstream generation and loading

Pass evidence: reproducible blink, project/tool versions, and a photo or short
video.

### Gate 3 — Generate and validate the pixel PLL

In Gowin EDA's IP generator:

1. Select the rPLL supported by the exact device.
2. Configure 27 MHz input and 25.2 MHz output.
3. Name the module `Gowin_rPLL` or update `rtl/top.v` deliberately.
4. Verify port names and reset/lock behavior.
5. Add generated clocks to the timing constraints.
6. Build a minimal design that exposes a divided diagnostic signal or stable
   video timing; never probe a high-speed FPGA clock directly with an LED.

Pass evidence: PLL configuration, achieved frequency, lock behavior, and
timing report.

### Gate 4 — Bring up VGA without the ADC

Build [rtl/vga_bringup_top.v](rtl/vga_bringup_top.v), which is independent of
the ADC and sample memory. Select its compile-time `PATTERN_MODE` and verify:

1. vertical color bars
2. grid and center reference
3. border and one diagonal
4. full-screen white for level and resistor checks

![RTL-simulated VGA test patterns](docs/images/vga-test-patterns.png)

The quadrants correspond to modes 0, 1, 2, and 3 in reading order. This is
simulated RTL output, not hardware evidence; the gate still requires a monitor
photo and mode report from the physical board.

Then generate the fake waveform source:

```sh
python3 scripts/gen_sine_rom.py
```

After those patterns pass, build [rtl/vga_sine_top.v](rtl/vga_sine_top.v),
which connects the generated ROM to the renderer.
The generated `rtl/sine_rom.v` is intentionally ignored because it is a build
artifact; reproduce it from the script.

Check:

- the monitor reports a stable 640 x 480 mode
- sync never drops or rolls
- active video is exactly 640 by 480
- RGB is black during blanking
- the grid and trace remain aligned at the left and right edges
- the registered ROM/BRAM read latency is matched by delayed coordinates

Pass evidence: photo, monitor mode report, PLL/timing report, and test build
commit.

### Gate 5 — Validate ADC power and analog idle behavior

Keep the ADC digital bus disconnected from the FPGA initially.

1. Use a current-limited supply and set a conservative current limit.
2. Power the ADC module with no analog source attached.
3. Measure AVDD, DRVDD, reference pins, input common mode, and ground offsets.
4. Confirm that no rail or digital output can exceed the FPGA bank rating.
5. Apply safe DC points through the designed front end, beginning near the
   midpoint.
6. Confirm monotonic output codes and no unexplained clipping.
7. Observe the conversion clock and digital outputs with appropriate probes.

Pass evidence: measured voltages/current, code table for several safe DC input
points, ADC configuration, and instrument details.

### Gate 6 — Connect and time the ADC bus

With power off, connect clock, D0-D7, and ground according to the reviewed
worksheet. Keep paths short. After powering:

1. confirm the 27 MHz clock reaches the ADC with acceptable amplitude and duty
   cycle
2. verify bit order with several known DC codes
3. look for stuck, swapped, or unstable bits
4. review clock-to-output and FPGA input timing
5. add input timing constraints and rerun place-and-route
6. confirm no bank-voltage or unconstrained-port warnings

Do not call random-looking data a digital-filter problem until power,
reference, grounding, bit order, clock integrity, and timing are checked.

Pass evidence: stable raw codes, updated timing constraints, pin report, and
passing timing analysis.

### Gate 7 — Integrate live capture and trigger

Start with a low-frequency, low-amplitude sine or square wave fully inside the
validated ADC span.

1. Confirm that changing input amplitude changes trace height monotonically.
2. Confirm that changing offset moves the expected ADC midpoint.
3. Verify the trace at each decimation setting.
4. Adjust the source so it crosses code 128 in the rising direction.
5. Confirm that the captured trace becomes stationary.
6. Verify that capture alternates banks without visible tearing.
7. Confirm that a signal which never crosses the threshold is still shown,
   through auto trigger, after about 0.1 s.

Pass evidence: source settings, displayed trace photo/video, sample-rate mode,
and the exact bitstream commit.

### Gate 8 — Repeatability and release record

Power-cycle the system and repeat the complete build/program/test procedure
from a clean checkout. Commit `docs/validation.md` containing:

- board and module revisions
- completed pin and wiring table
- tool and generated-IP versions
- synthesis, utilization, BSRAM inference, place-and-route, and timing summary
- measured supplies, ADC span, idle code, and code-versus-input data
- source settings and instruments
- screenshots/photos
- known limitations and failed tests

Pass evidence: another person can reproduce the result without undocumented
steps.

## 9. Calibration and characterization

Calibration turns ADC codes into project-specific measurements. It does not
make the device isolated or safety rated.

### 9.1 DC gain and offset

Apply several accurately measured safe DC inputs across the intended range.
Fit a line:

```text
Vin = gain_per_code * ADC_code + input_offset
```

For multiple attenuation settings, calibrate each setting separately. Record
residual error, temperature, supply conditions, source impedance, and the range
over which the fit is valid. Do not display volts until these constants exist.

### 9.2 Timebase

The nominal stored-sample interval is:

```text
Tstored = decimation / Fadc
```

Measure the real 27 MHz clock or compare a known stable input over many periods.
Document clock error and whether the display uses `N/Fs` record duration or
`(N-1)/Fs` from first sample to last sample.

### 9.3 Noise

With a defined safe input termination, collect multiple records and report:

- mean code
- peak-to-peak codes
- RMS/standard deviation
- visible spurs or periodic interference
- test bandwidth and timebase

Do not publish a noise number without the termination and bandwidth.

### 9.4 Bandwidth and aliasing

Use a calibrated source whose amplitude is verified at the measurement plane.
Sweep frequency while keeping the input within the linear range. Record
amplitude relative to the low-frequency result and report the measured -3 dB
point. Repeat where relevant for attenuation/coupling modes.

Also test tones above half the stored-sample rate at each decimation setting to
document aliases. The ADC's data-sheet analog bandwidth is not the bandwidth of
the complete front end, board, wiring, and renderer.

### 9.5 Trigger behavior

For the base fixed trigger, record:

- input frequency and waveform
- amplitude, offset, noise, and slew near code 128
- timebase setting
- horizontal jitter in samples/pixels
- behavior when the threshold is never crossed

Falling-edge, holdoff, and pre-trigger tests belong to
the advanced implementation after those features exist.

## 10. Troubleshooting

| Symptom | Check first |
| --- | --- |
| Gowin cannot find `Gowin_rPLL` | Generate the IP, add it to the project, verify module/port names |
| Monitor reports no signal | PLL lock, 25.2 MHz clock, HSYNC/VSYNC pins and grounds, polarity |
| Image rolls or tears | Raster totals, sync intervals, pixel-clock frequency, bank adoption |
| Colors are missing/dim | Connector orientation, one resistor per RGB channel, FPGA drive/load voltage |
| Grid is shifted from waveform | Synchronous RAM latency and coordinate/display-enable pipeline |
| Trace is clipped or inverted | ADC coding, D0/D7 order, input bias/span, renderer arithmetic |
| Flat code 0 or 255 | ADC supplies/reference, input outside span, missing ground, bus order |
| Random or sparkling trace | ADC clock integrity, setup/hold, breadboard wiring, rail noise, grounding |
| Trace scrolls | Signal does not cross code 128 correctly, trigger sequence, source stability |
| Capture freezes permanently | Ready toggle, stable bank, `frame_end`, adoption pulse, shared reset epoch, acknowledgement |
| Memory consumes many registers | Unsupported inference template or memory mode; inspect Gowin synthesis report |
| Timebase button skips | Debounce/reset/pin assignment and active-low wiring |

When debugging, change one variable at a time and record the observation. Do not
alter pin assignments, power wiring, and RTL simultaneously.

## 11. Known limitations

The base repository currently has these limitations:

- no completed external ADC/VGA pin constraints
- no checked-in generated PLL source
- no physical hardware validation
- one 8-bit channel only
- rising trigger only; level set at build time (`TRIGGER_LEVEL`, default 128)
- no pre-trigger samples
- 640 displayed/captured samples
- no calibrated volts/div or seconds/div
- no anti-alias filter tied automatically to decimation
- one-bit RGB output
- 18 self-checking benches are included, but must be executed with Icarus or CI
- RTL simulation does not prove physical CDC, timing closure, or BSRAM mapping
- no UART export, FFT, measurements, cursors, encoder UI, XY mode, or DVI output
- no isolation or certified input protection

Do not remove these caveats from the README until committed evidence closes the
corresponding gap.

For the next stages, use [ADVANCED_UPGRADE.md](ADVANCED_UPGRADE.md). It defines
module contracts and verification gates for deep memory, pre-trigger capture,
measurements, FFT, UART, two-channel/XY operation, UI controls, and optional
DVI-compatible output.

## 12. Definition of done

- [ ] All 18 benches pass with `make test` from a clean checkout
- [ ] Reset and PLL-loss recovery pass during capture and hold
- [ ] LED/toolchain and PLL gates are documented
- [ ] Monitor locks to a verified 640 x 480 test pattern
- [ ] Generated sine waveform aligns with the grid
- [ ] Exact ADC module, supplies, reference, input span, and coding are recorded
- [ ] External pin constraints match the reviewed wiring worksheet
- [ ] No active constraint `TODO`s, unconstrained clocks, or unconstrained ports remain
- [ ] ADC bus timing is constrained and timing analysis passes
- [ ] Gowin reports the intended BSRAM implementation
- [ ] Safe DC inputs produce monotonic codes
- [ ] A safe periodic waveform appears stationary after triggering
- [ ] All five timebase settings are tested
- [ ] Calibration and bandwidth/noise characterization are committed
- [ ] A tagged clean checkout reproduces the demonstrated bitstream
- [ ] README project status and limitations match the evidence

Until every hardware-dependent item is supported by measurements and reports,
describe the project as a design-stage learning instrument—not as a finished
oscilloscope.
