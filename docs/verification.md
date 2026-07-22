# Verification plan

## Automated simulation

Run all 15 self-checking benches with:

```sh
make test
```

The GitHub Actions workflow uses `make -k test` on pushes and pull requests so
one failure does not hide results from later benches. Every bench has a
watchdog, fails with a nonzero exit code, and reports a clear pass line. The
aggregate ends with `ALL TESTS PASSED`.

| Testbench | Checks |
| --- | --- |
| `tb_reset_sync` | Immediate assertion and clocked release |
| `tb_debounce` | Synchronization, filtering, and one-cycle press pulse |
| `tb_adc_interface` | Valid-gated registered sampling |
| `tb_timebase_divider` | Divisors 1/4/16/64/256, wrap, reset, deferred/change pulse |
| `tb_trigger_capture` | Arming, crossing, pipeline rearm, writes, hold, ready/ack |
| `tb_trigger_capture_bounds` | Record lengths 1/2/640/1024, valid gaps, boundaries |
| `tb_sample_buffer` | Bank isolation, both ports, synchronous read latency |
| `tb_event_cdc` | Asynchronous toggle transfer without lost/duplicate pulses |
| `tb_display_bank_controller` | No mid-frame adoption, validity, shared reset epoch |
| `tb_vga_controller` | Full 800 x 525 frame, porches, sync, boundary pulses |
| `tb_waveform_renderer` | Pipeline, blanking, colors, validity, connected trace |
| `tb_vga_sync_pipeline` | Exact two-clock sync alignment |
| `tb_vga_test_pattern` | Bars, grid, border/diagonal, white, blanking |
| `tb_vga_bringup_top` | PLL/reset integration, test-pattern output, relock recovery |
| `tb_top` | Full handshake, bank safety, PLL loss, reset, reacquisition |

The suite is present, but a machine without Icarus Verilog cannot claim a local
runtime pass. Record the simulator version and complete output from a clean
checkout before promoting the functional status.

## What RTL simulation cannot prove

- Analog metastability margins or physical CDC placement
- Gowin rPLL behavior beyond the functional simulation model
- ADC clock-to-output setup/hold or PCB skew
- BSRAM inference, utilization, place-and-route, or static timing closure
- VGA electrical levels, analog bandwidth, calibration, or input safety

Confirm those separately with Gowin reports and documented bench measurements.

## FPGA bring-up gates

Do not move to the next gate until the current one is recorded as passing.

| Gate | Setup | Pass condition | Evidence |
| --- | --- | --- | --- |
| 0 | LED blink | Stable programmed blink | Photo/video + build version |
| 1 | PLL | Reported 25.2 MHz, resets on loss, and recovers | Timing/IP report |
| 2 | VGA test top | Monitor locks to every deterministic pattern | Monitor OSD/photo |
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

## Definition of "hardware functional"

The README status may be changed from design-stage only when:

1. The completed pin map is reviewed against both schematics.
2. Gates 0 through 6 pass on named hardware revisions.
3. The exact tested FPGA bitstream can be reproduced from a tagged commit.
4. Known limitations and measurement conditions are documented.

## Definition of "calibrated and characterized"

Only use this stronger description when hardware-functional criteria pass and
the committed validation record also contains traceable DC gain/offset,
timebase error, noise, bandwidth, aliasing, and tested input-range results.
