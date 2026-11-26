#!/usr/bin/env python3
"""Draws the platform and wall tiles in code and writes the tile memory.

The tiles are original pixel art made by this script (no outside art):
  past half:   platforms = red brick,    walls = dark brick
  future half: platforms = steel panel,  walls = dark steel

Each tile is 32 x 32, in the board's 12-bit colours (RGB444). The memory has
2048 words of 24 bits: word = {wall colour, platform colour} for one spot, at
address half*1024 + row*32 + column (half 0 = past, 1 = future).

Writes, next to this script: tiles.mem (for $readmemh), tiles.coe (the course's
Block Memory Generator format), art/tiles.png and preview/tiles.png.

Usage: python3 sprites/make_tiles.py
"""
import random
from pathlib import Path
from PIL import Image

def q(c):  # snap to RGB444, the colours the board can show
    return tuple(round(v * 15 / 255) * 17 for v in c)

def shade(c, d):
    return tuple(max(0, min(255, v + d)) for v in c)

def brick(base, mortar, seed):
    rnd = random.Random(seed)
    im = Image.new("RGB", (32, 32), q(mortar)); px = im.load()
    for row in range(4):                       # 4 rows of 8-pixel-tall bricks
        y0 = row * 8
        off = 0 if row % 2 == 0 else 8
        for b in range(-1, 3):
            x0 = b * 16 + off
            tone = rnd.randint(-18, 18)
            for y in range(y0, y0 + 7):        # bottom line is mortar
                for x in range(x0, x0 + 15):   # right column is mortar
                    if 0 <= x < 32:
                        c = shade(base, tone + rnd.randint(-8, 8))
                        if y == y0: c = shade(c, 28)          # lit top edge
                        if y == y0 + 6: c = shade(c, -30)     # shadowed bottom
                        px[x, y] = q(c)
    return im

def stone(base, gap, seed):
    rnd = random.Random(seed)
    im = Image.new("RGB", (32, 32), q(gap)); px = im.load()
    # irregular blocks: rows of random-width stones
    y = 0
    for h in (11, 10, 11):
        x = rnd.randint(-8, 0)
        while x < 32:
            w = rnd.randint(9, 15)
            tone = rnd.randint(-20, 20)
            for yy in range(y, y + h - 1):
                for xx in range(x, x + w - 1):
                    if 0 <= xx < 32:
                        # round the corners
                        corner = (xx in (x, x + w - 2)) and (yy in (y, y + h - 2))
                        if corner: continue
                        c = shade(base, tone + rnd.randint(-10, 10))
                        if yy == y or xx == x: c = shade(c, 25)
                        if yy == y + h - 2 or xx == x + w - 2: c = shade(c, -30)
                        px[xx % 32, yy] = q(c)
            x += w
        y += h
    return im

def metal(base, seed, glow):
    rnd = random.Random(seed)
    im = Image.new("RGB", (32, 32)); px = im.load()
    for y in range(32):
        for x in range(32):
            c = shade(base, rnd.randint(-4, 4))
            if x % 16 == 0 or y % 16 == 0: c = shade(base, 35)       # panel edge, lit
            if x % 16 == 15 or y % 16 == 15: c = shade(base, -40)    # panel edge, shadow
            px[x, y] = q(c)
    for cx, cy in ((3, 3), (12, 3), (3, 12), (12, 12)):              # rivets
        for dx, dy in ((0, 0), (16, 0), (0, 16), (16, 16)):
            px[cx + dx, cy + dy] = q(shade(base, 60))
            px[cx + dx + 1, cy + dy + 1] = q(shade(base, -50))
    for x in range(4, 12): px[x + 16, 7] = q(glow); px[x, 23] = q(glow)  # light strips
    return im

def tech_block(base, seed, glow):
    rnd = random.Random(seed)
    im = Image.new("RGB", (32, 32), q(shade(base, -45))); px = im.load()
    for y in range(1, 31):
        for x in range(1, 31):
            c = shade(base, rnd.randint(-5, 5))
            if y < 3 or x < 3: c = shade(base, 30)
            if y > 28 or x > 28: c = shade(base, -30)
            px[x, y] = q(c)
    for i in range(6, 26):   # diagonal hazard-ish glowing groove
        px[i, 15] = q(glow); px[i, 16] = q(shade(glow, -60))
    for y in (8, 23):
        for x in range(8, 24, 4): px[x, y] = q(shade(base, -40))
    return im


def rgb444(c):
    r, g, b = (round(v * 15 / 255) for v in c)
    return (r << 8) | (g << 4) | b


def main():
    here = Path(__file__).resolve().parent
    past_plat = brick((168, 64, 40), (60, 48, 40), 1)
    past_wall = brick((110, 60, 55), (40, 30, 30), 3)
    fut_plat = metal((96, 104, 120), 7, (64, 224, 255))
    fut_wall = metal((56, 60, 76), 8, (255, 96, 200))

    words = []
    for wall, plat in ((past_wall, past_plat), (fut_wall, fut_plat)):
        w, p = wall.load(), plat.load()
        for row in range(32):
            for col in range(32):
                words.append((rgb444(w[col, row]) << 12) | rgb444(p[col, row]))

    (here / "tiles.mem").write_text("".join(f"{v:06X}\n" for v in words))
    (here / "tiles.coe").write_text(
        "memory_initialization_radix=16;\nmemory_initialization_vector=\n"
        + ",\n".join(f"{v:06X}" for v in words) + ";\n")

    strip = Image.new("RGB", (128, 32))
    for i, t in enumerate((past_plat, past_wall, fut_plat, fut_wall)):
        strip.paste(t, (i * 32, 0))
    (here / "art").mkdir(exist_ok=True)
    (here / "preview").mkdir(exist_ok=True)
    strip.save(here / "art" / "tiles.png")
    strip.resize((512, 128), Image.NEAREST).save(here / "preview" / "tiles.png")
    print(f"tiles: {len(words)} words of 24 bits ({len(words) * 24} bits)")


if __name__ == "__main__":
    main()
