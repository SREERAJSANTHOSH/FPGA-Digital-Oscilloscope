# Build and flash

## Prerequisites

- Gowin EDA Education and Gowin Programmer, or a supported open-source Gowin
  flow
- Tang Nano 9K USB/JTAG drivers
- Icarus Verilog for the included simulation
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
PASS: trigger capture, hold, and bank swap
```

Open `build/sim/trigger_capture.vcd` in GTKWave when you want to inspect the
state transition and write addresses.

## 2. Prove the basic board flow

Before using this design, create a separate LED-blink project, select
`GW1NR-LV9QN88PC6/I5`, build it, and program the board. This isolates toolchain,
driver, cable, and device-selection problems from oscilloscope logic.

Sipeed's official example repository is:
[TangNano-9K-example](https://github.com/sipeed/TangNano-9K-example).

## 3. Create the Gowin project

1. Create an FPGA design project.
2. Select device `GW1NR-LV9QN88PC6/I5`.
3. Add every `.v` file in `rtl/` except generated `sine_rom.v` unless you are
   performing the fake-waveform step.
4. Set `top` as the top-level module.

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
```

Fill every external `TODO` using:

- The exact Tang Nano 9K board revision schematic
- The header pin labels on the physical board
- The selected ADC module schematic
- A written wiring table

Avoid pins used by onboard flash, HDMI, JTAG, DONE/MODE functions, or a bank
with an incompatible I/O voltage. Then add the completed `.cst` to the project.

## 6. Build and inspect reports

Run synthesis and place-and-route. Before programming, confirm:

- No unconstrained top-level ports remain.
- The 27 MHz and 25.2 MHz clocks are recognized.
- Timing is met in both domains.
- `sample_buffer` inferred block RAM rather than a large register array.
- No unintended clock or combinational-loop warnings appear.
- The pin report matches the physical wiring worksheet exactly.

## 7. Bring up VGA without the ADC

Generate the fake waveform:

```sh
python3 scripts/gen_sine_rom.py
```

Temporarily connect `sine_rom` to the renderer in a small test top. Bring up in
this order:

1. Solid color
2. Color bars
3. Grid
4. Generated sine trace

Only after the display is stable should the ADC path be connected.

## 8. Program

Use Gowin Programmer, or—after verifying the generated file path—run something
similar to:

```sh
openFPGALoader -b tangnano9k impl/pnr/fpga_oscilloscope.fs
```

The path is project-dependent. Do not copy the example literally if your build
uses a different output name.
