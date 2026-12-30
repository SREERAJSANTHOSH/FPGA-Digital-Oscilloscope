# FPGA Digital Oscilloscope

[![HDL simulation](https://github.com/SREERAJSANTHOSH/FPGA-Digital-Oscilloscope/actions/workflows/hdl.yml/badge.svg)](https://github.com/SREERAJSANTHOSH/FPGA-Digital-Oscilloscope/actions/workflows/hdl.yml)

A design-stage, single-channel digital oscilloscope for the Sipeed Tang Nano
9K. The FPGA continuously clocks an 8-bit AD9280-class ADC, performs
rising-edge-triggered acquisition, stores complete traces in ping-pong
dual-clock memory intended to infer Gowin BSRAM, and renders them as a
640 x 480 VGA display.

> [!WARNING]
> This repository is a hardware-development starter package, not a finished or
> calibrated instrument. The RTL has not yet been tested on physical hardware.
> External GPIO assignments are deliberately left unfilled; verify the exact
> Tang Nano 9K and ADC-module schematics before applying power.

![FPGA digital oscilloscope system overview](docs/images/system-overview.svg)

Green blocks are implemented and RTL-tested. Amber blocks are intentionally
conceptual until the exact ADC module, analog design, constraints, and board
wiring are selected and verified.

## Project status

| Area | Status |
| --- | --- |
| Architecture and module interfaces | Corrected baseline documented |
| Core acquisition/display RTL | Hardened design-stage implementation included |
| Functional RTL simulation | 18/18 self-checking benches pass in GitHub Actions; VCD, SVG, PNG, tool version, and checksums are generated on every successful run |
| Gowin synthesis, BSRAM inference, and timing | Not yet run |
| Tang Nano pin assignments | Must be completed from the board schematic |
| PLL IP | Must be generated in Gowin EDA |
| Hardware bring-up | Not started |
| Calibration and bandwidth characterization | Not started |

## Intended features

- 8-bit, single-channel acquisition with a continuously clocked ADC
- Rising-edge trigger (level set at build time, default mid-scale) with
  hysteresis, and auto trigger after 0.1 s without a rising edge
- Five capture decimation settings: 1, 4, 16, 64, and 256
- 640 samples per trace
- Explicit ready/acknowledge handshake and 2 x 1024 x 8 ping-pong memory;
  each completed trace uses addresses 0–639
- 640 x 480 at nominally exact 60.000 Hz VGA output
- Green trace, blue grid, and yellow center reference
- Reset, timebase button, trigger status, and timebase LEDs
- 18 Icarus Verilog testbenches, simulator-derived documentation images, and a GitHub Actions evidence artifact

At a 27 MHz acquisition clock, the selectable stored-sample rates are
27 MHz, 6.75 MHz, 1.6875 MHz, 421.875 kHz, and 105.469 kHz. These are
decimated capture rates; the ADC itself remains continuously clocked.

## Architecture

```mermaid
flowchart LR
    IN["Analog input"] --> AFE["Input conditioning\n(module-specific bias and protection)"]
    AFE --> ADC["8-bit ADC\nAD9280-class module"]

    subgraph FPGA["Tang Nano 9K FPGA"]
        IF["ADC interface"] --> TRIG["Trigger and capture FSM"]
        TRIG --> BUF["Ping-pong dual-clock memory\n2 x 1024 x 8; 640 used"]
        BUF --> REN["Waveform renderer"]
        TIM["VGA timing\n640 x 480"] --> REN
        TIM --> SYNC["Sync pipeline"]
    end

    ADC --> IF
    REN --> DAC["RGB series resistors"]
    DAC --> MON["VGA monitor"]
    SYNC -->|"HSYNC + VSYNC"| MON
```

The acquisition side runs from the board's 27 MHz clock. A Gowin rPLL
generates a 25.2 MHz pixel clock. Sample data crosses through the dual-clock
memory; an explicit ready-toggle/bank/acknowledge protocol adopts a complete
bank at the final blank pixel. PLL loss resets both cooperating domains. See
[the architecture notes](docs/architecture.md) for the full timing design.

## Repository layout

```text
.
├── FPGA_Digital_Oscilloscope_Implementation_Guide.md
│                         Base implementation and hardware bring-up guide
├── ADVANCED_UPGRADE.md  Phased two-channel/FFT/UART/UI upgrade guide
├── rtl/                 Synthesizable Verilog modules
├── sim/                 Icarus Verilog testbenches
├── constraints/         Safe-to-edit Tang Nano constraint template
├── scripts/             Sine-ROM generator for display bring-up
├── hardware/            Bill of materials
├── docs/                Architecture, wiring, build, and verification guides
│   └── images/          Generated diagrams and simulator-derived evidence
└── .github/workflows/   Automated simulation
```

## Hardware

- Sipeed Tang Nano 9K (`GW1NR-LV9QN88PC6/I5`)
- An 8-bit parallel ADC module, initially planned around the AD9280
- VGA connector and three RGB series resistors
- A module-appropriate analog input network with protection
- Breadboard/prototype PCB, short jumpers, decoupling, and a common ground
- A current-limited test source or audio tone source

Read the [bill of materials](hardware/BOM.md) and [wiring guide](docs/wiring.md)
before buying or connecting parts. Do not assume that every board sold as an
"AD9280 module" has the same supply, reference, input range, or pinout.

## Quick start

### 1. Simulate the capture logic

Install Icarus Verilog, then run:

```sh
make test
```

The aggregate runs 18 self-checking benches for reset, debounce, ADC sampling,
timebase, trigger boundaries, dual-clock memory, CDC, bank ownership, VGA,
renderer/sync alignment, test patterns/bring-up top, and full top-level
PLL-loss recovery. The trigger test writes `build/sim/trigger_capture.vcd` for
GTKWave. CI runs the same aggregate with keep-going enabled so one failure does
not hide later test results.

Generate the same committed visual evidence locally with:

```sh
make simulation-artifacts
```

![Trigger and capture simulation waveform](docs/images/trigger-capture-simulation.svg)

This is a real VCD rendering produced only after `tb_trigger_capture` passes;
it is not a hand-drawn timing illustration. Successful Actions runs also retain
the raw VCD, simulator version, image files, and SHA-256 manifest as a
downloadable `simulation-evidence` artifact.

### 2. Generate the display-test ROM

```sh
python3 scripts/gen_sine_rom.py
```

This creates `rtl/sine_rom.v`, which can temporarily replace the live sample
buffer while bringing up VGA.

### 3. Prepare the FPGA project

1. Create a Gowin EDA project for `GW1NR-LV9QN88PC6/I5`.
2. For ADC-independent VGA bring-up, add the required files from `rtl/` and set
   `vga_bringup_top` as top. Use `top` only after the display path works.
3. Generate an rPLL named `Gowin_rPLL`: 27 MHz input, 25.2 MHz output.
4. Copy `constraints/tangnano9k.cst.example` to a working `.cst` file.
5. Add `constraints/tangnano9k.sdc.example`, then confirm the generated PLL
   clock and replace every ADC-timing `TODO` with measured/documented values.
6. Resolve every `TODO` GPIO from the official schematic and your wiring.
7. Synthesize, place-and-route, review timing and pin reports, then program.

The complete sequence is in [Build and flash](docs/build-and-flash.md).

## Bring-up order

1. Flash an LED blink design and confirm the toolchain.
2. Generate the PLL and display a stable VGA test pattern.
3. Render the generated sine ROM.
4. Validate ADC power, reference, input bias, and logic levels on the bench.
5. Connect the ADC bus and inspect raw samples.
6. Enable trigger/capture and verify a stable trace.
7. Record screenshots, characterize the input range, and update the status.

See the [visual-evidence guide](docs/visual-evidence.md),
[roadmap](docs/roadmap.md), and [verification plan](docs/verification.md) for
the provenance of each image and measurable completion criteria.

## Implementation guide

Follow the
[FPGA Digital Oscilloscope Implementation Guide](FPGA_Digital_Oscilloscope_Implementation_Guide.md)
for the Tang Nano 9K-specific architecture, analog and electrical design
boundaries, RTL module map, constraints process, simulation workflow,
step-by-step hardware bring-up, calibration, and troubleshooting.

## Advanced upgrade roadmap

After completing and documenting the basic hardware bring-up, follow
[ADVANCED_UPGRADE.md](ADVANCED_UPGRADE.md) for the phased path to deep
pre-trigger memory, measurements and cursors, a fixed-point FFT, UART export,
two-channel/XY operation, a rotary-encoder UI, and optional DVI-compatible
video. Each phase includes module contracts, AI prompts, verification gates,
resource estimates, and hardware-safety limits.

## Important limitations

- This is not an isolated input and must not be connected to mains-referenced
  or otherwise hazardous circuits.
- There is no calibrated volts/div or seconds/div scale yet.
- A breadboard is unsuitable for validating the ADC's full rated bandwidth.
- The supplied RTL targets learning and bring-up, not a certified instrument.
- The generated PLL source and final external pin constraints are board/project
  artifacts and are not included.
- RTL simulation cannot prove metastability safety, analog performance,
  physical timing closure, or actual BSRAM inference; inspect Gowin reports and
  validate hardware before changing project status.

## References

- [Sipeed Tang Nano 9K documentation](https://wiki.sipeed.com/hardware/en/tang/Tang-Nano-9K/Nano-9K.html)
- [Sipeed Tang Nano 9K examples](https://github.com/sipeed/TangNano-9K-example)
- [Analog Devices AD9280 product page](https://www.analog.com/en/products/ad9280.html)
- [AD9280 Rev. E data sheet](https://www.analog.com/media/en/technical-documentation/data-sheets/AD9280.pdf)

## License

Copyright (c) 2026 SREERAJ S. Released under the [MIT License](LICENSE).
