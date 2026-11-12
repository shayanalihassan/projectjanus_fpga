#!/usr/bin/env python3
"""Checks that the level can be finished, using a model of game_top's game logic.

It copies, tick by tick, what game_top does every 1/60 s: walking, walls, the
camera, jumping, gravity, landing, the floor and the ceiling. Then it tries every
button combination from every reachable state, and reports:

  - which platforms the twins can stand on,
  - how far right they can get,
  - whether they can ever end up inside a wall (they must not).

The model does not read the SystemVerilog. If you change the level in
src/level_pkg.sv or the movement constants in src/game_top.sv, change the
matching numbers below too, then run:

    python3 sim/standalone/level_check.py

It takes a few seconds to a minute.
"""
from collections import deque

# --- Copied from game_top.sv ------------------------------------------------
BORDER, BLK, HALF_H, SCREEN_W = 10, 32, 400, 1280
X_STEP = 4                                    # walking speed, pixels per tick
GRAVITY, JUMP_V, MAX_FALL = 1, 15, 12         # pixels per tick (per tick)
CAM_LEFT, CAM_RIGHT = 400, 848
X_START = 40

# --- Copied from level_pkg.sv -----------------------------------------------
LEVEL_W = 3840
PLAT_TOPS = [280, 200, 120, 160, 200, 140, 220, 280, 200, 120, 180, 240]
# (half, left edge, right edge exclusive, top edge inside the half)
PLATFORMS = [(i % 2, 300 + 260 * i, 300 + 260 * i + 160, PLAT_TOPS[i]) for i in range(12)]
WALLS = [(1, 760, 784, 220), (0, 1800, 1824, 240), (1, 2840, 2864, 200)]

# --- Derived, as in game_top.sv ---------------------------------------------
X_MIN, X_MAX = BORDER, LEVEL_W - BORDER - BLK
FLOOR_Y, CEIL_Y = HALF_H - BORDER - BLK, BORDER
CAM_MAX = LEVEL_W - SCREEN_W


def tick(state, up=False, left=False, right=False):
    """One game tick. state = (x, y, vel_y, on_ground, cam_x)."""
    x, y, vy, on_ground, cam = state

    # Walking, stopped by walls in either half
    xn = x
    if left and x >= X_MIN + X_STEP:
        xn = x - X_STEP
    elif right and x <= X_MAX - X_STEP:
        xn = x + X_STEP
    for (_, x0, x1, top) in WALLS:
        if xn + BLK > x0 and xn < x1 and y + BLK > top:
            xn = x0 - BLK if xn > x else x1

    # Camera
    camn = cam
    if xn - camn > CAM_RIGHT:
        camn = xn - CAM_RIGHT
    if xn - camn < CAM_LEFT:
        camn = xn - CAM_LEFT
    camn = max(0, min(CAM_MAX, camn))

    # Jump or gravity
    if up and on_ground:
        vyn = -JUMP_V
    else:
        vyn = min(vy + GRAVITY, MAX_FALL)

    # Move, then land on any platform or wall top in either half
    yn = y + vyn
    landed = hit_ceiling = False
    if vyn > 0:
        for (_, x0, x1, top) in PLATFORMS + WALLS:
            if xn + BLK > x0 and xn < x1 and y + BLK <= top and yn + BLK >= top:
                yn = top - BLK
                landed = True
    if yn < CEIL_Y:
        yn, hit_ceiling = CEIL_Y, True
    if yn >= FLOOR_Y:
        yn, landed = FLOOR_Y, True

    return (xn, yn, 0 if (landed or hit_ceiling) else vyn, landed, camn)


def main():
    start = (X_START, FLOOR_Y, 0, True, 0)
    inputs = [dict(), dict(right=True), dict(left=True),
              dict(up=True), dict(up=True, right=True), dict(up=True, left=True)]
    seen, queue = {start}, deque([start])
    while queue:
        state = queue.popleft()
        for buttons in inputs:
            nxt = tick(state, **buttons)
            if nxt not in seen:
                seen.add(nxt)
                queue.append(nxt)

    stood_on = set()
    for (x, y, vy, on_ground, cam) in seen:
        for i, (_, x0, x1, top) in enumerate(PLATFORMS):
            if on_ground and y == top - BLK and x + BLK > x0 and x < x1:
                stood_on.add(i)
    inside_wall = [s for s in seen
                   if any(s[0] + BLK > x0 and s[0] < x1 and s[1] + BLK > top
                          for (_, x0, x1, top) in WALLS)]
    furthest = max(s[0] for s in seen)

    print(f"{len(seen)} reachable states")
    print(f"platforms the twins can stand on: {sorted(stood_on)} of {list(range(len(PLATFORMS)))}")
    print(f"furthest right: x = {furthest} (the end of the level is x = {X_MAX - 2})")
    print(f"states inside a wall: {len(inside_wall)}")
    ok = len(stood_on) == len(PLATFORMS) and furthest >= X_MAX - 2 and not inside_wall
    print("level_check: PASS" if ok else "level_check: FAIL")


if __name__ == "__main__":
    main()
