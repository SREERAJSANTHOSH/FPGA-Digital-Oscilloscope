# Verification plan

## Automated simulation

`sim/tb_trigger_capture.v` is self-checking and covers:

- Arming only after a sample below the threshold
- Rising threshold crossing
- Exactly eight writes in the shortened test configuration
- Sequential addresses beginning at zero
- Hold behavior after a complete capture
- No writes while held
- Frame acknowledgement
- Alternating ping-pong banks

Run it with:

```sh
make test
```

The GitHub Actions workflow repeats this test on pushes and pull requests.

## Tests still to add

| Testbench | Checks |
| --- | --- |
| `tb_timebase_divider` | All five divisors and wraparound |
| `tb_vga_controller` | Porch lengths, sync polarity, 800 x 525 total |
| `tb_waveform_renderer` | BRAM latency alignment, grid, and Y mapping |
| `tb_event_cdc` | No lost or duplicated frame events |
| `tb_top` | Integrated clocks with a behavioral PLL model |

## FPGA bring-up gates

Do not move to the next gate until the current one is recorded as passing.

| Gate | Setup | Pass condition | Evidence |
| --- | --- | --- | --- |
| 0 | LED blink | Stable programmed blink | Photo/video + build version |
| 1 | PLL | Reported 25.2 MHz and locked | Timing/IP report |
| 2 | VGA sync | Monitor locks to image | Monitor OSD/photo |
| 3 | Static renderer | Grid and sine ROM align | Photo |
| 4 | ADC idle | Stable midscale/no overrange | Logic analyzer or on-screen bar |
| 5 | Live capture | Tone changes the trace predictably | Photo/video + source settings |
| 6 | Trigger | Trace remains stationary | Video and trigger setting |
| 7 | Characterization | Input scale and bandwidth measured | CSV/table and test method |

## Bench record template

Record the following for every hardware result:

- Date and repository commit
- Tang Nano 9K board revision
- ADC module vendor/revision and schematic link
- Supply voltages measured at the board
- ADC reference and expected input span
- Signal generator amplitude, offset, frequency, and impedance
- Probe/oscilloscope/logic-analyzer model
- Timebase setting
- Build and timing report summary
- Photograph or waveform file

## Definition of "hardware verified"

The README status may be changed from design-stage only when:

1. The completed pin map is reviewed against both schematics.
2. Gates 0 through 6 pass on named hardware revisions.
3. The exact tested FPGA bitstream can be reproduced from a tagged commit.
4. Known limitations and measurement conditions are documented.
