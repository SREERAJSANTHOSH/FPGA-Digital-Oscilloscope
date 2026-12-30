# Visual evidence and provenance

The repository separates three kinds of visuals so a generated diagram is
never mistaken for proof that physical hardware works.

| Visual | Source | What it proves |
| --- | --- | --- |
| [Trigger/capture waveform](images/trigger-capture-simulation.svg) | Passing `tb_trigger_capture` VCD rendered by `scripts/render_vcd_svg.py` | The shown digital trigger, write, publication, and acknowledgement behavior occurred in RTL simulation |
| [VGA modes](images/vga-test-patterns.png) | Pixels emitted by `vga_test_pattern` under `tb_vga_visual_capture`, converted from PPM by `scripts/ppm_to_png.py` | The four deterministic digital pattern modes produce the shown RGB values in simulation |
| [System overview](images/system-overview.svg) | `scripts/generate_visual_docs.py` plus implemented module interfaces | The intended system partition and current implementation boundary |
| [CDC handshake](images/cdc-bank-handshake.svg) | `scripts/generate_visual_docs.py` plus the documented protocol | The required ordering and ownership invariant; it is an explanatory timing diagram |
| [Wiring concept](images/wiring-concept.svg) | `scripts/generate_visual_docs.py` plus the electrical bring-up rules | Connection intent only; amber blocks and all external pins remain hardware-dependent |

## Reproduce the visuals

Generate the static diagrams with Python 3 only:

```sh
make docs-images
```

With Icarus Verilog installed, regenerate both simulator-derived images:

```sh
make simulation-artifacts
```

The simulation flow is:

```text
tb_trigger_capture -> trigger_capture.vcd -> render_vcd_svg.py -> SVG
tb_vga_visual_capture + vga_test_pattern -> PPM -> ppm_to_png.py -> PNG
```

GitHub Actions runs the full 18-bench suite first. Only after it passes does the
workflow generate and upload a `simulation-evidence` artifact containing:

- `trigger_capture.vcd`
- `trigger-capture-simulation.svg`
- `vga-test-patterns.png`
- `iverilog-version.txt`
- `SHA256SUMS`

The artifact is convenient for auditing a particular workflow run; the two
rendered images are also committed so they remain visible in the README and
documentation.

## Hardware evidence still required

No generated or simulated image proves that the physical oscilloscope works.
Add these only after completing the relevant bring-up gate:

- A clear photo of the assembled wiring with board and ADC revisions recorded
- A monitor photo for each VGA test mode, including the monitor's detected mode
- A live triggered-trace photo or video with generator amplitude, offset, and
  frequency recorded
- Gowin synthesis, BSRAM-inference, pin, and timing reports
- Calibration plots for gain/offset, timebase error, noise, bandwidth, and
  aliasing, with the test method and instruments identified

Until that evidence exists, the project remains correctly labeled as a
design-stage, simulation-verified baseline rather than a calibrated instrument.
