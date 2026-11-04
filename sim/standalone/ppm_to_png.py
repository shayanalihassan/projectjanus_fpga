#!/usr/bin/env python3
"""Converts the 4-bit plain-text PPM frames from frame_dump_tb to PNG (standard library only)."""
import struct
import sys
import zlib


def chunk(tag, data):
    body = tag + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))


def convert(src, dst):
    with open(src) as f:
        tokens = f.read().split()
    if tokens[0] != "P3":
        sys.exit(f"{src}: not a plain PPM file")
    width, height, maxval = (int(t) for t in tokens[1:4])
    values = tokens[4:]
    if len(values) != width * height * 3:
        sys.exit(f"{src}: expected {width * height * 3} values, found {len(values)}")

    scaled = bytes(int(v) * 255 // maxval for v in values)
    stride = width * 3
    rows = b"".join(b"\x00" + scaled[y * stride:(y + 1) * stride] for y in range(height))
    with open(dst, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(rows, 9)))
        f.write(chunk(b"IEND", b""))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: ppm_to_png.py input.ppm output.png")
    convert(sys.argv[1], sys.argv[2])
