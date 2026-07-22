#!/usr/bin/env python3
"""Convert a simulator-produced P3/P6 PPM image to PNG using only stdlib."""

from __future__ import annotations

import argparse
import struct
import zlib
from pathlib import Path


def _tokens(data: bytes):
    index = 0
    length = len(data)
    while index < length:
        while index < length and data[index] in b" \t\r\n":
            index += 1
        if index < length and data[index] == ord("#"):
            while index < length and data[index] not in b"\r\n":
                index += 1
            continue
        if index >= length:
            break
        start = index
        while index < length and data[index] not in b" \t\r\n#":
            index += 1
        yield data[start:index], index


def read_ppm(path: Path) -> tuple[int, int, bytes]:
    data = path.read_bytes()
    iterator = _tokens(data)
    magic, _ = next(iterator)
    width_token, _ = next(iterator)
    height_token, _ = next(iterator)
    maximum_token, header_end = next(iterator)

    width = int(width_token)
    height = int(height_token)
    maximum = int(maximum_token)
    if maximum != 255:
        raise ValueError("only 8-bit PPM files with max value 255 are supported")

    expected = width * height * 3
    if magic == b"P3":
        values = [int(token) for token, _ in iterator]
        if len(values) != expected:
            raise ValueError(f"PPM has {len(values)} channels, expected {expected}")
        if any(value < 0 or value > 255 for value in values):
            raise ValueError("PPM channel is outside 0..255")
        pixels = bytes(values)
    elif magic == b"P6":
        payload_start = header_end
        while payload_start < len(data) and data[payload_start] in b" \t\r\n":
            payload_start += 1
        pixels = data[payload_start : payload_start + expected]
        if len(pixels) != expected:
            raise ValueError("truncated P6 PPM payload")
    else:
        raise ValueError(f"unsupported PPM magic {magic!r}")
    return width, height, pixels


def png_chunk(chunk_type: bytes, payload: bytes) -> bytes:
    body = chunk_type + payload
    return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body))


def write_png(path: Path, width: int, height: int, pixels: bytes) -> None:
    stride = width * 3
    scanlines = b"".join(
        b"\x00" + pixels[row * stride : (row + 1) * stride]
        for row in range(height)
    )
    document = bytearray(b"\x89PNG\r\n\x1a\n")
    document += png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    document += png_chunk(b"IDAT", zlib.compress(scanlines, 9))
    document += png_chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(document)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    arguments = parser.parse_args()

    width, height, pixels = read_ppm(arguments.input)
    write_png(arguments.output, width, height, pixels)
    print(f"wrote {arguments.output} ({width}x{height})")


if __name__ == "__main__":
    main()
