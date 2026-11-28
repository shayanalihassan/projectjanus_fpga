#!/usr/bin/env python3
"""Draws the two backgrounds in code and writes the background memory.

The backgrounds are original pixel art made by this script (no outside art):
  past half:   a city skyline at dusk, with a setting sun and lit windows
  future half: a neon city at night, with stars and a ringed planet

Each is 256 x 100 pixels, drawn 4 times as big on screen (1024 x 400), and
repeats seamlessly from left to right, so it can scroll forever. Colours are
the board's 12-bit colours (RGB444); smooth sky gradients are dithered (a
fixed checkerboard-like pattern of the two nearest colours) to hide banding.

The memory has 65536 words of 12 bits, at address half*32768 + row*256 + column
(half 0 = past, 1 = future; rows 100-127 are unused and black).

Writes, next to this script: backgrounds.mem (for $readmemh), backgrounds.coe
(the course's Block Memory Generator format), art/backgrounds.png and
preview/backgrounds.png.

Usage: python3 sprites/make_backgrounds.py
"""
import math
import random
from pathlib import Path
from PIL import Image

W, H = 256, 100
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def q4(v, x, y):
    """One 0-255 channel to 0-15, dithered by the 4x4 Bayer pattern."""
    t = (BAYER[y % 4][x % 4] + 0.5) / 16
    return max(0, min(15, int(v * 15 / 255 + t)))


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def sky(img, stops):
    """Vertical gradient through (row, colour) stops."""
    for y in range(H):
        for k in range(len(stops) - 1):
            (y0, c0), (y1, c1) = stops[k], stops[k + 1]
            if y0 <= y <= y1:
                c = lerp(c0, c1, (y - y0) / max(1, y1 - y0))
                break
        for x in range(W):
            img[x][y] = c


def disc(img, cx, cy, r, colour, glow=None):
    for y in range(H):
        for x in range(W):
            d = math.hypot(x - cx, y - cy)
            if d <= r:
                img[x][y] = colour
            elif glow and d <= r + glow[0]:
                img[x][y] = lerp(img[x][y], glow[1], 0.5 * (1 - (d - r) / glow[0]))


def skyline(img, rnd, base_y, min_h, max_h, min_w, max_w, colour, window=None,
            window_chance=0.0, roofs=False, antenna=0.0, edge=None):
    """Buildings side by side across the whole width; positions wrap around."""
    x = rnd.randrange(W)
    end = x + W
    while x < end:
        w = rnd.randint(min_w, max_w)
        h = rnd.randint(min_h, max_h)
        top = base_y - h
        for xx in range(x, min(x + w, end)):
            for yy in range(top, H):
                img[xx % W][yy] = colour
        if roofs and rnd.random() < 0.4 and w >= 6:            # pointed roof
            for k in range(w // 2):
                for xx in range(x + k, x + w - k):
                    if top - k - 1 >= 0 and xx < end:
                        img[xx % W][top - k - 1] = colour
        if antenna and rnd.random() < antenna:                 # antenna with a light
            ax = x + w // 2
            for yy in range(max(0, top - 6), top):
                img[ax % W][yy] = colour
            img[ax % W][max(0, top - 7)] = (255, 60, 60)
        if edge:                                               # neon edge on the roof
            for xx in range(x, min(x + w, end)):
                img[xx % W][top] = edge
        if window:
            for yy in range(top + 2, H - 1, 3):
                for xx in range(x + 1, min(x + w - 1, end), 2):
                    if rnd.random() < window_chance:
                        img[xx % W][yy] = window if not callable(window) else window(rnd)
        x += w + rnd.randint(0, 2)


def past():
    rnd = random.Random(11)
    img = [[(0, 0, 0)] * H for _ in range(W)]
    sky(img, [(0, (34, 30, 80)), (35, (110, 60, 120)), (62, (235, 120, 70)), (99, (250, 170, 90))])
    disc(img, 176, 58, 11, (255, 220, 120), glow=(8, (255, 190, 110)))
    for cy, cx, ln in ((14, 30, 40), (20, 120, 30), (26, 210, 46), (40, 70, 28)):   # thin clouds
        for k in range(ln):
            for dy in (0, 1):
                xx = (cx + k) % W
                img[xx][cy + dy] = lerp(img[xx][cy + dy], (250, 180, 170), 0.55 if dy == 0 else 0.3)
    skyline(img, rnd, 100, 26, 48, 6, 14, (96, 62, 96), roofs=True)                 # far, hazy
    skyline(img, rnd, 100, 12, 32, 8, 18, (58, 38, 62), roofs=True,
            window=(250, 200, 110), window_chance=0.25)                              # near, lit windows
    return img


def future():
    rnd = random.Random(23)
    img = [[(0, 0, 0)] * H for _ in range(W)]
    sky(img, [(0, (6, 6, 28)), (50, (30, 14, 70)), (99, (110, 30, 120))])
    for _ in range(90):                                                               # stars
        x, y = rnd.randrange(W), rnd.randrange(60)
        img[x][y] = (230, 230, 255) if rnd.random() < 0.7 else (150, 200, 255)
    disc(img, 64, 22, 13, (120, 190, 220), glow=(4, (90, 140, 220)))                  # planet
    for k in range(400):                                                              # its ring:
        t = 2 * math.pi * k / 400                                                     # a tilted ellipse,
        x = 64 + 24 * math.cos(t)                                                     # hidden behind the
        y = 22 + 5 * math.sin(t) + 0.25 * (x - 64)                                    # planet at the back
        if math.sin(t) < 0 and math.hypot(x - 64, y - 22) <= 13:
            continue
        img[int(round(x))][int(round(y))] = (220, 200, 255)
    skyline(img, rnd, 100, 40, 70, 5, 10, (40, 22, 80), antenna=0.5)                 # far towers
    neon = lambda r: (80, 240, 255) if r.random() < 0.6 else (255, 80, 220)
    skyline(img, rnd, 100, 18, 44, 7, 14, (18, 12, 40), window=neon, window_chance=0.3,
            edge=(255, 80, 220))                                                      # near towers
    return img


def main():
    here = Path(__file__).resolve().parent
    words = [0] * 65536
    pics = []
    for half, img in enumerate((past(), future())):
        pic = Image.new("RGB", (W, H))
        for y in range(H):
            for x in range(W):
                r, g, b = (q4(v, x, y) for v in img[x][y])
                words[half * 32768 + y * 256 + x] = (r << 8) | (g << 4) | b
                pic.putpixel((x, y), (r * 17, g * 17, b * 17))
        pics.append(pic)

    (here / "backgrounds.mem").write_text("".join(f"{v:03X}\n" for v in words))
    (here / "backgrounds.coe").write_text(
        "memory_initialization_radix=16;\nmemory_initialization_vector=\n"
        + ",\n".join(f"{v:03X}" for v in words) + ";\n")

    both = Image.new("RGB", (W, 2 * H + 4), (255, 255, 255))
    both.paste(pics[0], (0, 0))
    both.paste(pics[1], (0, H + 4))
    (here / "art").mkdir(exist_ok=True)
    (here / "preview").mkdir(exist_ok=True)
    both.save(here / "art" / "backgrounds.png")
    both.resize((W * 4, (2 * H + 4) * 4), Image.NEAREST).save(here / "preview" / "backgrounds.png")
    print(f"backgrounds: {len(words)} words of 12 bits ({len(words) * 12} bits)")


if __name__ == "__main__":
    main()
