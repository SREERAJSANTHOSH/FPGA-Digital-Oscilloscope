# Bill of materials

Quantities are for one prototype. Prices are intentionally omitted because
availability and regional pricing change; confirm every part specification
before ordering.

## Core hardware

| Qty | Item | Selection notes |
| ---: | --- | --- |
| 1 | Sipeed Tang Nano 9K | Confirm `GW1NR-LV9QN88PC6/I5` and board revision |
| 1 | 8-bit parallel ADC module | Planned around AD9280; schematic is mandatory |
| 1 | VGA monitor/capture device | Must accept 640 x 480 analog VGA |
| 1 | Female DE-15/DB15 connector or breakout | Label front vs solder-side orientation |
| 1 | Low-voltage signal source | Function generator or isolated audio source |
| 1 | USB-C data cable | For Tang Nano power/programming |

## Passive/prototyping parts

| Qty | Item | Purpose |
| ---: | --- | --- |
| 3 | 270-330 ohm resistors | One-bit VGA R/G/B series resistors; verify value |
| Several | 0.1 uF ceramic capacitors | Local decoupling where module design requires |
| 1 | Suitable coupling capacitor | Value/type set by frontend impedance and bandwidth |
| Several | Bias/filter/protection parts | Select from the ADC module/reference design |
| 1 | Prototype PCB or high-quality interconnect | Prefer over breadboard for high-speed bus testing |
| As needed | Short jumper wires and ground leads | Keep ADC clock/data paths short |

## Test equipment

| Priority | Item | Use |
| --- | --- | --- |
| Required | Digital multimeter | Supply, continuity, idle-bias checks |
| Strongly recommended | Current-limited bench supply | Controlled module bring-up |
| Strongly recommended | Oscilloscope | Clock, analog span, VGA level checks |
| Helpful | Logic analyzer | ADC bus and trigger/write timing |
| Helpful | Function generator | Known amplitude/offset/frequency tests |

## Purchase checklist for the ADC module

Do not order from the chip name alone. Obtain answers to all of these:

- What voltage powers the module?
- Is the AD9280 AVDD/DRVDD arrangement visible and compatible with 3.3 V I/O?
- What analog connector and input circuit are fitted?
- What input span and midpoint does the populated reference network produce?
- Is input single-ended or differential?
- Is the conversion clock an input or generated onboard?
- Are D0-D7 and OTR exposed, and what are their logic levels?
- Is a module schematic available?

If these cannot be answered, choose a better-documented module even if it
costs more.
