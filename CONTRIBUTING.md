# Contributing

This project is still in hardware bring-up. Small, reviewable changes with a
clear test or bench observation are easiest to evaluate.

## Before opening a change

1. Run `make test` when Icarus Verilog is available.
2. Keep synthesizable RTL compatible with Verilog-2001 unless a documented
   reason requires SystemVerilog.
3. Do not commit generated Gowin build products or bitstreams.
4. Treat new pin assignments and analog-component values as hardware claims:
   cite the exact board/module revision and data sheet.
5. Mark hardware observations with the test equipment, signal conditions, and
   FPGA/ADC module revisions used.

## Useful contribution areas

- More self-checking testbenches
- A verified Tang Nano 9K header pin map for a documented board revision
- PLL/project files that can be reproduced from documented settings
- Trigger hysteresis and adjustable trigger level
- Frequency and peak-to-peak measurement
- Hardware photos, VGA captures, and measured bandwidth results

Contributions are accepted under the repository's [MIT License](LICENSE).
