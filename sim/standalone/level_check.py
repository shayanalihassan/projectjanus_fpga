#!/usr/bin/env python3
"""Checks that the level can be finished, using a model of game_top's game logic.

It reads the level straight from src/level_pkg.sv, then copies, tick by tick,
what game_top does every 1/60 s: walking, collisions with platforms and walls
from every side, jumping, gravity, the floor and the ceiling. Then it tries every
button combination from every reachable state, and reports:

  - which platforms and walls the twins can stand on,
  - whether they can reach the end of the level, and the fastest possible time,
  - whether they can ever end up inside a solid (they must not),
  - whether every enemy stands on something in its own half, and is not inside a solid.

Enemies, projectiles and knockback are not modelled. Enemies are not solid and
can always be shot, so they cannot block the way; what this checks is whether
the platforms and walls leave a path through the level.

The movement constants below are copied from src/game_top.sv: if you change
them there, change them here too. Then run:

    python3 sim/standalone/level_check.py

It takes a few seconds.
"""
import pathlib
import re
import sys
from collections import deque

# --- Copied from game_top.sv ------------------------------------------------
BORDER, BLK, HALF_H = 10, 64, 400   # BLK_SIZE: twins drawn twice as big
ENEMY = 64                                    # ENEMY_W and ENEMY_H in level_pkg.sv
X_STEP = 4                                    # walking speed, pixels per tick
GRAVITY, JUMP_V, MAX_FALL = 1, 15, 12         # pixels per tick (per tick)
X_START = 40

# --- Read from level_pkg.sv ---------------------------------------------------
NAMES = {"PLATFORM": 0, "WALL": 1, "TOP": 0, "BOTTOM": 1, "BOTH": 2}
PKG = pathlib.Path(__file__).resolve().parents[2] / "src" / "level_pkg.sv"


def read_level():
    text = PKG.read_text()
    level_w = int(re.search(r"localparam int LEVEL_W\s*=\s*(\d+)", text).group(1))
    solid_part = text[text.index("function automatic logic [63:0] solid("):]
    solid_part = solid_part[:solid_part.index("endfunction")]
    enemy_part = text[text.index("function automatic logic [63:0] enemy("):]
    enemy_part = enemy_part[:enemy_part.index("endfunction")]

    solids = []
    for m in re.finditer(r"^\s*(\d+):\s*return rect\((\w+),\s*(\w+),\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+)\);"
                         r"\s*(?://\s*(.*))?$", solid_part, re.M):
        i, kind, half, x, y, w, h, note = m.groups()
        solids.append((NAMES[kind], NAMES[half], int(x), int(y), int(x) + int(w), int(y) + int(h), note or ""))
    enemies = []
    for m in re.finditer(r"^\s*(\d+):\s*return at\((\w+),\s*(\d+),\s*(\d+)\);\s*(?://\s*(.*))?$", enemy_part, re.M):
        i, half, x, y, note = m.groups()
        enemies.append((NAMES[half], int(x), int(y), note or ""))

    num_solid = int(re.search(r"localparam int NUM_SOLID\s*=\s*(\d+)", text).group(1))
    num_enemy = int(re.search(r"localparam int NUM_ENEMY\s*=\s*(\d+)", text).group(1))
    if len(solids) != num_solid or len(enemies) != num_enemy:
        sys.exit(f"read {len(solids)} solids and {len(enemies)} enemies, but level_pkg.sv says "
                 f"NUM_SOLID = {num_solid} and NUM_ENEMY = {num_enemy}")
    return level_w, solids, enemies


LEVEL_W, SOLIDS, ENEMIES = read_level()

# --- Derived, as in game_top.sv ---------------------------------------------
X_MIN, X_MAX = BORDER, LEVEL_W - BORDER - BLK
FLOOR_Y, CEIL_Y = HALF_H - BORDER - BLK, BORDER
BOXES = [(x0, y0, x1, y1) for (_, _, x0, y0, x1, y1, _) in SOLIDS]


def tick(state, up=False, left=False, right=False):
    """One game tick. state = (x, y, vel_y, on_ground)."""
    x, y, vy, on_ground = state

    # Walking, stopped by the side of any solid in either half
    xn = x
    if left and x >= X_MIN + X_STEP:
        xn = x - X_STEP
    elif right and x <= X_MAX - X_STEP:
        xn = x + X_STEP
    for (x0, y0, x1, y1) in BOXES:
        if xn + BLK > x0 and xn < x1 and y + BLK > y0 and y < y1:
            xn = x0 - BLK if xn > x else x1

    # Jump or gravity
    if up and on_ground:
        vyn = -JUMP_V
    else:
        vyn = min(vy + GRAVITY, MAX_FALL)

    # Move, then land on the top of a solid, or bump into the underside of one
    yn = y + vyn
    landed = hit_ceiling = False
    if vyn > 0:
        for (x0, y0, x1, y1) in BOXES:
            if xn + BLK > x0 and xn < x1 and y + BLK <= y0 and yn + BLK >= y0:
                yn = y0 - BLK
                landed = True
    elif vyn < 0:
        for (x0, y0, x1, y1) in BOXES:
            if xn + BLK > x0 and xn < x1 and y >= y1 and yn < y1:
                yn = y1
                hit_ceiling = True
    if yn < CEIL_Y:
        yn, hit_ceiling = CEIL_Y, True
    if yn >= FLOOR_Y:
        yn, landed = FLOOR_Y, True

    return (xn, yn, 0 if (landed or hit_ceiling) else vyn, landed)


def main():
    errors = []

    for j, (half, ex, ey, note) in enumerate(ENEMIES):
        in_half = [s for s in SOLIDS if s[1] in (half, 2)]
        standing = ey + ENEMY == HALF_H - BORDER or any(
            y0 == ey + ENEMY and x0 < ex + ENEMY and x1 > ex for (_, _, x0, y0, x1, y1, _) in in_half)
        inside = any(x0 < ex + ENEMY and x1 > ex and y0 < ey + ENEMY and y1 > ey for (_, _, x0, y0, x1, y1, _) in in_half)
        if not standing:
            errors.append(f"enemy {j} ({note}) is not standing on anything")
        if inside:
            errors.append(f"enemy {j} ({note}) is inside a solid")

    inputs = [dict(), dict(right=True), dict(left=True),
              dict(up=True), dict(up=True, right=True), dict(up=True, left=True)]
    start = (X_START, FLOOR_Y, 0, True)
    ticks = {start: 0}
    queue = deque([start])
    while queue:
        state = queue.popleft()
        for buttons in inputs:
            nxt = tick(state, **buttons)
            if nxt not in ticks:
                ticks[nxt] = ticks[state] + 1
                queue.append(nxt)

    stood_on = set()
    for (x, y, vy, on_ground) in ticks:
        if on_ground:
            for i, (x0, y0, x1, y1) in enumerate(BOXES):
                if y == y0 - BLK and x + BLK > x0 and x < x1:
                    stood_on.add(i)
    inside_solid = [s for s in ticks
                    if any(s[0] + BLK > x0 and s[0] < x1 and s[1] + BLK > y0 and s[1] < y1 for (x0, y0, x1, y1) in BOXES)]
    furthest = max(s[0] for s in ticks)
    at_end = [ticks[s] for s in ticks if s[0] >= X_MAX - 2]

    print(f"{len(SOLIDS)} platforms and walls, {len(ENEMIES)} enemies, {len(ticks)} reachable states")
    never = [f"{i} ({SOLIDS[i][6]})" for i, s in enumerate(SOLIDS) if s[0] == 0 and i not in stood_on]
    print("platforms the twins can never stand on:", ", ".join(never) if never else "none")
    unused = [f"{i} ({SOLIDS[i][6]})" for i, s in enumerate(SOLIDS) if s[0] == 1 and i not in stood_on]
    print("walls the twins can never stand on (fine for ceilings):", ", ".join(unused) if unused else "none")
    print(f"furthest right: x = {furthest} (the end of the level is x = {X_MAX - 2})")
    if at_end:
        print(f"fastest possible finish, ignoring enemies: {min(at_end)} ticks = {min(at_end) / 60:.1f} s")
    print(f"states inside a solid: {len(inside_solid)}")
    for e in errors:
        print("ERROR:", e)

    ok = not never and furthest >= X_MAX - 2 and not inside_solid and not errors
    print("level_check: PASS" if ok else "level_check: FAIL")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
