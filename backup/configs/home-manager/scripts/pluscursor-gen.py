#!/usr/bin/env python3
"""pluscursor-gen — render the custom '+' (crosshair) cursor theme.

White core with a black outline so the plus stays visible on both light and
dark backgrounds. Writes Xcursor binaries directly, no external tooling.

Usage: pluscursor-gen [theme-dir]   (default: ~/.icons/pluscursor)
"""
import os
import struct
import sys

SIZES = (24, 28, 32, 36, 40, 48, 64, 96)
ALIASES = (
    "arrow", "circle", "closedhand", "col-resize", "copy", "cross", "crosshair",
    "default", "fleur", "forbidden", "hand", "hand2", "help", "ibeam",
    "left_ptr_watch", "link", "move", "not-allowed", "openhand", "pointer",
    "progress", "question_arrow", "right_ptr", "row-resize", "size_all",
    "size_ns", "size_we", "text", "top_left_arrow", "wait", "watch", "xterm",
)

CORE = 0.085      # white bar thickness as a fraction of the size
BORDER = 0.05     # black outline thickness on each side
HALF_ARM = 0.34   # arm length from the centre
SUBSAMPLES = 8


def _in_cross(x, y, c, half_len, thick):
    in_v = abs(x - c) <= thick / 2 and abs(y - c) <= half_len
    in_h = abs(y - c) <= thick / 2 and abs(x - c) <= half_len
    return in_v or in_h


def render(size):
    core = max(1.6, size * CORE)
    border = max(0.8, size * BORDER)
    inner_len = HALF_ARM * size - border
    outer_len = HALF_ARM * size
    outer_thick = core + 2 * border
    c = size / 2
    step = 1.0 / SUBSAMPLES
    samples = SUBSAMPLES * SUBSAMPLES
    pixels = bytearray(size * size * 4)
    for py in range(size):
        for px in range(size):
            white = black = 0
            for sy in range(SUBSAMPLES):
                y = py + (sy + 0.5) * step
                for sx in range(SUBSAMPLES):
                    x = px + (sx + 0.5) * step
                    if _in_cross(x, y, c, inner_len, core):
                        white += 1
                    elif _in_cross(x, y, c, outer_len, outer_thick):
                        black += 1
            covered = white + black
            if not covered:
                continue
            value = round(255 * white / samples)
            i = (py * size + px) * 4
            pixels[i] = pixels[i + 1] = pixels[i + 2] = value  # B, G, R (premultiplied)
            pixels[i + 3] = round(255 * covered / samples)
    return bytes(pixels)


def write_xcursor(path, images):
    header_size = 16
    data_offset = header_size + 12 * len(images)
    toc = []
    chunks = []
    offset = data_offset
    for size, pixels in images:
        toc.append(struct.pack("<III", 0xFFFD0002, size, offset))
        chunk = struct.pack(
            "<IIIIIIIII",
            36 + len(pixels), 0xFFFD0002, size, 1, size, size,
            size // 2, size // 2, 0,
        ) + pixels
        chunks.append(chunk)
        offset += len(chunk)
    blob = struct.pack("<4sIII", b"Xcur", header_size, 0x10000, len(images))
    blob += b"".join(toc) + b"".join(chunks)
    tmp = path + ".tmp"
    with open(tmp, "wb") as fh:
        fh.write(blob)
    os.replace(tmp, path)


def main():
    theme = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.icons/pluscursor")
    cursors = os.path.join(theme, "cursors")
    os.makedirs(cursors, exist_ok=True)
    write_xcursor(os.path.join(cursors, "left_ptr"), [(s, render(s)) for s in SIZES])
    for alias in ALIASES:
        link = os.path.join(cursors, alias)
        if not os.path.lexists(link):
            os.symlink("left_ptr", link)
    with open(os.path.join(theme, "index.theme"), "w") as fh:
        fh.write(
            "[Icon Theme]\n"
            "Name=PlusCursor\n"
            "Comment=Plus/crosshair cursor theme with black outline\n"
            "Directories=cursors\n\n"
            "[cursors]\n"
            "Size=24\n"
            "Context=Cursors\n"
        )


if __name__ == "__main__":
    main()
