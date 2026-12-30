# Architecture

## Signal path

```mermaid
flowchart LR
    SOURCE["Audio/function generator"] --> FRONTEND["AC coupling, bias, protection"]
    FRONTEND --> ADC["AD9280-class ADC\n8-bit parallel output"]

    subgraph ACQ["27 MHz acquisition domain"]
        ADCIF["adc_interface"] --> DEC["timebase_divider"]
        DEC --> CAP["trigger_capture"]
    end

    ADC --> ADCIF
    CAP -->|"write inactive bank"| RAM["sample_buffer\n2 x 1024 x 8; 640 used"]

    subgraph VIDEO["25.2 MHz pixel domain"]
        BANK["display_bank_controller"] --> RENDER["waveform_renderer"]
        TIMING["vga_controller"] -->|"coordinates"| RENDER
        TIMING --> SYNC["vga_sync_pipeline"]
    end

    CAP -->|"ready toggle + stable bank"| BANK
    RAM -->|"read published bank"| RENDER
    RENDER -->|"RGB"| VGA["VGA output"]
    SYNC -->|"aligned HSYNC + VSYNC"| VGA
    BANK -->|"adopted event"| ACK["event_cdc"]
    ACK --> CAP
```

The design deliberately separates acquisition from display. The ADC is
clocked continuously at 27 MHz. A capture-enable pulse selects every 1st, 4th,
16th, 64th, or 256th conversion without changing the ADC clock.

## Module responsibilities

| Module | Clock | Responsibility |
| --- | --- | --- |
| `reset_sync` | Each domain | Asynchronous reset assertion and synchronous release |
| `debounce` | 27 MHz | Synchronize/debounce the timebase button |
| `timebase_divider` | 27 MHz | Generate cadence and defer setting changes during capture |
| `adc_interface` | 27 MHz | Register selected 8-bit conversions |
| `trigger_capture` | 27 MHz | Arm, detect a rising crossing, capture 640 samples, publish a bank |
| `sample_buffer` | Both | Two-bank, dual-clock sample memory |
| `event_cdc` | Both | Carry the bank-adoption acknowledgement into acquisition |
| `display_bank_controller` | 25.2 MHz | Synchronize publication and adopt at a safe frame boundary |
| `vga_controller` | 25.2 MHz | Generate 640 x 480 timing and pixel coordinates |
| `waveform_renderer` | 25.2 MHz | Map samples to pixels and draw trace/grid colors |
| `vga_sync_pipeline` | 25.2 MHz | Match HSYNC/VSYNC to the two-cycle RGB latency |
| `vga_test_pattern` | Combinational | Deterministic ADC-independent display patterns |
| `vga_sine_top` | 25.2 MHz | Draw a stored sine wave without an ADC |
| `vga_bringup_top` | 25.2 MHz | Minimal PLL/VGA hardware bring-up integration |
| `top` | Both | PLL, control, CDC, and module integration |

## Acquisition sequence

```mermaid
stateDiagram-v2
    [*] --> Arm
    Arm --> Wait: sample below level minus 4
    Arm --> Capture: auto timeout
    Wait --> Capture: rising crossing or auto timeout
    Capture --> Hold: 640th sample stored
    Hold --> Arm: display frame acknowledged
```

The crossing sample is stored at address zero. `Capture` writes the remaining
639 samples. At completion, `published_bank` changes to the newly completed
bank; one acquisition clock later `frame_ready_toggle` changes. Both remain
stable until the display acknowledges adoption.

The trigger level is set at build time by `TRIGGER_LEVEL` (default `8'd128`).
A 4-code hysteresis rejects small noise, and auto trigger captures after 0.1 s
without a rising crossing. Run-time level control, slope selection, and
pre-trigger history are planned enhancements.

## Timebase settings

| Setting | Decimation | Stored-sample rate at 27 MHz | Acquisition time `640/Fs` |
| ---: | ---: | ---: | ---: |
| 0 | 1 | 27.000 MHz | 23.70 us |
| 1 | 4 | 6.750 MHz | 94.81 us |
| 2 | 16 | 1.6875 MHz | 379.26 us |
| 3 | 64 | 421.875 kHz | 1.517 ms |
| 4 | 256 | 105.469 kHz | 6.068 ms |

These are nominal digital capture intervals. The first-to-last sample span is
`639/Fs`; `640/Fs` describes the complete acquisition time. Timebase changes
requested during a capture are queued until that record has been acknowledged,
so a trace never mixes sample rates. A change applied while waiting for a
trigger re-arms the FSM and discards the old-cadence ADC pipeline word. These
are not yet calibrated seconds/div values and do not include analog-front-end
bandwidth or ADC aperture effects.

## Clock-domain crossing and frame coherence

There are three crossings:

1. Sample data passes through a true dual-clock RAM.
2. `frame_ready_toggle` is synchronized as the publication event;
   `published_bank` is its stable, bundled one-bit payload.
3. When the bank is adopted at `frame_end`, the final blank pixel before a new
   frame, that adoption event is converted to a toggle, synchronized into the
   acquisition domain, and reconstructed as `frame_ack`.

![Capture-to-display bank publication handshake](images/cdc-bank-handshake.svg)

The diagram is a protocol timing illustration. The independently generated
[trigger/capture VCD rendering](images/trigger-capture-simulation.svg) is the
simulation result for the acquisition-side behavior.

The renderer only adopts a synchronized bank at the end of a display frame.
That makes the new bank active before the address-zero request for the next
visible frame. `display_valid` suppresses unknown startup trace data until the
first complete capture is adopted.
Only that adoption releases the capture controller from `Hold`; acquisition
then writes the other bank. This avoids changing a trace midway through a
frame, including the corner case where capture completes just before the frame
boundary, and prevents read/write collisions between the two domains.

The external reset button and PLL loss share one asynchronous reset assertion,
then each domain releases through its own synchronizer. This keeps ownership
and toggle state in the same reset epoch. RTL tests verify protocol behavior,
but do not model metastability. The design still requires CDC/static timing
constraints and post-synthesis inspection. The memory is only confirmed as
BSRAM if Gowin reports the intended dual-port implementation.

## Video timing

The VGA controller uses:

| Parameter | Horizontal | Vertical |
| --- | ---: | ---: |
| Visible | 640 | 480 |
| Front porch | 16 | 10 |
| Sync pulse | 96 | 2 |
| Back porch | 48 | 33 |
| Total | 800 | 525 |

Both sync pulses are active-low. With a nominal 25.2 MHz pixel clock, the frame
rate is exactly 60.000 Hz (`25.2 MHz / 800 / 525`).

The synchronous RAM read plus registered RGB output produces two cycles of
latency relative to the raw raster. `waveform_renderer` pipelines coordinates
and display enable; `vga_sync_pipeline` delays both sync signals by exactly the
same two clocks. Each 8-bit sample is mapped to a Y coordinate approximately
from 432 (code 0) to 50 (code 255). Adjacent columns are joined with a vertical
segment.

## Known design work

- Verify ADC clock-to-output timing and add input-delay constraints.
- Confirm that Gowin infers the desired two-port BSRAM.
- Add pre-trigger samples and run-time trigger level control.
- Recalculate the fixed sync delay if future renderer stages change latency.
- Measure resource use and close timing in the actual Gowin project.
