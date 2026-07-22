#!/usr/bin/env python3
"""Render selected tb_trigger_capture VCD signals as a standalone SVG."""

from __future__ import annotations

import argparse
import html
import re
from dataclasses import dataclass
from pathlib import Path


TIME_TO_NS = {
    "s": 1_000_000_000.0,
    "ms": 1_000_000.0,
    "us": 1_000.0,
    "ns": 1.0,
    "ps": 0.001,
    "fs": 0.000001,
}

SIGNALS = [
    ("reset", "reset", "bit"),
    ("sample_valid", "sample valid", "bit"),
    ("sample", "sample [7:0]", "hex"),
    ("rearm", "rearm", "bit"),
    ("triggered", "triggered", "bit"),
    ("wr_en", "write enable", "bit"),
    ("wr_bank", "write bank", "bit"),
    ("wr_addr", "write address", "decimal"),
    ("wr_data", "write data", "hex"),
    ("published_bank", "published bank", "bit"),
    ("frame_ready_toggle", "frame ready toggle", "bit"),
    ("frame_ack", "frame acknowledge", "bit"),
]


@dataclass
class Variable:
    identifier: str
    width: int
    full_name: str


def parse_vcd(path: Path):
    text = path.read_text(encoding="utf-8", errors="replace")
    match = re.search(r"\$timescale\s+(\d+)\s*(s|ms|us|ns|ps|fs)\s+\$end", text)
    if not match:
        raise ValueError("VCD does not contain a supported timescale")
    tick_ns = int(match.group(1)) * TIME_TO_NS[match.group(2)]

    scopes: list[str] = []
    variables: list[Variable] = []
    changes: dict[str, list[tuple[int, str]]] = {}
    current_time = 0
    in_definitions = True

    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        if in_definitions:
            if line.startswith("$scope "):
                parts = line.split()
                scopes.append(parts[2])
            elif line.startswith("$upscope"):
                if scopes:
                    scopes.pop()
            elif line.startswith("$var "):
                parts = line.split()
                width = int(parts[2])
                identifier = parts[3]
                reference = parts[4]
                variables.append(
                    Variable(identifier, width, ".".join([*scopes, reference]))
                )
                changes.setdefault(identifier, [])
            elif line.startswith("$enddefinitions"):
                in_definitions = False
            continue

        if line.startswith("#"):
            current_time = int(line[1:])
        elif line[0] in "01xXzZ":
            identifier = line[1:]
            if identifier in changes:
                changes[identifier].append((current_time, line[0].lower()))
        elif line[0] in "bB":
            parts = line.split()
            if len(parts) == 2 and parts[1] in changes:
                changes[parts[1]].append((current_time, parts[0][1:].lower()))

    selected = {}
    for short_name, label, display in SIGNALS:
        candidates = [
            variable
            for variable in variables
            if variable.full_name == f"tb_trigger_capture.{short_name}"
        ]
        if not candidates:
            candidates = [
                variable
                for variable in variables
                if variable.full_name.endswith(f".{short_name}")
            ]
        if not candidates:
            raise ValueError(f"signal {short_name!r} was not found in {path}")
        variable = min(candidates, key=lambda item: item.full_name.count("."))
        events = []
        for time, value in changes.get(variable.identifier, []):
            if not events or events[-1][1] != value:
                events.append((time, value))
        selected[short_name] = (label, display, variable.width, events)

    maximum_time = max(
        (time for _, _, _, events in selected.values() for time, _ in events),
        default=1,
    )
    return tick_ns, maximum_time, selected


def value_at(events: list[tuple[int, str]], time: int) -> str:
    value = "x"
    for event_time, event_value in events:
        if event_time > time:
            break
        value = event_value
    return value


def format_bus(value: str, display: str) -> str:
    if not value or any(character not in "01" for character in value):
        return value.upper() or "X"
    numeric = int(value, 2)
    if display == "decimal":
        return str(numeric)
    digits = max(1, (len(value) + 3) // 4)
    return f"0x{numeric:0{digits}X}"


def render(path: Path, output: Path) -> None:
    tick_ns, maximum_time, selected = parse_vcd(path)
    width = 1600
    left = 218
    right = 42
    top = 124
    lane_height = 52
    plot_width = width - left - right
    height = top + lane_height * len(SIGNALS) + 78
    end_time = max(1, maximum_time)

    def x_at(time: int) -> float:
        return left + plot_width * time / end_time

    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" role="img" aria-labelledby="title desc">',
        '<title id="title">Trigger and capture simulation waveform</title>',
        '<desc id="desc">Signals from the passing tb_trigger_capture Icarus Verilog simulation, showing reset, sample input, trigger, capture writes, bank publication, and acknowledgement.</desc>',
        '<style>text{font-family:Inter,Segoe UI,Arial,sans-serif}.mono{font-family:ui-monospace,SFMono-Regular,Consolas,monospace}.label{font-size:17px;fill:#182235}.small{font-size:14px;fill:#526075}.axis{font-size:13px;fill:#64748b}.title{font-size:29px;font-weight:600;fill:#f8fafc}.subtitle{font-size:15px;fill:#cbd5e1}.grid{stroke:#d9e1ec;stroke-width:1}.wave{stroke:#087f5b;stroke-width:3;fill:none;stroke-linejoin:round}.unknown{stroke:#d97706}.bus{fill:#e8f3ff;stroke:#2563a6;stroke-width:1.5}.bus-text{font-size:13px;fill:#173b66}.event{stroke:#7c3aed;stroke-width:2;stroke-dasharray:5 5}.frame{fill:#ffffff;stroke:#cbd5e1;stroke-width:1}</style>',
        f'<rect class="frame" x="0.5" y="0.5" width="{width-1}" height="{height-1}" rx="16"/>',
        f'<path d="M16 0.5 H{width-16} Q{width-0.5} 0.5 {width-0.5} 16 V92 H0.5 V16 Q0.5 0.5 16 0.5" fill="#0b1220"/>',
        '<text class="title" x="38" y="43">Trigger/capture RTL simulation</text>',
        '<text class="subtitle" x="38" y="70">Real VCD output from the self-checking tb_trigger_capture bench</text>',
    ]

    for tick in range(11):
        time = end_time * tick / 10
        x = x_at(time)
        lines.append(
            f'<line class="grid" x1="{x:.2f}" y1="{top-18}" x2="{x:.2f}" y2="{top + lane_height*len(SIGNALS)}"/>'
        )
        lines.append(
            f'<text class="axis" x="{x:.2f}" y="{top-27}" text-anchor="middle">{time*tick_ns:.0f} ns</text>'
        )

    for lane_index, (short_name, _, _) in enumerate(SIGNALS):
        label, display, width_bits, events = selected[short_name]
        lane_top = top + lane_index * lane_height
        lane_mid = lane_top + lane_height / 2
        if lane_index % 2:
            lines.append(
                f'<rect x="1" y="{lane_top}" width="{width-2}" height="{lane_height}" fill="#f7f9fc"/>'
            )
        lines.append(
            f'<text class="label mono" x="{left-18}" y="{lane_mid+6:.1f}" text-anchor="end">{html.escape(label)}</text>'
        )

        if display == "bit":
            high_y = lane_top + 13
            low_y = lane_top + lane_height - 12
            event_points = [(0, value_at(events, 0))] + [
                (time, value) for time, value in events if time > 0
            ]
            if event_points[-1][0] < end_time:
                event_points.append((end_time, event_points[-1][1]))
            path_parts = []
            previous_y = None
            for index, (time, value) in enumerate(event_points):
                x = x_at(time)
                y = high_y if value == "1" else low_y if value == "0" else lane_mid
                if index == 0:
                    path_parts.append(f"M{x:.2f} {y:.2f}")
                else:
                    path_parts.append(f"L{x:.2f} {previous_y:.2f} L{x:.2f} {y:.2f}")
                previous_y = y
            lines.append(f'<path class="wave" d="{" ".join(path_parts)}"/>')
        else:
            boundaries = [0] + [time for time, _ in events if 0 < time < end_time] + [end_time]
            boundaries = sorted(set(boundaries))
            for start, finish in zip(boundaries, boundaries[1:]):
                value = value_at(events, start)
                x1 = x_at(start)
                x2 = x_at(finish)
                segment_width = max(0.5, x2 - x1)
                lines.append(
                    f'<rect class="bus" x="{x1:.2f}" y="{lane_top+10}" width="{segment_width:.2f}" height="{lane_height-20}" rx="4"/>'
                )
                if segment_width >= 34:
                    lines.append(
                        f'<text class="bus-text mono" x="{(x1+x2)/2:.2f}" y="{lane_mid+5:.1f}" text-anchor="middle">{html.escape(format_bus(value, display))}</text>'
                    )

    # Mark the first asserted trigger as the beginning of the accepted record.
    trigger_events = selected["triggered"][3]
    trigger_time = next((time for time, value in trigger_events if value == "1"), None)
    if trigger_time is not None:
        trigger_x = x_at(trigger_time)
        lines.append(
            f'<line class="event" x1="{trigger_x:.2f}" y1="{top-18}" x2="{trigger_x:.2f}" y2="{top + lane_height*len(SIGNALS)}"/>'
        )
        lines.append(
            f'<text x="{trigger_x+7:.2f}" y="{top-4}" font-size="14" fill="#6d28d9">accepted trigger</text>'
        )

    footer_y = top + lane_height * len(SIGNALS) + 39
    lines.append(
        f'<text class="small" x="38" y="{footer_y}">Generated only after the self-checking simulation passes. Source: build/sim/trigger_capture.vcd</text>'
    )
    lines.append(
        f'<text class="small mono" x="{width-38}" y="{footer_y}" text-anchor="end">timescale: {tick_ns:g} ns/tick</text>'
    )
    lines.append("</svg>")

    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"wrote {output}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    arguments = parser.parse_args()
    render(arguments.input, arguments.output)


if __name__ == "__main__":
    main()
