# Build and flash

## Prerequisites

- Gowin EDA Education and Gowin Programmer, or a supported open-source Gowin
  flow
- Tang Nano 9K USB/JTAG drivers
- Icarus Verilog for the included self-checking simulation suite
- GTKWave for optional waveform inspection
- Python 3 for the sine-ROM generator
- Optional: `openFPGALoader` for command-line programming

Use the [Sipeed Tang Nano 9K page](https://wiki.sipeed.com/hardware/en/tang/Tang-Nano-9K/Nano-9K.html)
as the source of board documents and current setup links.

## 1. Run the digital test

```sh
make test
```

Expected final line:

```text
ALL TESTS PASSED
```

This runs 18 benches, including trigger bounds, CDC/bank ownership, full VGA
timing, renderer/sync latency, and top-level PLL-loss recovery. Open
`build/sim/trigger_capture.vcd` in GTKWave when you want to inspect trigger
state and write addresses.

To regenerate the committed visual evidence from actual simulator outputs:

```sh
make simulation-artifacts
```

That target renders the trigger VCD to SVG and captures the RTL test-pattern
pixels to a PPM before converting them to PNG with a standard-library script.

## 2. Prove the basic board flow

Before using this design, create a separate LED-blink project, select
`GW1NR-LV9QN88PC6/I5`, build it, and program the board. This isolates toolchain,
driver, cable, and device-selection problems from oscilloscope logic.

Sipeed's official example repository is:
[TangNano-9K-example](https://github.com/sipeed/TangNano-9K-example).

## 3. Create the Gowin project

1. Create an FPGA design project.
2. Select device `GW1NR-LV9QN88PC6/I5`.
3. Add every `.v` file in `rtl/`. `vga_sine_top.v` needs `sine_rom.v`; either
   generate it first (step 7) or leave both files out until then.
4. Set `vga_bringup_top` for ADC-independent display bring-up. Change to `top`
   only after the PLL, timing, constraints, and test patterns work.

## 4. Generate the pixel PLL

In Gowin EDA:

1. Open **Tools > IP Core Generator**.
2. Choose the rPLL clock IP.
3. Set input frequency to 27 MHz.
4. Set output frequency to 25.2 MHz.
5. Name the generated module `Gowin_rPLL`.
6. Confirm its ports match `clkout`, `lock`, and `clkin`, or update the
   instantiation in `rtl/top.v`.
7. Add the generated source to the project.

Do not copy an unexplained PLL file from another board; regenerate it for this
device and review the tool's achieved frequency report.

## 5. Complete constraints

Copy the template to a working file:

```sh
cp constraints/tangnano9k.cst.example constraints/tangnano9k.cst
cp constraints/tangnano9k.sdc.example constraints/tangnano9k.sdc
```

Fill every external `TODO` using:

- The exact Tang Nano 9K board revision schematic
- The header pin labels on the physical board
- The selected ADC module schematic
- A written wiring table

Avoid pins used by onboard flash, HDMI, JTAG, DONE/MODE functions, or a bank
with an incompatible I/O voltage. Then add the completed `.cst` to the project.
Add the `.sdc` as well: it constrains the known 27 MHz input clock and leaves
the generated pixel clock, ADC I/O delays, and narrowly scoped CDC exceptions
as explicit review items rather than guessed paths or numbers.

## 6. Build and inspect reports

Run synthesis and place-and-route. Before programming, confirm:

- No unconstrained top-level ports remain.
- The 27 MHz and 25.2 MHz clocks are recognized.
- Timing is met in both domains.
- `sample_buffer` inferred block RAM rather than a large register array.
- No unintended clock or combinational-loop warnings appear.
- The pin report matches the physical wiring worksheet exactly.

## 7. Bring up VGA without the ADC

Build `vga_bringup_top` and select its `PATTERN_MODE` parameter:

| Mode | Pattern |
| ---: | --- |
| 0 | Eight vertical color bars |
| 1 | Grid and center reference |
| 2 | Border and one diagonal |
| 3 | Full-screen white |

![RTL-simulated VGA test patterns](images/vga-test-patterns.png)

The quadrants are mode 0 (top-left), mode 1 (top-right), mode 2 (bottom-left),
and mode 3 (bottom-right). This PNG is captured from `vga_test_pattern` by
Icarus Verilog; it is the expected digital output, not a photograph or proof
that a physical monitor has locked.

Generate the fake waveform:

```sh
python3 scripts/gen_sine_rom.py
```

Set `vga_sine_top` as the top module to draw it. Bring up in this order:

1. Test-pattern top
2. Generated sine trace
3. Full live-capture top

Only after the display is stable should the ADC path be connected.

## 8. Program

Use Gowin Programmer, or—after verifying the generated file path—run something
similar to:

```sh
openFPGALoader -b tangnano9k impl/pnr/fpga_oscilloscope.fs
```

The path is project-dependent. Do not copy the example literally if your build
uses a different output name.
