#!/usr/bin/env python3
"""Converts sprite sheets (PNG) into ROM files for the FPGA.

For each ROM, it cuts the chosen frames out of the sheets, fits each one into a
32 x 32 box (feet on the bottom row), reduces the colours to 12 bits (4 bits
each of red, green and blue, which is all the Nexys A7's VGA port has), and
marks see-through pixels with one reserved colour, TRANSPARENT.

It writes, for each ROM:
  <name>.mem   one 12-bit hex colour per line, for $readmemh (simulation and Vivado)
  <name>.coe   the same data in the course's .coe format, for the Block Memory Generator
  <name>.txt   which frame number is which animation
and a preview PNG showing every frame as it will look on the board.

Frames are stored one after another, each row by row (as in the course's
sprite guide), so pixel (x, y) of frame f is at address f*W*H + y*W + x, where
W x H is the frame size: 32 x 32, or 32 x 16 for the projectile.

Usage, from the repository folder:
    python3 sprites/sprite_convert.py
It reads the sheets in sprites/art/ and writes the ROM files into sprites/,
and the previews into sprites/preview/. Run it again after changing any art or
the frame lists below, then commit the new .mem and .coe files.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np

SIZE = 32            # default frame size
TRANSPARENT = 0xF0F   # magenta: never drawn

# --- Which frames go into which ROM ----------------------------------------
# Each frame: (sheet, cell size, row, column, x offset, y offset). The 32 x 32
# box is cut from the cell at (x offset, y offset), so the feet land on the
# bottom row and the body sits in the middle, the same for every frame.
SCI = ("SCI_FI_CHARACTER.png", 32)
ALN = ("alien_knight.png", 32)
DET = ("DETECTIVE.png", 48)
NYP = ("NYPD_Detective.png", 48)

def frames(sheet, row, cols, dx=0, dy=0):
    return [(sheet, row, c, dx, dy) for c in cols]

def files(names):
    """Frames that are separate image files, lined up on their right edge (the
    front of a projectile flying right) and centred vertically."""
    return [(("file:" + n, 0), 0, 0, 0, 0) for n in names]

ROMS = {
    # The twins: the past twin (top half) and the future twin (bottom half).
    "player": {
        "past_idle":  frames(DET, 0, range(4), 7, 16),
        "past_run":   frames(DET, 1, range(6), 7, 16),
        "past_shoot": frames(DET, 2, range(3), 7, 16),
        "past_jump":  frames(DET, 3, [0], 7, 9),
        "future_idle":  frames(SCI, 1, range(4)),
        "future_run":   frames(SCI, 2, range(6)),
        "future_shoot": frames(SCI, 8, [0, 1]),
        "future_jump":  frames(SCI, 4, [1], 0, 1),
    },
    # Enemies: alien knights in the future, a rival detective in the past
    "enemy": {
        "future_idle": frames(ALN, 0, range(4)),
        "past_idle":   frames(NYP, 0, range(4), 7, 16),
    },
    # The projectile: an 8-frame fireball, 32 x 16, flying right
    "bullet": {
        "fly": files([f"bullet_{i}.png" for i in range(1, 9)]),
    },
}
FRAME = {"bullet": (32, 16)}   # (width, height); others are SIZE x SIZE

def load(folder, name):
    return np.array(Image.open(folder / name.removeprefix("file:")).convert("RGBA"))

def cut(sheets, sheet, row, col, dx, dy, w=SIZE, h=SIZE):
    name, cell = sheet
    a = sheets[name]
    out = np.zeros((h, w, 4), np.uint8)
    if name.startswith("file:"):
        # Right-align (keep the front), centre vertically, trim what does not fit
        src = a[:, -w:] if a.shape[1] > w else a
        y = (h - src.shape[0]) // 2
        sy = max(-y, 0)
        src = src[sy:sy + h]
        out[max(y, 0):max(y, 0) + src.shape[0], w - src.shape[1]:] = src
        return out
    x0, y0 = col * cell + dx, row * cell + dy
    src = a[max(y0, 0):y0 + h, x0:x0 + w]
    out[max(-y0, 0):max(-y0, 0) + src.shape[0], :src.shape[1]] = src
    return out

def to12(rgba):
    """One 12-bit colour per pixel; see-through pixels become TRANSPARENT."""
    q = np.round(rgba[:, :, :3].astype(float) * 15 / 255).astype(int)
    c = (q[:, :, 0] << 8) | (q[:, :, 1] << 4) | q[:, :, 2]
    c[c == TRANSPARENT] = TRANSPARENT - 1        # a real pixel must never be "see-through"
    c[rgba[:, :, 3] < 128] = TRANSPARENT
    return c

def from12(c):
    rgb = np.stack([(c >> 8) & 15, (c >> 4) & 15, c & 15], -1) * 17
    alpha = np.where(c == TRANSPARENT, 0, 255)[..., None]
    return np.concatenate([rgb, alpha], -1).astype(np.uint8)

def main(src, dst):
    src, dst = Path(src), Path(dst)
    dst.mkdir(parents=True, exist_ok=True)
    sheets = {n: load(src, n) for n in {s[0] for r in ROMS.values() for a in r.values() for s, *_ in a}}
    for rom, anims in ROMS.items():
        w, h = FRAME.get(rom, (SIZE, SIZE))
        words, index, previews = [], [], []
        for anim, fl in anims.items():
            first = len(words) // (w * h)
            for (sheet, row, col, dx, dy) in fl:
                c = to12(cut(sheets, sheet, row, col, dx, dy, w, h))
                words.extend(int(v) for v in c.flatten())
                previews.append((anim, from12(c)))
            index.append(f"{anim:14s} frames {first}-{first + len(fl) - 1}")
        (dst / f"{rom}.mem").write_text("\n".join(f"{w:03X}" for w in words) + "\n")
        (dst / f"{rom}.coe").write_text(
            f";{rom}: {len(words) // (w * h)} frames of {w}x{h}, row by row, 12-bit RGB, F0F = transparent\n"
            "memory_initialization_radix=16;\nmemory_initialization_vector=\n"
            + ",\n".join(f"{w:03X}" for w in words) + ";\n")
        (dst / f"{rom}.txt").write_text("\n".join(index) + "\n")
        # Preview: every frame at 4x on the game's navy background
        scale, cols = 4, 8
        n = len(previews)
        rows = (n + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * (w * scale + 8), rows * (h * scale + 22)), (17, 34, 85, 255))
        d = ImageDraw.Draw(sheet)
        for i, (anim, px) in enumerate(previews):
            x, y = (i % cols) * (w * scale + 8), (i // cols) * (h * scale + 22)
            im = Image.fromarray(px).resize((w * scale, h * scale), Image.NEAREST)
            sheet.alpha_composite(im, (x + 4, y + 18))
            d.text((x + 4, y + 3), f"{i} {anim}", fill=(255, 255, 0, 255))
        (dst / "preview").mkdir(exist_ok=True)
        sheet.save(dst / "preview" / f"{rom}.png")
        print(f"{rom}: {len(words) // (w * h)} frames of {w}x{h}, {len(words)} words, {len(words) * 12} bits")
        print("  " + "\n  ".join(index))

if __name__ == "__main__":
    here = Path(__file__).resolve().parent
    main(sys.argv[1] if len(sys.argv) > 1 else here / "art",
         sys.argv[2] if len(sys.argv) > 2 else here)
