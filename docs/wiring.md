# Wiring and electrical bring-up

> [!CAUTION]
> This project has no galvanic isolation and is only for safe, low-voltage
> bench signals. Never connect it directly to mains, a mains-referenced power
> circuit, automotive wiring, or another unknown-energy source. Use a
> current-limited supply and verify voltages before connecting the FPGA.

## Start from exact hardware revisions

Before wiring, record:

- Tang Nano 9K PCB revision
- ADC module name, vendor, PCB revision, and schematic
- ADC chip marking
- Intended FPGA I/O bank voltage
- Intended ADC analog span/reference configuration

The bare AD9280 is an 8-bit, 32 MSPS ADC that supports configurable reference
and input arrangements. It operates from 2.7 V to 5.5 V supplies, but that does
**not** mean every module exposes a 0-3.3 V analog input or 3.3 V-compatible
digital outputs. Read the [AD9280 data sheet](https://www.analog.com/media/en/technical-documentation/data-sheets/AD9280.pdf)
and the module schematic together.

## Connection worksheet

Fill this table before touching jumper wires. Package-pin numbers are not the
same thing as header positions.

| Signal | FPGA package pin | Board header/position | ADC/VGA pin | Checked by |
| --- | --- | --- | --- | --- |
| `adc_clk` |  |  | ADC CLK |  |
| `adc_data[0]` |  |  | D0 |  |
| `adc_data[1]` |  |  | D1 |  |
| `adc_data[2]` |  |  | D2 |  |
| `adc_data[3]` |  |  | D3 |  |
| `adc_data[4]` |  |  | D4 |  |
| `adc_data[5]` |  |  | D5 |  |
| `adc_data[6]` |  |  | D6 |  |
| `adc_data[7]` |  |  | D7 |  |
| `vga_red` |  |  | DB15 pin 1 |  |
| `vga_green` |  |  | DB15 pin 2 |  |
| `vga_blue` |  |  | DB15 pin 3 |  |
| `vga_hsync` |  |  | DB15 pin 13 |  |
| `vga_vsync` |  |  | DB15 pin 14 |  |

Use the [official Sipeed board page](https://wiki.sipeed.com/hardware/en/tang/Tang-Nano-9K/Nano-9K.html)
to reach the current schematic and pin map. Avoid GPIO shared with onboard
flash, HDMI, JTAG, or configuration functions unless the schematic and tool
settings make that use explicit.

![Conceptual wiring and signal-conditioning diagram](images/wiring-concept.svg)

This drawing shows connection intent, not a build-ready schematic. Every amber
block still needs calculated component values and review against the exact ADC
module and Tang Nano 9K revisions. In particular, the ADC data bus is sampled
as one source-synchronous word; D0-D7 must not be synchronized independently.

## Power and ground

1. Determine whether the ADC module requires 3.3 V, 5 V, or multiple rails.
2. Determine the worst-case current before powering it from a board header.
3. Confirm the ADC digital-output supply/logic level is compatible with the
   selected FPGA bank.
4. Join FPGA, ADC, signal-source, and VGA signal grounds at a deliberate common
   point.
5. Place local ceramic decoupling at the module supply pins if the module does
   not already provide it.

Do not add a second supply until you have checked its ground relationship and
power-up requirements.

## Analog input concept

For an audio source with zero-volt DC average, a first prototype may use AC
coupling into a bias/reference network selected for the **actual ADC module**:

```text
low-voltage source ---- coupling capacitor ----+---- ADC module input
                                                |
                                  module-specific bias/reference
                                                |
                                  module-specific clamps/filter
```

The original project notes suggested two 10 kΩ resistors forming 1.65 V from
3.3 V. That is only a conceptual starting point. A high-speed ADC input has
sampling transients and a reference-defined span; a simple divider may have
the wrong impedance, midpoint, bandwidth, or protection behavior.

If a polarized coupling capacitor is used, determine its DC voltage on both
sides before orienting it. With a zero-DC source and a positively biased ADC
side, the positive lead normally faces the ADC side. A suitable non-polarized
part avoids this orientation issue.

Before connecting the source:

- Measure every ADC supply.
- Measure the idle input bias.
- Apply the minimum expected source amplitude first.
- Confirm the entire waveform stays inside the configured input span.
- Confirm no pin exceeds its absolute maximum rating.

## ADC digital bus

- Keep the clock and D0-D7 paths short and route them over a continuous ground
  reference when possible.
- Do not expect a solderless breadboard to support full 27-32 MSPS signal
  integrity reliably.
- Confirm whether the module labels D0 as LSB and D7 as MSB.
- Review clock polarity, pipeline latency, clock-to-output delay, and FPGA input
  timing.
- Set DRVDD or level shifting so outputs never overdrive a 3.3 V FPGA input.

The top-level design drives a continuous 27 MHz `adc_clk` and samples selected
output words in that domain. Add input-delay constraints after the module's
timing is known.

## VGA connector

For a female DE-15/DB15 connector, verify orientation with a continuity meter;
front and solder-side views are mirrored.

| VGA signal | Connector pin | Connection |
| --- | ---: | --- |
| Red | 1 | `vga_red` through a series resistor |
| Green | 2 | `vga_green` through a series resistor |
| Blue | 3 | `vga_blue` through a series resistor |
| Red ground | 6 | Common ground |
| Green ground | 7 | Common ground |
| Blue ground | 8 | Common ground |
| Sync ground | 10 | Common ground |
| HSYNC | 13 | `vga_hsync` |
| VSYNC | 14 | `vga_vsync` |

A VGA color input is nominally terminated by 75 ohms and expects roughly
0.7 V at full scale. An ideal 3.3 V source would use approximately 280 ohms in
series; 270-330 ohms is a practical starting range, subject to FPGA drive
limits and measurement. The 470/500-ohm value in the original notes produces
only about 0.45/0.43 V into 75 ohms. Use one resistor for **each** of R, G, and B.

Check the output with a scope or a monitor known to tolerate one-bit RGB. Do
not assume the FPGA pin is an ideal 3.3 V voltage source.

## Onboard controls

Sipeed's official LED example confirms these FPGA package assignments:

| Function | Package pin |
| --- | ---: |
| 27 MHz clock | 52 |
| One active-low button/reset | 4 |
| LEDs 0-5 | 10, 11, 13, 14, 15, 16 |

The second-button assignment remains a `TODO` in the constraints template and
must be checked against the board revision schematic.

## Power-on checklist

- [ ] Exact board and ADC-module schematics are open.
- [ ] FPGA package pins and physical header positions were cross-checked.
- [ ] All grounds are connected as planned.
- [ ] There is no short between power and ground.
- [ ] ADC supply/reference/input limits are known.
- [ ] ADC digital-output voltage is safe for the FPGA bank.
- [ ] Analog input bias was measured before attaching the source.
- [ ] RGB has three series resistors.
- [ ] The source starts at low amplitude and is current limited where possible.
- [ ] No component becomes warm during initial power-up.

## Troubleshooting

| Symptom | First checks |
| --- | --- |
| Monitor says no signal | HSYNC/VSYNC orientation, ground, PLL lock, 25.2 MHz timing |
| Image rolls or tears | Porch counts, sync polarity, pixel clock, RGB pipeline |
| Constant minimum/maximum code | ADC power/reference, input range, bus order |
| Midscale flat line | Source/coupling path or expected idle bias |
| Random trace | Grounding, breadboard wiring, clock integrity, D0-D7 order |
| Trace scrolls | Trigger level, arming condition, source crossing amplitude |
| Distorted amplitude | ADC reference/span, source impedance, clipping, aliasing |
