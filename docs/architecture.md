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
    CAP -->|"write inactive bank"| RAM["sample_buffer\nping-pong dual-port BSRAM"]

    subgraph VIDEO["25.2 MHz pixel domain"]
        RENDER["waveform_renderer"] --> TIMING["vga_controller"]
    end

    RAM -->|"read published bank"| RENDER
    TIMING --> VGA["RGB + HSYNC + VSYNC"]
```

The design deliberately separates acquisition from display. The ADC is
clocked continuously at 27 MHz. A capture-enable pulse selects every 1st, 4th,
16th, 64th, or 256th conversion without changing the ADC clock.

## Module responsibilities

| Module | Clock | Responsibility |
| --- | --- | --- |
| `reset_sync` | Each domain | Asynchronous reset assertion and synchronous release |
| `debounce` | 27 MHz | Synchronize/debounce the timebase button |
| `timebase_divider` | 27 MHz | Generate the stored-sample cadence |
| `adc_interface` | 27 MHz | Register selected 8-bit conversions |
| `trigger_capture` | 27 MHz | Arm, detect a rising crossing, capture 640 samples, publish a bank |
| `sample_buffer` | Both | Two-bank, dual-clock sample memory |
| `event_cdc` | Both | Carry the display frame event into acquisition safely |
| `vga_controller` | 25.2 MHz | Generate 640 x 480 timing and pixel coordinates |
| `waveform_renderer` | 25.2 MHz | Map samples to pixels and draw trace/grid colors |
| `top` | Both | PLL, control, CDC, and module integration |

## Acquisition sequence

```mermaid
stateDiagram-v2
    [*] --> Arm
    Arm --> Wait: sample below trigger level
    Wait --> Capture: rising threshold crossing
    Capture --> Hold: 640th sample stored
    Hold --> Arm: display frame acknowledged
```

The crossing sample is stored at address zero. `Capture` writes the remaining
639 samples. At completion, `published_bank` changes to the newly completed
bank and remains stable until a later capture completes.

The current trigger is fixed at mid-scale (`8'd128`) and has no hysteresis.
Adjustable level, slope selection, hysteresis, and pre-trigger history are
planned enhancements.

## Timebase settings

| Setting | Decimation | Stored-sample rate at 27 MHz | Span for 640 samples |
| ---: | ---: | ---: | ---: |
| 0 | 1 | 27.000 MHz | 23.70 us |
| 1 | 4 | 6.750 MHz | 94.81 us |
| 2 | 16 | 1.6875 MHz | 379.26 us |
| 3 | 64 | 421.875 kHz | 1.517 ms |
| 4 | 256 | 105.469 kHz | 6.068 ms |

These are nominal digital capture intervals. They are not yet calibrated
seconds/div values and do not include analog-front-end bandwidth or ADC
aperture effects.

## Clock-domain crossing and frame coherence

There are three crossings:

1. Sample data passes through a true dual-clock RAM.
2. `published_bank` is a stable single-bit level synchronized into the pixel
   domain through two registers.
3. When a newly published bank is adopted at `frame_start`, that adoption event
   is converted to a toggle, synchronized into the acquisition domain, and
   reconstructed as `frame_ack`.

The renderer only adopts a synchronized bank at the start of a display frame.
Only that adoption releases the capture controller from `Hold`; acquisition
then writes the other bank. This avoids changing a trace midway through a
frame, including the corner case where capture completes just before the frame
boundary, and prevents read/write collisions between the two domains.

This structure still requires static timing constraints and post-synthesis
inspection. An inferred memory is only safe if Gowin reports the intended
dual-port BSRAM implementation.

## Video timing

The VGA controller uses:

| Parameter | Horizontal | Vertical |
| --- | ---: | ---: |
| Visible | 640 | 480 |
| Front porch | 16 | 10 |
| Sync pulse | 96 | 2 |
| Back porch | 48 | 33 |
| Total | 800 | 525 |

Both sync pulses are active-low. With a 25.2 MHz pixel clock, the frame rate is
60.0 Hz (`25.2 MHz / 800 / 525`).

The synchronous RAM read adds one cycle of latency. `waveform_renderer` delays
the pixel coordinates and display-enable signal to match that latency. Each
8-bit sample is mapped to a Y coordinate approximately from 432 (code 0) to 50
(code 255). Adjacent columns are joined with a vertical segment.

## Known design work

- Verify ADC clock-to-output timing and add input-delay constraints.
- Confirm that Gowin infers the desired two-port BSRAM.
- Add a top-level simulation model for the generated PLL.
- Add trigger hysteresis and pre-trigger samples.
- Delay or register sync signals if future renderer stages add more latency.
- Measure resource use and close timing in the actual Gowin project.
