# Project Janus A7 (working title)

A game written in SystemVerilog for the **Digilent Nexys A7** FPGA board, as the class project for CS256 (Computer Architecture). It is a simplified remake of an earlier game of mine, *Project Janus*, and recreates the idea behind the Nintendo DS game *Chronos Twins*: one player who exists in two points in time at once. See [the game concept](#game-concept).

**Current stage: a playable level with platforms, walls, gravity and scrolling.** The design drives a 1280×800 @ 60 Hz VGA signal split into two 1280×400 halves. A twin (an orange 32×32 block) appears at the same spot in each half. Left and right walk, up jumps, and gravity pulls the twins down. The level is three screens wide (3840 pixels), with 12 grey platforms that alternate between the halves and 3 brown walls. The twins land on a platform or wall in **either** half, so one twin can stand on thin air, and a wall in either half stops both. A camera scrolls the level smoothly to keep the twins near the middle of the screen; the white frame stays fixed while the level slides behind it. The centre button returns them to the start. Enemies, projectiles and sprites come next.

| Check | Status |
| --- | --- |
| All testbenches pass in Icarus Verilog and Verilator | Done for the current stage |
| Every level platform reachable, the end of the level reachable, never stuck inside a wall | Done: `sim/standalone/level_check.py` |
| 51 injected bugs all caught by the testbenches | Done: `sim/standalone/mutation_test.py` |
| Maps to Xilinx 7-series cells in Yosys | Checked at the first stage; not re-run since |
| Testbenches pass in Vivado's behavioural simulator | Checked at the first stage; the testbenches have changed since and have not been re-run in Vivado |
| Builds in Vivado and meets timing | Done for the current stage: Vivado 2020.2, Nexys A7-100T, WNS +8.1 ns |
| Test on the board | Done for the current stage: plays as in the interactive simulator, at the full 60 Hz |

## Contents

- [Game concept](#game-concept)
- [Contributions](#contributions)
- [Handover: where things stand](#handover-where-things-stand)
- [Repository layout](#repository-layout)
- [How the design works](#how-the-design-works)
- [How the game works: level, physics, camera and drawing](#how-the-game-works-level-physics-camera-and-drawing)
- [The modules](#the-modules)
- [How the design is tested](#how-the-design-is-tested)
- [Vivado setup](#vivado-setup)
- [Running the behavioural simulations](#running-the-behavioural-simulations)
- [Generating the bitstream and testing on the board](#generating-the-bitstream-and-testing-on-the-board)
- [Viewing the circuit](#viewing-the-circuit)
- [Troubleshooting](#troubleshooting)
- [Simulating without Vivado](#simulating-without-vivado)
- [Design notes and known limitations](#design-notes-and-known-limitations)

## Game concept

> This section describes the game as the project owners have explained it. Anything listed under [Not decided yet](#not-decided-yet) still needs a decision from the owners, so please do not treat suggestions here as settled.

### Inspiration

*Project Janus A7* is a simple recreation of [*Chronos Twins*](https://www.nintendoworldreport.com/game/1369/chronos-twins-nintendo-ds), a 2D platformer for the Nintendo DS, released in Europe in 2007 and developed by EnjoyUp Games. The DS has two screens, and the game used them to show the same player at two different points in time simultaneously.

### The twin mechanic

- **Two halves, two times.** The screen is split into a top half and a bottom half. Each half shows the same level at a different point in time, so each has its own platforms, walls and enemies.
- **One player, two bodies.** A copy of the player, a *twin*, appears in each half. The same buttons control both, and they always move together.
- **Locked physics.** The twins share a single physical state: they are always at the same position within their own half, and move with the same velocity.
- **What one twin hits, both feel.** If either twin runs into a wall, both stop, even if the other has nothing in front of it. If either twin lands on a platform, both stop falling, even if the other is left standing in mid-air.

**The challenge** is that neither half makes sense on its own. One half might show the player standing on nothing; the other half explains why. To get through a level, the player has to watch both halves at once.

The current level is built around this. Its platforms alternate between the top and the bottom half, so each half on its own is a row of impossible gaps, but together they form a path. Its walls are too tall to jump over from the floor, so the only way past them is along that path.

### Combat

- The player can fire a **projectile** that travels horizontally across the screen.
- **Enemies are static.** They die when hit by a projectile.
- If the player runs into an enemy, the player **loses health**.

None of this is built yet.

### How this maps to hardware

These follow from the mechanic, and guide the design:

- **One position, not two.** The player's position and velocity are a single set of registers. Each half draws the player at that same position, offset into its own half. Two independent players that are kept in step would be more work and more error-prone.
- **Collisions combine both halves.** A point counts as solid for the player if it is solid in the top half **or** the bottom half, at the same position within the half. That single rule produces both the wall behaviour and the platform behaviour above.
- **Each half is 1280 × 400 pixels.** `drawcon` can tell which half it is drawing from `draw_y`, and the position within that half is `draw_y` for the top and `draw_y - 400` for the bottom.

### Not decided yet

The owners have yet to decide:

- **Controls:** up jumps, left and right walk, centre restarts. Which button fires is still open (down is free).
- **Projectiles:** do both twins fire? Does a projectile only affect enemies in its own half?
- **Enemies:** does an enemy exist in only one half, and can only the twin in that half collide with it?
- **Health:** is it shared? How is it shown, for example on screen, or using the board's LEDs or 7-segment display? And what happens when it runs out?
- **Levels:** the level now scrolls and is three screens wide. Still open: what counts as finishing it, and whether there is more than one level.
- **Movement:** the current values (walking 4 px per tick, jump speed 15, gravity 1, falling speed capped at 12) feel reasonable but have not been tuned much. They are all constants at the top of `game_top.sv`.
- **Graphics:** which sprites to use, and where they come from.

### How the game covers the demo marking scheme

| Group Demo criterion (marks) | How the game covers it |
| --- | --- |
| User control of a moving object, respecting screen boundaries (2.5) | Done: the twins walk, jump and fall, and stay inside the frame and the level |
| A map or multiple objects, and interactions between them such as collisions (2.5) | Mostly done: a scrolling three-screen map with platforms and walls, and the twin collision rule. Enemies and projectiles will add more interactions |
| Extra features using other board inputs and outputs (2) | Not started. Showing health on the LEDs or 7-segment display is one option |
| Use of sprites from a memory block (2) | Not started: see `classproject/sprites/README.md` in the course material |
| Creative design ideas (1) | The twin mechanic itself |

### Notes for contributors and coding agents

- **Keep the handout's structure.** We are graded on following the course's structure. Keep `vga_out` as it is, keep all of `drawcon` combinational, and run game logic on the ~60 Hz `gameclk` in `game_top`. The handout allows moving game logic into its own module if that helps. Keep the handout's names, such as `curr_x`, `draw_r` and `blkpos_x`, wherever they still apply.
- **Keep the tests working.** Update the testbenches in `sim/` along with the code, and make sure `sim/standalone/run_sims.sh` passes. Add matching bugs to `sim/standalone/mutation_test.py` for new logic. If you change the level or the movement constants, update and run `sim/standalone/level_check.py`. If you add a top-level input, also add a key for it in `sim/standalone/live/live_main.cpp`.
- **Icarus Verilog limits:** inside `always_comb` and `always_ff`, Icarus cannot handle bit-slices of a vector, such as `world_x[5:1]`, in a condition. Put them in an `assign` outside the block instead. It also cannot `force` the arguments of an `automatic` task.
- **Keep this README current**, including the status table and the list below.
- **Record what you did** in [Contributions](#contributions), because the written reports are individual, and each of us has to explain our own part.

## Contributions

| Work | By |
| --- | --- |
| VGA output, drawing logic, moving block, testbenches, interactive simulator, this README's first version | shayanalihassan, with Claude Code (an AI coding assistant) |
| Split screen with twins; platforms, gravity, jumping and the shared landing rule; three-screen level with a scrolling camera; walls; level check script; updated tests; this README's game-logic sections; first board test of the full game | YousefAlkhunaizi123, with Claude (an AI assistant) |

## Handover: where things stand

**Working and tested on the board:** everything in [Current stage](#project-janus-a7-working-title). All the tests pass, every platform can be reached, and timing is met with a large margin (WNS +8.1 ns on an 11.98 ns pixel clock).

**Suggested next steps**, roughly in order:

1. **Enemies and projectiles.** Enemies can be stored like platforms and walls in `level_pkg.sv`, with a half, a position and a size, plus an "alive" register per enemy in `game_top`. A projectile needs its own position registers, launched from the twins' position when the fire button is pressed. See the open questions in [Not decided yet](#not-decided-yet).
2. **Health** on the LEDs or the 7-segment display. This also earns the "extra board I/O" marks.
3. **Sprites** from block RAM in place of the orange squares. Reading a block RAM takes a clock cycle, so `hsync`, `vsync` and the visible signal will need delaying by one cycle to stay aligned. See [Other notes](#other-notes).

**Things to know before building:**

- `src/level_pkg.sv` must be added to the Vivado project along with the other three files in `src/`. Without it, Vivado reports that `level_pkg` is missing.
- On KAUST's Linux remote workstations, start Vivado with `module load xilinx`, then `vivado &`.
- From a Mac, the board can be programmed without Vivado. See [Programming the board from a Mac](#programming-the-board-from-a-mac).

## Repository layout

```
projectjanus_fpga/
├── src/                     Design sources (these go on the FPGA)
│   ├── game_top.sv          Top level: clocks, game logic (walking, physics, camera), wiring
│   ├── vga_out.sv           Sync pulses, current pixel coordinates, blanking
│   ├── drawcon.sv           Decides the colour of each pixel
│   └── level_pkg.sv         The level: its width, platforms and walls, shared by drawcon and game_top
├── sim/                     Testbenches for Vivado
│   ├── vga_out_tb.sv        Checks all VGA timing, cycle by cycle
│   ├── drawcon_tb.sv        Checks every pixel for several twin and camera positions
│   ├── game_top_tb.sv       Checks clocks, walking, jumping, landing, walls, camera, output pixels
│   └── standalone/          Only for simulating WITHOUT Vivado. Do not add to the project
│       ├── ip_stubs.sv      Stand-ins for the Clocking Wizards and BUFG
│       ├── frame_dump_tb.sv Saves simulated frames as images
│       ├── ppm_to_png.py    Converts those frames to PNG
│       ├── run_sims.sh      Runs everything with Icarus Verilog
│       ├── mutation_test.py Injects bugs to prove the testbenches catch them
│       ├── level_check.py   Model of the game logic: proves the level can be finished
│       └── live/            Interactive simulator: play the design in a window
│           ├── run_live.sh  Builds and runs it
│           ├── live_main.cpp The window, keyboard input and "monitor" logic
│           └── live_stubs.sv Stand-ins for the Clocking Wizards and BUFG
└── constraints/
    └── nexys_a7.xdc         Pin mapping (Digilent's master file, with used lines enabled)
```

The Clocking Wizard IP and the Vivado project are **not** in the repository. Everyone generates them in their own Vivado project by following the steps below, because a project made by one Vivado version often does not open cleanly in another.

## How the design works

```
                ┌───────────────────────────────── game_top ─────────────────────────────────┐
 btn_c,u,d,l,r  │  ┌────────────┐ blkpos_x,y ┌─────────┐ draw_r,g,b ┌─────────┐  pix_r,g,b  │
 ───────────────┼─▶│ game logic │───────────▶│ drawcon │───────────▶│ vga_out │─────────────┼─▶ VGA
                │  │  walking,  │ cam_x      │         │            │         │  hsync      │
                │  │  physics,  │            │         │◀───────────│         │  vsync      │
                │  │  camera    │            └────▲────┘ curr_x,y   └────▲────┘             │
                │  └──▲──────▲──┘                 │                      │ pixclk 83.46 MHz │
                │     │      └──── level_pkg ─────┘                      │                  │
                │     │ gameclk ~60 Hz   (platforms and walls)           │                  │
                │  ┌──┴─────────┐                                        │                  │
                │  │  ÷ counter │                                        │                  │
                │  └──▲─────────┘                                        │                  │
                │     │ slowclk 5 MHz                                    │                  │
                │  ┌──┴────────┐                                  ┌──────┴────┐             │
                │  │ clk_wiz_1 │                                  │ clk_wiz_0 │             │
                │  └──▲────────┘                                  └──────▲────┘             │
 clk 100 MHz    │     └────────────────────┬─────────────────────────────┘                  │
 ───────────────┼──────────────────────▶ [BUFG]                                             │
                └────────────────────────────────────────────────────────────────────────────┘
```

A VGA monitor does not store an image. It is sent one pixel at a time, left to right and top to bottom, 60 times a second, and each pixel's colour must be on the wires at the moment that pixel is being drawn. There is no frame buffer here: the colour of every pixel is worked out **live, while it is being sent**.

There are two separate rhythms:

**Every 12 nanoseconds (one pixel, on `pixclk`):**

1. `vga_out` counts one pixel further and reports its screen position as `curr_x` and `curr_y`.
2. `drawcon` asks "what colour belongs at that position?", given where the twins and the camera are, and where `level_pkg` says the platforms and walls are.
3. `vga_out` puts that colour on the output pins, or black if the position is off-screen.

**Every 1/60 of a second (one game tick, on `gameclk`):** the game logic in `game_top` reads the buttons, works out how the twins walk, jump, fall and collide, moves the camera, and stores the new state. The next frame automatically draws everything in its new place, so nothing has to be "erased".

### VGA timing used

These numbers come from the class specification. The counters also cover time when nothing visible is drawn, which historically gave a CRT's electron beam time to return to the start of the next line or frame.

| Horizontal (pixel clocks) | `hcount` | Length | | Vertical (lines) | `vcount` | Length |
| --- | --- | --- | --- | --- | --- | --- |
| Sync pulse (`hsync` = 0) | 0–135 | 136 | | Sync pulse (`vsync` = 1) | 0–2 | 3 |
| Back porch | 136–335 | 200 | | Back porch | 3–26 | 24 |
| **Visible** | **336–1615** | **1280** | | **Visible** | **27–826** | **800** |
| Front porch | 1616–1679 | 64 | | Front porch | 827 | 1 |
| Total | | 1680 | | Total | | 828 |

This gives 83.46 MHz ÷ 1680 = 49.68 kHz line rate, and ÷ 828 = 60.0 Hz frame rate. Note that `hsync` is active **low** and `vsync` is active **high** for this mode.

## How the game works: level, physics, camera and drawing

This section explains the game logic in detail: what is stored, what happens on every game tick and why, and how each pixel's colour is decided.

### Units and coordinates

- **Distances are in pixels** and **time is in game ticks**. One tick is one period of `gameclk`, about 1/60 s, so one tick is roughly one frame.
- **Speeds are in pixels per tick.** For example, walking at 4 pixels per tick is 240 pixels per second.
- **Three kinds of position are used:**

| Position | Range | Used for |
| --- | --- | --- |
| **Screen** x, y | x 0–1279, y 0–799 | `curr_x`, `curr_y`: the pixel `vga_out` is drawing. The fixed white frame |
| **Level** x | 0–3839 | Where the twins, platforms and walls are along the level. Stored as 12 bits |
| **Half** y | 0–399 | Height inside one half, measured down from the top of that half. Both halves use the same values |

Converting between them is just addition:

- **Level x = screen x + camera.** The camera, `cam_x`, is the level position shown at the left edge of the screen.
- **Half y = screen y** in the top half, and **screen y − 400** in the bottom half.

Because the twins have one level x and one half y, and both halves are drawn with the same half y values, the same twin appears in the same spot in both halves.

### The level (`level_pkg.sv`)

The level is a **package**: a set of definitions that both `drawcon` (to draw the level) and `game_top` (to collide with it) import. Keeping it in one place means the picture and the physics can never disagree about where something is.

Each object is described by small functions, for example `plat_x0(i)` returns the left edge of platform `i`. These functions only ever get constant arguments, so Vivado turns them into fixed numbers; they produce no hardware of their own.

**Platforms:** 12 platforms, 160 pixels wide and 16 thick, 260 pixels apart (160 of platform, then a 100-pixel gap). They **alternate halves**, even ones in the top half and odd ones in the bottom half.

| Platform | Half | Level x | Top edge (half y) | | Platform | Half | Level x | Top edge |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | Top | 300–459 | 280 | | 6 | Top | 1860–2019 | 220 |
| 1 | Bottom | 560–719 | 200 | | 7 | Bottom | 2120–2279 | 280 |
| 2 | Top | 820–979 | 120 | | 8 | Top | 2380–2539 | 200 |
| 3 | Bottom | 1080–1239 | 160 | | 9 | Bottom | 2640–2799 | 120 |
| 4 | Top | 1340–1499 | 200 | | 10 | Top | 2900–3059 | 180 |
| 5 | Bottom | 1600–1759 | 140 | | 11 | Bottom | 3160–3319 | 240 |

Each platform is at most 80 pixels higher than the one before it, and a jump is 120 pixels high (see below), so each one can be reached. The floor is at half y 390, so the first platform is 110 pixels above it.

**Walls:** 3 walls, 24 pixels wide, standing on the floor of one half and reaching up to their top edge. Each one stands in a gap between two platforms.

| Wall | Half | Level x | Top edge (half y) | Height above the floor |
| --- | --- | --- | --- | --- |
| 0 | Bottom | 760–783 | 220 | 170 |
| 1 | Top | 1800–1823 | 240 | 150 |
| 2 | Bottom | 2840–2863 | 200 | 190 |

All three are taller than a jump from the floor (120 pixels), so the only way past each one is along the platforms. That is what makes the twin mechanic necessary rather than optional.

### The game state

Everything the game needs to remember is in five registers in `game_top`, all updated together once per game tick:

| Register | Width | Meaning | Starts at |
| --- | --- | --- | --- |
| `blkpos_x` | 12 bits | Level x of the twins' left edge | 40 |
| `blkpos_y` | 10 bits | Half y of the twins' top edge | 358 (standing on the floor) |
| `vel_y` | 8 bits, signed | Vertical speed in pixels per tick. Positive is downwards, negative upwards | 0 |
| `on_ground` | 1 bit | Whether the twins ended the last tick standing on something | 1 |
| `cam_x` | 12 bits | Level x shown at the left edge of the screen | 0 |

There is **only one set** of these. Both twins are drawn from them, which is why they can never get out of step.

The centre button puts all five back to their starting values.

### What happens on every game tick

The new values are worked out by two combinational blocks (`always_comb`) from the current state and the buttons. A single `always_ff` on `gameclk` then stores them all at once. The steps run in this order, because each one uses the result of the one before:

#### 1. Walking

If left is pressed, `x_next = blkpos_x − 4`; if right is pressed, `blkpos_x + 4`. The move only happens if it stays inside the level: the twins' left edge must stay between 10 and 3798 (3840 − 10 − 32), so that they never overlap the white frame at either end. Left wins if both are pressed.

The twins start at 40, a multiple of 4, so they can only reach 12 and 3796, which leaves a 2-pixel gap to the frame at each end.

#### 2. Walls

Each wall is checked against the new position. A wall is in the way if:

- the twins would overlap it horizontally: `x_next + 32 > wall's left edge` and `x_next < wall's right edge`, and
- it reaches up to the twins' height: `blkpos_y + 32 > wall's top`.

If so, the twins are placed right against it instead: at `wall's left edge − 32` when walking right, or at `wall's right edge` when walking left. **Walls in both halves are checked**, so a wall that is only in the bottom half also stops the twin in the top half.

#### 3. Camera

The camera keeps the twins between screen x 400 and 848, a "dead zone" in the middle of the screen:

- If the twins would be right of screen x 848 (`x_next − cam_x > 848`), the camera moves to `x_next − 848`.
- If they would be left of screen x 400, it moves to `x_next − 400`.
- It is then limited to 0–2560 (3840 − 1280), so the screen never shows anything past either end of the level.

When the twins walk past the edge of the dead zone, the camera moves by exactly as much as they do each tick, 4 pixels. The twins stay still on the screen and the level slides past at the same speed, so the scrolling is smooth. Near the ends of the level the camera stops and the twins walk to the edge of the screen instead.

#### 4. Jump or gravity

- If up is pressed **and** `on_ground` is 1, the new speed is **−15**: a jump.
- Otherwise gravity adds **1** to the speed, up to a limit of **12**.

`on_ground` is what stops jumping in mid-air. Holding up while landing jumps again straight away.

#### 5. Moving

`y_next = blkpos_y + vy_next`. This is signed arithmetic, because near the top of the screen `y_next` can briefly be negative.

#### 6. Landing on platforms and walls

While falling (speed above 0), every platform and every wall top is checked. The twins land on one if:

- they overlap it horizontally at their **new** x, from step 2, and
- their feet were **at or above** its top edge before this tick (`blkpos_y + 32 ≤ top`), and
- their feet are **at or below** it after this tick (`y_next + 32 ≥ top`).

If so, `y_next` becomes `top − 32`, so they stand exactly on it, and `landed` becomes 1.

Some details of this check matter:

- **It checks the whole path, not just the end point.** Falling at up to 12 pixels per tick, the twins could pass straight through a 16-pixel platform between two ticks if only their final position were checked. Checking whether the feet *crossed* the top edge catches that at any speed.
- **Platforms are one-way.** The check only happens while falling, so the twins jump up through a platform from below and land on top of it. This is common in platformers, and keeps the logic simple.
- **Platforms and walls in both halves are checked.** This is the twin rule: if either twin's half has something under them, both stop. The twin in the other half is left standing on nothing.
- **If two platforms are crossed in one tick, the higher one wins.** After landing on the higher one, `y_next` is above the lower one's top edge, so the lower one no longer counts as crossed.

#### 7. Ceiling and floor

- If `y_next` is above half y 10, the top of the frame, it is set to 10 and the speed to 0: the twins bump their heads.
- If `y_next` is at or below 358 (the floor, 400 − 10 − 32), it is set to 358 and `landed` becomes 1.

#### 8. Storing the results

On the next rising edge of `gameclk`, `blkpos_x`, `blkpos_y` and `cam_x` take their new values, `vel_y` takes the new speed (or 0 if the twins landed or hit the ceiling), and `on_ground` takes `landed`.

Standing still works through the same steps: each tick, gravity adds 1 to the speed, the twins would move 1 pixel down, and the landing check puts them straight back. That is why they rest on a platform without sinking or bouncing.

### The jump, worked through

| Tick | Speed | Height above the start | |
| --- | --- | --- | --- |
| 1 | −15 | 15 | Up is pressed while standing |
| 2 | −14 | 29 | |
| 3 | −13 | 42 | |
| … | … | … | |
| 15 | −1 | 120 | |
| 16 | 0 | **120** | The top of the jump |
| 17 | 1 | 119 | Falling |
| … | … | … | |
| 28 | 12 | 42 | From here the speed stays capped at 12 |
| 32 | 12 | **0** | Lands, about half a second after jumping |

- **Jump height:** 15 + 14 + … + 1 = **120 pixels**.
- **Time in the air:** 32 ticks when landing at the same height, roughly half a second.
- **Distance covered while walking:** about 32 × 4 ≈ **125 pixels**, less when landing higher up. The platform gaps are 100 pixels.

These numbers are why the platforms are at most 80 pixels higher than the one before, with gaps of 100 pixels: every jump in the level is comfortably possible, but walls of 150 pixels or more are not.

### Drawing (`drawcon.sv`)

For each pixel, `drawcon` first works out:

- `half_y`: screen y, or screen y − 400 in the bottom half,
- `in_bottom`: which half is being drawn,
- `world_x = draw_x + cam_x`: the level position this pixel shows.

Then it decides the colour from five layers, front to back. The first layer with something at this pixel wins:

| Layer | Colour | Drawn when | Uses |
| --- | --- | --- | --- |
| 1. Twins | Orange (F,8,0) | `world_x` and `half_y` are inside the 32×32 square at `blkpos_x`, `blkpos_y` | Level x |
| 2. Frame | White (F,F,F) | Within 10 pixels of the edge of either half | **Screen** x, so it does not scroll |
| 3. Walls | Brown (8,5,2) | Inside a wall **that belongs to the half being drawn** | Level x |
| 4. Platforms | Grey (A,A,A) | Inside a platform **that belongs to the half being drawn** | Level x |
| 5. Background | Navy (1,2,5), with a lighter dot (3,4,8) every 64 pixels | Everywhere else | Level x for the dots |

- **Everything except the frame uses level x**, so it scrolls. The frame uses screen x, so it stays still and the level slides behind it. The frame is drawn in front of the walls and platforms for that reason.
- **The background dots** are only there to show movement. On a plain navy background, scrolling would be invisible between platforms.
- **Each platform and wall is only drawn in its own half**, but in the physics it counts for both. That difference is the whole game mechanic.

### Why this suits an FPGA

- **All the checks happen at once.** The `for` loops over the platforms and walls do not run one after another in hardware. Vivado builds one set of comparators per object, all working in parallel, and the loop only saves writing them out 15 times. In the drawing logic, every pixel is compared against every platform and wall in the same 12-nanosecond clock cycle.
- **There is plenty of time left.** Vivado reports a worst negative slack (WNS) of **+8.1 ns** on the 11.98 ns pixel clock: the slowest path through the drawing logic takes under 4 ns. There is room for many more objects before timing becomes a problem.
- **There is no frame buffer.** A 1280×800 image with 12 bits per pixel would need about 1.5 MB, more than the FPGA's block RAM. Working out each pixel's colour as it is sent needs no image memory at all.

## The modules

### `vga_out.sv`: VGA timing

| Port | Direction | Width | Purpose |
| --- | --- | --- | --- |
| `clk` | in | 1 | Pixel clock (83.46 MHz) |
| `draw_r`, `draw_g`, `draw_b` | in | 4 each | Colour wanted for the current pixel |
| `pix_r`, `pix_g`, `pix_b` | out | 4 each | Colour sent to the VGA connector |
| `hsync`, `vsync` | out | 1 each | Sync pulses |
| `curr_x` | out | 11 | Current visible column, 0–1279 |
| `curr_y` | out | 10 | Current visible row, 0–799 |

- **Two counters:** `hcount` counts 0–1679 and wraps. `vcount` counts 0–827 and only advances on the cycle `hcount` wraps. Together they work like the two hands of a clock.
- **Comparators:** `hsync`, `vsync` and the visible-area signal are simple range checks on those counters.
- **Blanking:** the colour outputs are forced to 0 outside the visible area. This is required by VGA.
- **Coordinates:** `curr_x` is `hcount - 336` and `curr_y` is `vcount - 27`, so the first visible pixel is (0, 0). They are combinational, so they stay exactly aligned with the counters, and they rest at 0 during blanking.
- **No reset:** the handout's Clocking Wizard and ports have no reset, so the counters use declaration initial values (`= 11'd0`). The FPGA loads these at configuration. Without them, simulation would show `X` forever.

This module has not changed since the first stage.

### `level_pkg.sv`: the level

A package, not a module: it holds constants and functions that `drawcon` and `game_top` import with `import level_pkg::*;`.

| Name | What it gives |
| --- | --- |
| `LEVEL_W` | Width of the level: 3840 |
| `NUM_PLAT`, `PLAT_W`, `PLAT_H` | Number of platforms (12), and their width (160) and thickness (16) |
| `plat_half(i)`, `plat_x0(i)`, `plat_x1(i)`, `plat_y(i)` | Platform `i`'s half (0 top, 1 bottom), left edge, right edge (exclusive) and top edge |
| `NUM_WALL`, `WALL_W` | Number of walls (3) and their width (24) |
| `wall_half(i)`, `wall_x0(i)`, `wall_x1(i)`, `wall_y(i)` | The same for wall `i`. A wall goes from its top edge down to the floor |

To change the level, edit this file, then update `sim/standalone/level_check.py` and the testbench models to match.

### `drawcon.sv`: drawing logic

| Port | Direction | Width | Purpose |
| --- | --- | --- | --- |
| `blkpos_x` | in | 12 | Level x of the twins' left edge |
| `blkpos_y` | in | 10 | Half y of the twins' top edge |
| `cam_x` | in | 12 | Level x shown at the left edge of the screen |
| `draw_x`, `draw_y` | in | 11, 10 | Screen pixel currently being drawn |
| `r`, `g`, `b` | out | 4 each | Colour of that pixel |

This module has no clock and no memory, so its output depends only on its current inputs. It works out `half_y`, `in_bottom` and `world_x`, then each layer in its own `always_comb` block (background, platforms, walls, twins), and a final `always_comb` block picks the front-most layer. See [Drawing](#drawing-drawconsv) above.

A layer colour of 0 means "nothing here", so the next layer shows through. More objects can be layered the same way.

### `game_top.sv`: top level

| Port | Direction | Width | Purpose |
| --- | --- | --- | --- |
| `clk` | in | 1 | 100 MHz board clock |
| `btn_c`, `btn_u`, `btn_d`, `btn_l`, `btn_r` | in | 1 each | Buttons, active high. `btn_d` is not used yet |
| `pix_r`, `pix_g`, `pix_b`, `hsync`, `vsync` | out | | VGA connector |

It contains the following:

- **Pixel clock:** `clk_wiz_0` (instance `clk_div_83mhz`) makes the 83.46 MHz `pixclk` for `vga_out`.
- **Game clock:** `clk_wiz_1` (instance `clk_div_60hz`) makes a 5 MHz `slowclk`. A counter divides it further: `gameclk` toggles every 41,667 cycles, which gives 5 MHz ÷ (2 × 41,667) ≈ 60 Hz.
- **Game logic:** two `always_comb` blocks work out the next state (walking, walls and camera in one; jump, gravity, landing, ceiling and floor in the other), and one `always_ff` on `gameclk` stores it. See [What happens on every game tick](#what-happens-on-every-game-tick).

All the movement constants are `localparam`s near the top of the file:

| Constant | Value | Meaning |
| --- | --- | --- |
| `X_STEP` | 4 | Walking speed, pixels per tick |
| `JUMP_V` | 15 | Upward speed at the start of a jump |
| `GRAVITY` | 1 | Added to the speed every tick |
| `MAX_FALL` | 12 | Fastest falling speed |
| `CAM_LEFT`, `CAM_RIGHT` | 400, 848 | The camera's dead zone, in screen x |
| `X_START`, `Y_START` | 40, 358 | Where the twins start |
| `FLOOR_Y`, `CEIL_Y` | 358, 10 | Lowest and highest `blkpos_y` |

## How the design is tested

There are four kinds of test. All of them run on a Mac, Linux or Windows without Vivado.

1. **Testbenches** (`sim/*.sv`), each comparing the design against its own independent model:
   - `vga_out_tb` checks the counters, sync pulses, blanking and `curr_x`/`curr_y` on every clock cycle of two frames.
   - `drawcon_tb` checks the colour of **every pixel on the screen** for seven twin and camera positions, including the start, standing on a platform, standing on a wall, overlapping a platform and the frame, partway along the level and at its right end.
   - `game_top_tb` presses buttons and checks the twins' position after each step: walking, a jump (15 pixels on the first tick, no second jump in mid-air, 120 pixels at the top, back on the floor), landing on platform 0, falling off it, each wall stopping the twins from either side (including wall 1, which is in the other half), standing on a wall, the camera following and stopping at both ends, both ends of the level and the centre button. It also checks individual pixels at the VGA outputs, and the clock rates. A `teleport` task moves the twins past a wall so a test can start there.
2. **The interactive simulator's self-test** (`run_live.sh --selftest`) presses keys in the real design running in Verilator and checks the picture.
3. **Mutation testing** (`mutation_test.py`) deliberately puts 51 different bugs into the design, one at a time, such as a wall that stops a pixel early, a camera that never moves or platforms drawn in both halves, and checks that the testbenches catch every one. This shows the tests really check what they claim to.
4. **The level check** (`level_check.py`) is a Python model of the game logic that tries every button combination from every state the twins can reach, about 6 million states. It proves that every platform can be stood on, that the end of the level can be reached, and that the twins can never end up inside a wall.

## Vivado setup

Menu names can differ slightly between Vivado versions. Vivado only runs on Windows and Linux, so on a Mac you need a lab PC or a remote machine. On **KAUST's Linux remote workstations**, open a terminal and run `module load xilinx`, then `vivado &`.

### 1. Create the project

1. **Create Project → Next**. Name it `vivado_project` and set the location to this repository's folder, which Git already ignores, or any folder of your own.
2. Select **RTL Project** and tick **Do not specify sources at this time**.
3. On the Default Part page, open the **Boards** tab and choose your board: **Nexys A7-100T** (part `xc7a100tcsg324-1`) or **Nexys A7-50T**. The pins used here are identical on both. If no boards are listed, choose the part on the **Parts** tab instead. **Finish**.

### 2. Add the design sources

1. **File → Add Sources… → Add or create design sources → Add Files**.
2. Select **all four** files in `src/`: `vga_out.sv`, `drawcon.sv`, `game_top.sv` and `level_pkg.sv`.
3. **Untick "Copy sources into project"**, so that edits go to the files Git tracks. **Finish**.

`game_top` will show missing modules (`clk_wiz_0`, `clk_wiz_1`) until the next step.

### 3. Create the two Clocking Wizards

Both wizards share a single buffer, so **their input Source must be set to "No buffer"**. The handout does not mention this step; [the reason is here](#why-the-bufg-is-there).

**First wizard, the pixel clock:**

1. In the Flow Navigator, click **IP Catalog**, search for **Clocking Wizard** and double-click it.
2. Check that **Component Name** is `clk_wiz_0`.
3. On the **Clocking Options** tab, under *Input Clock Information*, keep the primary clock at **100 MHz** and set **Source** to **No buffer**.
4. On the **Output Clocks** tab, enable `clk_out1` and set its requested frequency to **83.46** MHz.
5. On the same tab, **untick `reset` and `locked`**.
6. Click **OK**, then **Generate**.

**Second wizard, the slow clock:** repeat all of that with these two differences:

- **Component Name** is `clk_wiz_1`.
- `clk_out1` is **5** MHz.

The handout asks for "as low a frequency as allowed". 5 MHz sits just above the floor of about 4.69 MHz (the 600 MHz minimum MMCM VCO ÷ the maximum divider of 128) and divides cleanly. If you choose another frequency, or the wizard reports an actual value other than 5.000 MHz, set `TICK_DIVIDE` in `game_top.sv` to `frequency in Hz ÷ 120`.

The wizards will not always hit the exact number requested. That is expected and close enough.

To check the port names, go to the **IP Sources** tab and open the wizard's **Instantiation Template**. They should be `clk_out1` and `clk_in1`, as used in `game_top.sv`.

### 4. Add the constraints

1. **File → Add Sources… → Add or create constraints → Add Files**.
2. Select `constraints/nexys_a7.xdc` and **untick "Copy constraints files into project"**. **Finish**.

The clock, button and VGA lines are already enabled and renamed to match `game_top`. Every other pin is still commented out, ready for later features.

### 5. Set the top module

In the Sources pane, right-click `game_top` under *Design Sources* and choose **Set as Top**.

## Running the behavioural simulations

First add the testbenches: **File → Add Sources… → Add or create simulation sources → Add Files**, select the three `.sv` files directly in `sim/` (**not** `sim/standalone/`), and untick the copy option.

| Testbench | What it checks | Simulated time | Needs IP? |
| --- | --- | --- | --- |
| `vga_out_tb` | Counters, sync pulses, blanking and `curr_x`/`curr_y` on every cycle of two frames | 33.3 ms | No |
| `drawcon_tb` | Every pixel on screen, for seven twin and camera positions | 7.2 ms | No |
| `game_top_tb` | Clock rates, walking, jumping, landing, walls, the camera, both ends of the level, centre button, pixels at the outputs | About 35 ms | Yes |

To run one:

1. Under *Simulation Sources → sim_1*, right-click the testbench and choose **Set as Top**.
2. Click **Run Simulation → Run Behavioral Simulation** in the Flow Navigator.
3. Vivado stops after 1000 ns by default. In the **Tcl Console**, type `run all`.
4. Read the Tcl Console. The last message should be `<testbench name>: PASS`. These long runs can take a few minutes, and Vivado may open the testbench file at the `$finish` line when it ends, which is normal.

**To look at the waveforms** (as in the handout, using `vga_out_tb`):

1. In the **Scope** window, right-click `uut` and choose **Add to Wave Window**.
2. Press **Restart** (the double back arrow), then run for a fixed time using the play button with a **T**, or the console:
   - `run 25 us` shows `hcount` reaching 1679 and returning to 0, and `vcount` incrementing.
   - `run 17 ms` shows a whole frame, with `vcount` reaching 827 and returning to 0.
3. Right-click `hcount` and `vcount`, then choose **Radix → Unsigned Decimal**, so the numbers are easy to compare with the table above.
4. Check that `curr_x` is 0 when `hcount` is 336, and that `pix_r` goes non-zero at the same moment.

## Generating the bitstream and testing on the board

1. Make sure `game_top` is the design top and the two wizards have been generated.
2. In the Flow Navigator, click **PROGRAM AND DEBUG → Generate Bitstream**. Accept the prompts to run synthesis and implementation. This usually takes a few minutes.
3. When it finishes, check **Open Implemented Design → Report Timing Summary**. **WNS** (Worst Negative Slack) should be 0 or positive. A negative number means part of the design is too slow for its clock. The current design gives about +8.1 ns.
4. The bitstream is `<project folder>/<project name>.runs/impl_1/game_top.bit`.
5. Connect the board's **PROG/UART** micro-USB port to your computer and connect a VGA cable to a monitor. Turn the board on.
6. Click **Open Hardware Manager → Open Target → Auto Connect → Program Device**, choose your device, leave the suggested `.bit` file and click **Program**. Or program it from a Mac, below.

**What you should see:** two navy halves, each with a white frame, and an orange twin standing on the floor at the left of each. The left and right buttons walk, up jumps and the centre button restarts. Walking right, the level scrolls; grey platforms alternate between the halves, and brown walls stop both twins.

### Programming the board from a Mac

Vivado does not run on macOS, but the free [openFPGALoader](https://github.com/trabucayre/openFPGALoader) can load a bitstream built elsewhere:

```bash
brew install openfpgaloader
openFPGALoader -b nexys_a7_100 game_top.bit     # nexys_a7_50 for the 50T board
```

To copy the bitstream from a KAUST remote workstation to a Mac on the KAUST network or VPN:

```bash
scp <username>@<workstation>.kaust.edu.sa:<path to>/impl_1/game_top.bit ~/Downloads/
```

### Warnings you can expect

You may see these, and they should not stop the design working:

- **Clock overridden or redefined** on `clk`: the XDC and the wizards both describe the same 100 MHz clock.
- **Registers with no clock defined** (`no_clock` in the timing checks), for the game state registers: `gameclk` is made by a counter rather than a clock primitive, as the handout specifies, so Vivado does not analyse its timing. At about 60 Hz this is not a concern. See [the notes](#design-notes-and-known-limitations).
- **Missing input or output delays** on the buttons and VGA pins: these are not constrained.
- **Sequential element removed** for `blkpos_x[1:0]`: these bits are always 0, because the twins start on a multiple of 4, walk in steps of 4, and every wall edge they stop against is also a multiple of 4.

## Viewing the circuit

To compare the design with the handout's block diagram, use the elaborated schematic, which shows the design as you wrote it before it is mapped to FPGA cells:

1. Make sure `game_top` is the top module under *Design Sources*.
2. In the Flow Navigator, click **RTL ANALYSIS → Open Elaborated Design**, then **Schematic**.
3. Click the **+** on a block's corner to look inside it.

The named blocks are `u_vga`, `u_drawcon`, `clk_div_83mhz` and `clk_div_60hz`. The game logic and the ÷ counter have no block of their own, because they are written directly in `game_top`, as the handout specifies. They appear as loose registers, adders, comparators and multiplexers such as `blkpos_x_reg`, `cam_x_reg` and `tick_count_reg`.

To save the schematic that is currently open as a PDF, run this in the Tcl Console:

```tcl
write_schematic -format pdf -orientation landscape -force schematic.pdf
```

## Troubleshooting

| Symptom | Things to check |
| --- | --- |
| `level_pkg` not found | `src/level_pkg.sv` has not been added to the project. Add it with the other design sources. |
| Errors mentioning `IBUF`, overlapping instances, or placement of a clock pin and MMCM | Both wizards must have **Source = No buffer**. Re-customise them, then regenerate. |
| `clk_wiz_0` or `clk_wiz_1` not found | Component names must match exactly, and the IP must be generated. |
| Monitor says "no signal" or "out of range" | Check the cable and input source. Check that the monitor supports 1280×800, since a few do not. Check the bitstream was programmed. **If you use a VGA-to-HDMI converter, it needs its own power**, usually through a separate USB cable. Without it, there is no picture at all. |
| Picture is shifted or unstable | Check `clk_wiz_0` really is 83.46 MHz and is driving `vga_out`. Run `vga_out_tb`. |
| Picture is there but nothing moves | Check the button pins in the XDC, and that `clk_wiz_1` is generated and running at about 5 MHz. |
| Everything moves much too fast or slow | `TICK_DIVIDE` should be `frequency of clk_wiz_1 in Hz ÷ 120`. |
| `game_top_tb` reports a wrong period | Allow the wizards longer to lock by raising the `#200us` wait in the testbench. |
| `openFPGALoader` cannot find the board | Use the **PROG/UART** port, try another cable (some only carry power), and check the board is switched on. |

## Simulating without Vivado

You can run every testbench on any computer, including a Mac, using [Icarus Verilog](https://steveicarus.github.io/iverilog/):

```bash
brew install icarus-verilog
sim/standalone/run_sims.sh                 # all testbenches, plus frames saved as PNGs in sim/standalone/out/
python3 sim/standalone/mutation_test.py    # injects 51 bugs and checks each is caught (takes several minutes)
python3 sim/standalone/level_check.py      # proves the level can be finished (takes about a minute)
```

These use simple stand-ins for the Clocking Wizards (`sim/standalone/ip_stubs.sv`), so they test the logic and not the real clocks. They do not replace running the design in Vivado and on the board.

### Playing the design in a window

The interactive simulator runs the real `game_top` and shows its VGA outputs in a window, so you can try the game logic with your keyboard. It uses [Verilator](https://www.veripool.org/verilator/) rather than Icarus Verilog, which is far too slow for this.

```bash
brew install verilator sdl2
sim/standalone/live/run_live.sh              # play
sim/standalone/live/run_live.sh --selftest   # automatic check of the keys and picture
```

| Key | Board button | In the game |
| --- | --- | --- |
| Left and right arrows | `btn_l`, `btn_r` | Walk |
| Up arrow | `btn_u` | Jump |
| Down arrow | `btn_d` | Not used yet |
| Spacebar | `btn_c` (centre) | Back to the start |
| Esc | | Quits the simulator |

Do not touch the keyboard while `--selftest` runs: a real key press reaches the window and can make it fail.

**It runs slower than the real board**, because every pixel of every frame is simulated. It reaches about 10–15 fps on a recent Mac, compared with the board's 60, and the window title shows the current rate. The game logic keeps its real ratio of about one game tick per frame, so everything happens at the same fraction of real speed: jumps look floaty in the window but are normal on the board.

It builds from the source files each time, so any change to `src/` is included the next time you run it. Like a monitor, it only uses the top-level outputs and finds its place in each frame from `hsync` and `vsync`, so broken sync gives a broken picture.

This tests the logic only. It replaces the clocks with simple stand-ins, and has no real pins, cable or monitor, so it cannot find problems in those.

**If the build fails on a Mac with `'cstddef' file not found`**, the Xcode Command Line Tools do not match the macOS version. Updating macOS through Software Update fixes it. As a workaround until then:

```bash
export CPLUS_INCLUDE_PATH="$(xcrun --show-sdk-path)/usr/include/c++/v1"
```

## Design notes and known limitations

### Why the BUFG is there

**This is the one intentional difference from the handout's circuit.** The handout's diagram connects the board clock directly to both clock dividers. By default each Clocking Wizard inserts its own input buffer, and forum reports describe conflicts when two IP cores each put an input buffer on the same pin. So the design has one `BUFG` between the `clk` pin and both wizards, with each wizard's input set to **No buffer**. Everything else, including the two dividers, is as the diagram shows.

I did not find a source covering this exact two-wizard case, so treat it as a precaution. Behavioural simulation cannot settle it, because buffer and placement conflicts only appear during implementation. To test the literal handout wiring, use a **copy** of the project:

1. Use **File → Project → Save As** to copy the project outside this repository, and make sure the copy's `game_top.sv` is not the file in `src/`.
2. In that copy, delete the `BUFG` line and connect both `.clk_in1` ports to `clk`.
3. Re-customise both wizards by double-clicking them in the Sources pane, set **Source** back to **Single ended clock capable pin**, then regenerate them.
4. Run **Generate Bitstream**, and check the **Messages** tab for errors and critical warnings.
5. If it builds, test it on the board. A stable picture shows `clk_wiz_0` is working, and moving twins show `clk_wiz_1` is working.

If all of that succeeds, the literal wiring can replace this arrangement.

### Other notes

- **Clock domains:** the game state (`blkpos_x`, `blkpos_y`, `cam_x`) changes on `gameclk` but is read by logic producing pixels on `pixclk`, and the two clocks are not synchronised. If the state changes partway through a frame, that one frame can show the top of the picture in the old position and the bottom in the new one, a small tear. This comes with the structure in the handout and has not been noticeable. If it ever is, the state could be updated only during vertical blanking.
- **Button input:** buttons go straight into the game logic without a synchroniser. Reading them at only 60 Hz makes bounce a non-issue and problems very unlikely, but a two-flip-flop synchroniser would be the textbook addition.
- **Combinational outputs:** `pix_*`, `hsync` and `vsync` come from combinational logic, as the handout's `assign` statements specify, so they are not perfectly clean at the instant they change. Sprite memories will add a clock cycle of delay, so this alignment will need revisiting at that stage.
- **One-way platforms only:** the twins can jump up through platforms. Walls are solid from the side, but nothing can be hit from underneath, because walls always reach the floor. A ceiling or an overhang would need a check while rising, too.
- **Walking and landing use the new x:** the landing check uses the position *after* walking and wall collisions. If it used the old position, walking off the edge of a wall while falling could put the twins inside the wall's corner.
