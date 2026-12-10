# Project Janus: FPGA Ver. (detailed README)

> This is the full development README, kept for reference. The short version is [`README.md`](README.md). Some parts, such as the status table and handover notes, describe the project as it was during development.

A game written in SystemVerilog for the **Digilent Nexys A7** FPGA board, as the class project for CS256 Digital Design and Computer Architecture. It is a simplified remake of an earlier game of mine, *Project Janus*, and recreates the idea behind the Nintendo DS game *Chronos Twins*: one player who exists in two points in time at once. See [the game concept](#game-concept).

**Current stage: a full level with platforming, enemies and combat.** The design drives a 1280×800 @ 60 Hz VGA signal split into two 1280×400 halves. A twin (64×64) appears at the same spot in each half. Left and right walk, up jumps, and gravity pulls the twins down. The level is five screens wide (6400 pixels) and split into five regions: a facility, a crater, a large building, a staircase and an arena. It has 34 platforms and walls, each in the top half, the bottom half or both, and 17 enemies (red). Platforms and walls are solid from every side, and one in **either** half stops both twins, so one twin can stand on thin air or bump its head on nothing. A camera scrolls the level smoothly; the white frame stays fixed while the level slides behind it. The centre button fires a yellow projectile in the direction the twins face, up to 10 at once; they stop at platforms, walls and enemies. Touching an enemy costs 20 of the twins' 100 health, shown in a bar in the top-left corner of the bottom half, and knocks them back. Two hits kill an enemy. Running out of health restarts the level. The twins, enemies and projectiles are animated sprites from block RAM: a detective in the past (top) half and a sci-fi soldier in the future (bottom) half, alien knights and a rival detective as enemies, and fireballs, each 32×32 (fireballs 32×16) picture drawn twice as big. Platforms and walls are tiled from block RAM too: red brick and dark brick in the past, steel panels and dark steel in the future. Each half has a background picture from block RAM, a city at dusk in the past and a neon city at night in the future, which scrolls at half speed for depth.

| Check | Status |
| --- | --- |
| Every platform reachable, the end of the level reachable, never stuck inside a solid | Done: `sim/standalone/level_check.py` |
| Interactive simulator self-test | Done for the current level |
| Testbenches (`sim/*.sv`) and the 80-bug mutation test | **Out of date.** Written for the previous test level, so they now fail. To be updated once the new level is settled |
| Maps to Xilinx 7-series cells in Yosys | Checked at the first stage; not re-run since |
| Testbenches pass in Vivado's behavioural simulator | Checked at the first stage; the testbenches have changed since and have not been re-run in Vivado |
| Builds in Vivado and meets timing | Done for an earlier stage (Vivado 2020.2, Nexys A7-100T, WNS +8.1 ns). **Not yet built** with the current level |
| Test on the board | Done for an earlier stage. **Not yet tested** with the current level |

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
- **What one twin hits, both feel.** If either twin runs into a wall, both stop, even if the other has nothing in front of it. If either twin lands on a platform, both stop falling, even if the other is left standing in mid-air. If either bumps its head, both stop rising.

**The challenge** is that neither half makes sense on its own. One half might show the player standing on nothing; the other half explains why. To get through a level, the player has to watch both halves at once.

The level is built around this: see [The level](#the-level-level_pkgsv).

### Combat

- **Facing:** the twins face the way they last walked. This also decides which way sprites will be flipped later.
- **Firing:** the centre button fires a **projectile** in the direction the twins face. It flies straight, unaffected by gravity, and disappears after 960 pixels (three quarters of a screen), or when it hits a platform, wall or enemy. Up to 10 can be in flight at once. Each shot needs a fresh press: holding the button down fires only once.
- **Enemies are static.** Two hits from the projectile kill an enemy; after the first, it turns a darker red.
- **Health:** the twins start with 100. Running into an enemy costs **20**, knocks them back away from it with a small hop, and makes them **invulnerable** for half a second, during which they blink. At 0, the level restarts.

These all follow the twin rule. Each projectile is drawn in both halves like the twins, and is stopped by a platform, wall or enemy in **either** half. Touching an enemy in either half hurts both twins, because they share one body and one health bar. Each enemy is only drawn in its own half, so a twin can be hurt by an enemy only the other half shows.

### How this maps to hardware

These follow from the mechanic, and guide the design:

- **One position, not two.** The player's position and velocity are a single set of registers. Each half draws the player at that same position, offset into its own half. Two independent players that are kept in step would be more work and more error-prone.
- **Collisions combine both halves.** A point counts as solid for the player if it is solid in the top half **or** the bottom half, at the same position within the half. That single rule produces both the wall behaviour and the platform behaviour above.
- **Each half is 1280 × 400 pixels.** `drawcon` can tell which half it is drawing from `draw_y`, and the position within that half is `draw_y` for the top and `draw_y - 400` for the bottom.

### Not decided yet

The owners have yet to decide:

- **Controls:** up jumps, left and right walk, centre fires. Down is free.
- **Projectiles and enemies:** these follow the twin rule (see [Combat](#combat)). Still open: whether enemies should ever move.
- **Health:** shown in a temporary bar on screen. Still open: whether to also show it on the board's LEDs or 7-segment display, and whether running out should do more than restart the level.
- **Levels:** there is one level, five screens wide. Still open: what happens on reaching the end (nothing does yet), whether there should be gaps in the floor or hazards such as lava, and whether there is more than one level.
- **Movement:** the current values (walking 4 px per tick, jump speed 15, gravity 1, falling speed capped at 12) feel reasonable but have not been tuned much. They are all constants at the top of `game_top.sv`.
- **Graphics:** which sprites to use, and where they come from.

### How the game covers the demo marking scheme

| Group Demo criterion (marks) | How the game covers it |
| --- | --- |
| User control of a moving object, respecting screen boundaries (2.5) | Done: the twins walk, jump and fall, and stay inside the frame and the level |
| A map or multiple objects, and interactions between them such as collisions (2.5) | Done: a scrolling five-screen level with platforms, walls and ceilings in both halves, the twin collision rule, 17 enemies that hurt the twins, and projectiles that kill them |
| Extra features using other board inputs and outputs (2) | Done: health on the 16 LEDs as a bar and on the 7-segment display as a number (`board_io.sv`), and a USB keyboard as a second controller (`ps2_keyboard.sv`) |
| Use of sprites from a memory block (2) | Done: the twins, enemies and projectiles are animated sprites from block RAM, and the platforms, walls and backgrounds are tiled pictures from block RAM. See [Sprites](#sprites) |
| Creative design ideas (1) | The twin mechanic itself |

### Notes for contributors and coding agents

- **Keep the handout's structure.** We are graded on following the course's structure. Keep `vga_out` as it is, keep all of `drawcon` combinational, and run game logic on the ~60 Hz `gameclk` in `game_top`. The handout allows moving game logic into its own module if that helps. Keep the handout's names, such as `curr_x`, `draw_r` and `blkpos_x`, wherever they still apply.
- **Keep the tests working.** Update the testbenches in `sim/` along with the code, and make sure `sim/standalone/run_sims.sh` passes (they are currently out of date: see the status table). Add matching bugs to `sim/standalone/mutation_test.py` for new logic. After changing the level, run `sim/standalone/level_check.py`, which reads the level straight from `level_pkg.sv`; if you change the movement constants, copy them into it too. If you add a top-level input, also add a key for it in `sim/standalone/live/live_main.cpp`.
- **Icarus Verilog limits:** inside `always_comb` and `always_ff`, Icarus cannot handle bit-slices of a vector, such as `world_x[5:1]`, in a condition. Put them in an `assign` outside the block instead. It also cannot `force` the arguments of an `automatic` task. In functions called from `always` blocks, use shifts and masks rather than bit-selects, as `level_pkg.sv` does, or Icarus prints a flood of warnings.
- **Keep this README current**, including the status table and the list below.
- **Record what you did** in [Contributions](#contributions), because the written reports are individual, and each of us has to explain our own part.

## Contributions

| Work | By |
| --- | --- |
| VGA output, drawing logic, moving block, testbenches, interactive simulator, this README's first version | shayanalihassan, with Claude Code (an AI coding assistant) |
| Split screen with twins; platforms, gravity, jumping and the shared landing rule; three-screen level with a scrolling camera; walls; level check script; updated tests; this README's game-logic sections; first board test of the full game | YousefAlkhunaizi123, with Claude (an AI assistant) |
| Facing direction, firing and the projectile; enemies; health, damage, invulnerability, knockback and restarting; the health bar; tests for all of these | shayanalihassan, with Claude Code (an AI coding assistant) |
| Up to 10 projectiles, stopped by solids; solid collision from every side; platforms and walls in either half or both; the five-screen level; the level check reading `level_pkg.sv` | shayanalihassan, with Claude Code (an AI coding assistant) |
| Sprites: the converter, the sprite memories, the past and future twins with idle, run, shoot and jump animations, the enemy and projectile sprites, the self-test update | YousefAlkhunaizi123, with Claude (an AI assistant) |

## Handover: where things stand

**Working in simulation, not yet built or tested on the board:** everything in [Current stage](#project-janus-a7-working-title). The level check proves the level can be finished, and the interactive simulator self-test passes. The testbenches and mutation test still describe the previous test level, and need updating once the level is settled.

**Suggested next steps**, roughly in order:

1. **Playtest the level** in the interactive simulator and on the board, and adjust it in `level_pkg.sv`.
2. **Update the testbenches and the mutation test** for the new level.
3. ~~**Health** on the LEDs or the 7-segment display as well.~~ Done, see *Board I/O*.
4. **Sprites** from block RAM in place of the coloured squares. Reading a block RAM takes a clock cycle, so `hsync`, `vsync` and the visible signal will need delaying by one cycle to stay aligned. See [Other notes](#other-notes).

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
│   ├── level_pkg.sv         The level: its width, platforms and walls, shared by drawcon and game_top
│   ├── sprite_rom.sv        A sprite memory (block RAM), loaded from a .mem file
│   ├── board_io.sv          Health on the LEDs and the 7-segment display
│   └── ps2_keyboard.sv      Reads a USB keyboard (as PS/2): arrows/WASD and space
├── sprites/                 Sprite art and the memory files made from it
│   ├── art/                 The original PNG sprite sheets
│   ├── sprite_convert.py    Turns the art into .mem and .coe files, and previews
│   ├── player.mem/.coe/.txt The twins: 27 frames (.txt lists which frame is which)
│   ├── enemy.mem/.coe/.txt  The enemies: 8 frames
│   ├── bullet.mem/.coe/.txt The projectile: 8 frames
│   ├── make_tiles.py        Draws the platform and wall tiles, writes tiles.mem/.coe
│   ├── tiles.mem/.coe       Platform and wall tiles for both halves
│   ├── make_backgrounds.py  Draws the two backgrounds, writes backgrounds.mem/.coe
│   ├── backgrounds.mem/.coe The past and future backgrounds
│   └── preview/             Every frame as it will look on the board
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

**Every 1/60 of a second (one game tick, on `gameclk`):** the game logic in `game_top` reads the buttons, works out how the twins walk, jump, fall and collide, moves the camera and the projectile, applies any damage, and stores the new state. The next frame automatically draws everything in its new place, so nothing has to be "erased".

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
| **Level** x | 0–6399 | Where the twins, platforms, walls, enemies and projectiles are along the level. Stored as 13 bits |
| **Half** y | 0–399 | Height inside one half, measured down from the top of that half. Both halves use the same values |

Converting between them is just addition:

- **Level x = screen x + camera.** The camera, `cam_x`, is the level position shown at the left edge of the screen.
- **Half y = screen y** in the top half, and **screen y − 400** in the bottom half.

Because the twins have one level x and one half y, and both halves are drawn with the same half y values, the same twin appears in the same spot in both halves.

### The level (`level_pkg.sv`)

The level is a **package**: a set of definitions that both `drawcon` (to draw the level) and `game_top` (to collide with it) import. Keeping it in one place means the picture and the physics can never disagree about where something is.

**Solids.** Every platform and wall is a rectangle, listed on one line of a table:

```systemverilog
//                kind      half    x    y    width height
 2: return rect(WALL,     TOP,     860, 230,  32, 160);   // first twin wall
```

- `kind` is `PLATFORM` (drawn as brick in the past, steel panels in the future) or `WALL` (dark brick in the past, dark steel in the future: walls, buildings, ceilings). Both are **solid from every side**: the twins land on top, bump their heads on the underside, and are stopped by the sides.
- `half` is `TOP`, `BOTTOM` or `BOTH`. `BOTH` is for things that exist at both points in time. The half only decides where a solid is **drawn**: for the physics, every solid counts for both twins.
- `x` and `y` are the top-left corner (level x, and half y), and the floor of each half is at y 390.

**Enemies** are listed the same way, with just their half and top-left corner, since they are all 64×64: `0: return at(BOTTOM, 600, 326);`. An enemy must stand on the floor or on a solid in its own half.

`rect()` packs each line into 64 bits, and small functions such as `solid_x0(i)` read the fields back out. They are only ever used with constant arguments, so Vivado turns them into fixed numbers; they produce no hardware of their own.

**The current level** is five screens wide, one region per screen. It is loosely based on a level drawing from the original *Project Janus*:

| Region | Level x | What happens |
| --- | --- | --- |
| 1. The Janus facility | 0–1279 | A gentle start. The first enemy is only in the bottom half. The first wall is only in the top half and too tall to jump, so the twins need a platform that is only in the bottom half. Then a low ceiling in the bottom half stops the twins jumping over an enemy that only the top half shows: it has to be shot |
| 2. The crater | 1280–2559 | An open area full of enemies. An overhang in the top half limits jumping over a bottom-half enemy. The exit wall is too tall, so the only way out is up three platforms that alternate halves, past an enemy guarding the middle one |
| 3. The large building | 2560–3839 | The building's walls exist in both times. It is climbed through openings in its three floors; each floor is partly in one half and partly in the other, so the twins keep standing on nothing. The exit is a jump from the top floor onto the right wall |
| 4. The staircase | 3840–5119 | Five steps alternating between the halves lead up to a great wall, with an enemy on one step. Beyond it, a tunnel with a low ceiling in the top half traps the twins on the floor with an enemy in the bottom half, then two ruined towers in opposite halves |
| 5. The arena | 5120–6399 | Five platforms, alternating halves, with an enemy on almost every one, lead up to a high dais at the end of the level, guarded by the last enemy |

`level_check.py` shows that the fastest possible run, ignoring enemies, takes about 30 seconds. With 17 enemies to shoot or avoid, a normal first play takes considerably longer.

### The game state

Everything the game needs to remember is in registers in `game_top`, all updated together once per game tick. These five hold the movement:

| Register | Width | Meaning | Starts at |
| --- | --- | --- | --- |
| `blkpos_x` | 13 bits | Level x of the twins' left edge | 40 |
| `blkpos_y` | 10 bits | Half y of the twins' top edge | 326 (standing on the floor) |
| `vel_y` | 8 bits, signed | Vertical speed in pixels per tick. Positive is downwards, negative upwards | 0 |
| `on_ground` | 1 bit | Whether the twins ended the last tick standing on something | 1 |
| `cam_x` | 13 bits | Level x shown at the left edge of the screen | 0 |

These hold the facing direction, health, the projectile and the enemies:

| Register | Width | Meaning | Starts at |
| --- | --- | --- | --- |
| `facing_left` | 1 bit | The way the twins face: the last direction pressed | 0 (right) |
| `health` | 7 bits | Health left, 0–100 | 100 |
| `invul` | 6 bits | Ticks of invulnerability left | 0 |
| `knock`, `knock_left` | 4 bits, 1 bit | Ticks of knockback left, and its direction | 0 |
| `bullet_active` | 1 bit per slot | Which of the 10 projectile slots hold a projectile in flight | none |
| `bullet_x`, `bullet_y`, `bullet_left` | 13, 10, 1 bits per slot | Each projectile's level x, half y and direction | |
| `bullet_dist` | 10 bits per slot | How far each projectile has flown | |
| `btn_c_prev` | 1 bit | The centre button on the last tick, to detect a fresh press | 0 |
| `enemy_alive`, `enemy_hit` | 1 bit per enemy | Whether each enemy is alive, and whether it has been shot once | all alive, none hit |

There is **only one set** of these. Both twins are drawn from them, which is why they can never get out of step.

Running out of health puts all of them back to their starting values, which restarts the level.

### What happens on every game tick

The new movement is worked out by two combinational blocks (`always_comb`) from the current state and the buttons. A single `always_ff` on `gameclk` then stores them all at once. The steps run in this order, because each one uses the result of the one before:

#### 1. Walking

If left is pressed, `x_next = blkpos_x − 4`; if right is pressed, `blkpos_x + 4`. The move only happens if it stays inside the level: the twins' left edge must stay between 10 and 6326 (6400 − 10 − 64), so that they never overlap the white frame at either end. Left wins if both are pressed.

The twins start at 40, a multiple of 4, so they can only reach 12 and 6356, which leaves a 2-pixel gap to the frame at each end.

#### 2. Solids from the side

Every solid is checked against the new position. A solid is in the way if:

- the twins would overlap it horizontally: `x_next + 32 > its left edge` and `x_next < its right edge`, and
- it overlaps them vertically: `blkpos_y + 32 > its top` and `blkpos_y < its bottom`.

If so, the twins are placed right against it instead: at `its left edge − 32` when walking right, or at `its right edge` when walking left. **Solids in both halves are checked**, so a wall that is only in the bottom half also stops the twin in the top half.

#### 3. Camera

The camera keeps the twins between screen x 400 and 848, a "dead zone" in the middle of the screen:

- If the twins would be right of screen x 848 (`x_next − cam_x > 848`), the camera moves to `x_next − 848`.
- If they would be left of screen x 400, it moves to `x_next − 400`.
- It is then limited to 0–5120 (6400 − 1280), so the screen never shows anything past either end of the level.

When the twins walk past the edge of the dead zone, the camera moves by exactly as much as they do each tick, 4 pixels. The twins stay still on the screen and the level slides past at the same speed, so the scrolling is smooth. Near the ends of the level the camera stops and the twins walk to the edge of the screen instead.

#### 4. Jump or gravity

- If up is pressed **and** `on_ground` is 1, the new speed is **−15**: a jump.
- Otherwise gravity adds **1** to the speed, up to a limit of **12**.

`on_ground` is what stops jumping in mid-air. Holding up while landing jumps again straight away.

#### 5. Moving

`y_next = blkpos_y + vy_next`. This is signed arithmetic, because near the top of the screen `y_next` can briefly be negative.

#### 6. Landing on solids, and bumping into them

Every solid is checked at the twins' **new** x, from step 2.

**While falling** (speed above 0), the twins land on a solid if their feet were **at or above** its top edge before this tick (`blkpos_y + 32 ≤ top`), and are **at or below** it after (`y_next + 32 ≥ top`). Then `y_next` becomes `top − 32`, so they stand exactly on it, and `landed` becomes 1.

**While rising** (speed below 0), they bump into a solid if their head was **at or below** its bottom edge before this tick (`blkpos_y ≥ bottom`), and is **above** it after (`y_next < bottom`). Then `y_next` becomes `bottom`, so their head touches it, and the speed is set to 0.

Some details of these checks matter:

- **They check the whole path, not just the end point.** Moving up to 15 pixels per tick, the twins could pass straight through a 16-pixel platform between two ticks if only their final position were checked. Checking whether the feet or head *crossed* an edge catches that at any speed.
- **Solids in both halves are checked.** This is the twin rule: if either twin's half has something under them, both stop. If either twin's half has something above them, both bump their heads.
- **If two solids are crossed in one tick, the nearest wins.** After landing on the higher one, `y_next` is above the lower one's top edge, so the lower one no longer counts as crossed, and the same goes for heads.
- **Horizontal first, then vertical.** Side collisions use the old y, and landing and bumping use the new x, so the twins can never end up inside a solid, even moving diagonally into a corner. `level_check.py` confirms this for every reachable state.

#### 7. Ceiling and floor

- If `y_next` is above half y 10, the top of the frame, it is set to 10 and the speed to 0: the twins bump their heads.
- If `y_next` is at or below 326 (the floor, 400 − 10 − 64), it is set to 326 and `landed` becomes 1.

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

These numbers guide the level design: a climb of up to about 100 pixels with a gap of under 100 is comfortable, while a wall more than 120 pixels high cannot be jumped from the floor. A low ceiling limits a jump further: under a ceiling 60 pixels above the floor, the twins can only rise 28 pixels, not enough to clear a 32-pixel enemy.

### Health, firing and enemies

These are worked out on the same game tick as the movement. One extra combinational block runs first, and one runs after the movement.

#### Touching an enemy (before the movement)

Using the twins' current position, every live enemy is checked for overlap, in **both** halves, the same way walls are. If the twins are touching one, and `invul` is 0, that is a **hit**:

- `health` drops by 20, `invul` is set to 30 (half a second), and `knock` to 7.
- The **knockback** pushes the twins 8 pixels per tick away from the enemy for 8 ticks in all, 64 pixels, starting on the hit tick itself. It replaces walking, so the buttons cannot fight it. It still respects walls and the ends of the level. "Away" is decided by comparing the centres of the twins and the enemy.
- A **hop**: the vertical speed is set to −6 instead of jumping or applying gravity, so the twins rise 21 pixels and fall back.
- While `invul` is above 0, touching an enemy does nothing, and the twins **blink**: they are hidden whenever bit 2 of `invul` is 0, so 4 ticks on, 4 ticks off.
- If a hit would take health to 0 (health was 20 or less), the level **restarts** instead: every register goes back to its starting value.

#### Facing and the projectiles (after the movement)

1. **Facing:** left sets `facing_left`, right clears it, and with neither it stays. This happens even when a wall stops the twins.
2. **Moving:** each projectile in flight moves 16 pixels per tick, adding to its `bullet_dist`. It disappears once `bullet_dist` reaches 960, or at either end of the level. Its `y` never changes, so gravity does not affect it.
3. **Firing:** a fresh press of the centre button (it is down now but was not on the last tick) puts a new projectile into the **first free slot** of the 10, if there is one. It starts just in front of the twins at their new position, 8 pixels left of them or right next to their right edge, level with their middle (`y + 12`), and flies the way they face.
4. **Solids:** each projectile is checked against every solid, in **both** halves. If it overlaps one, it disappears.
5. **Enemies:** otherwise it is checked against every live enemy, in **both** halves. On a hit, it disappears. If that enemy had already been shot (`enemy_hit`), the enemy dies (`enemy_alive` cleared); otherwise `enemy_hit` is set. A projectile moving 16 pixels per tick cannot skip over a solid or an enemy at least 16 pixels wide.

#### Adding enemies

Enemies are listed in `level_pkg.sv` with the platforms and walls: raise `NUM_ENEMY` and add a line to the `enemy()` table. `game_top` and `drawcon` loop over all of them, so nothing else needs to change.

### Drawing (`drawcon.sv`)

For each pixel, `drawcon` first works out:

- `half_y`: screen y, or screen y − 400 in the bottom half,
- `in_bottom`: which half is being drawn,
- `world_x = draw_x + cam_x`: the level position this pixel shows.

Then it decides the colour from eight layers, front to back. The first layer with something at this pixel wins:

| Layer | Colour | Drawn when | Uses |
| --- | --- | --- | --- |
| 1. Health bar | Outline light grey (C,C,C); health left green (2,C,2); health lost dark red (5,1,1) | Screen x 20–223, half y 20–35, **bottom half only**. 2 pixels per point of health | **Screen** x, so it does not scroll |
| 2. Twins | Orange (F,8,0) | `world_x` and `half_y` are inside the 64×64 square at `blkpos_x`, `blkpos_y`, unless blinking | Level x |
| 3. Frame | White (F,F,F) | Within 10 pixels of the edge of either half | **Screen** x, so it does not scroll |
| 4. Projectiles | Yellow (F,E,3) | Inside any of the 8×8 projectiles, in **both** halves | Level x |
| 5. Enemies | Red (F,0,0), or darker (8,0,0) once shot | Inside a live enemy **that belongs to the half being drawn** | Level x |
| 6. Walls | Tile memory: dark brick (past), dark steel (future) | Inside a wall **in the half being drawn**, or in both | Level x |
| 7. Platforms | Tile memory: brick (past), steel panel (future) | Inside a platform **in the half being drawn**, or in both | Level x |
| 8. Background | Background memory: city at dusk (past), neon city (future) | Everywhere else | Screen x + half the camera position (parallax) |

- **Everything except the frame uses level x**, so it scrolls. The frame uses screen x, so it stays still and the level slides behind it. The frame is drawn in front of the walls and platforms for that reason.
- **The background scrolls at half speed** (parallax), so it looks further away than the level and the movement is easy to see.
- **Each platform and wall is only drawn in its own half** (unless it is in both), but in the physics it counts for both. That difference is the whole game mechanic.
- **A generate loop builds the comparators.** For each solid, enemy and projectile slot, `drawcon` uses a `for (genvar ...)` loop to build one fixed set of comparators, with the object's edges as constants worked out from `level_pkg` when the design is built.

### Why this suits an FPGA

- **All the checks happen at once.** The loops over the solids, enemies and projectiles do not run one after another in hardware. Vivado builds one set of comparators per object, all working in parallel; the loops only save writing them out. In the drawing logic, every pixel is compared against all 34 solids, 17 enemies and 10 projectile slots in the same 12-nanosecond clock cycle.
- **Timing.** At an earlier stage, with 15 solids, Vivado reported a worst negative slack (WNS) of **+8.1 ns** on the 11.98 ns pixel clock. The current level has more objects, so check the timing report after building it.
- **There is no frame buffer.** A 1280×800 image with 12 bits per pixel would need about 1.5 MB, more than the FPGA's block RAM. Working out each pixel's colour as it is sent needs no image memory at all.

## Sprites

The twins, enemies and projectiles are pictures stored in block RAM, as the demo marking scheme asks. The course's sprite guide (`classproject/sprites/README.md`) describes two ways to make a sprite memory: the Block Memory Generator IP, or code. This design uses code, `src/sprite_rom.sv`, because it needs no IP, works in the simulators, and changing a sprite only means regenerating a file. The converter also writes the course's `.coe` format, so switching to the Block Memory Generator would need no new files.

**From art to memory** (`sprites/sprite_convert.py`):

1. Cut the chosen frames out of the sprite sheets in `sprites/art/`, into 32 × 32 boxes (32 × 16 for the projectile), with the feet on the bottom row so animations do not wobble.
2. Reduce each colour to 12 bits, 4 each of red, green and blue, which is all the VGA port has.
3. Mark see-through pixels with one reserved colour, `F0F` (magenta), which is never drawn.
4. Store the frames one after another, each row by row, as in the course guide: pixel (x, y) of frame f is at address f × 1024 + y × 32 + x. Since 1024 and 32 are powers of two, the address is just the three numbers side by side: `{frame, row, column}`.

| Memory | Frames | Bits | Contents |
| --- | --- | --- | --- |
| `player.mem` | 27 | 331,776 | Past twin (DETECTIVE): idle 4, run 6, shoot 3, jump 1. Future twin (SCI_FI_CHARACTER): idle 4, run 6, shoot 2, jump 1 |
| `enemy.mem` | 8 | 98,304 | Alien knight (future) and NYPD detective (past), 4 idle frames each |
| `bullet.mem` | 8 | 49,152 | Fireball, 32 × 16 |
| `tiles.mem` | 2 | 49,152 | Platform and wall tiles, 24-bit words: {wall colour, platform colour}. Half 0 past (brick, dark brick), half 1 future (steel panel, dark steel) |
| `backgrounds.mem` | 2 | 786,432 | Backgrounds, 256 × 100 each, drawn 4 times as big. Address `{half, row, column}`; rows 100-127 unused |

All five together use about 40 of the board's 135 36-kilobit block RAMs. To change a sprite, edit the frame lists at the top of the converter or the art, run `python3 sprites/sprite_convert.py`, and check `sprites/preview/`. If frame numbers change, update the constants at the top of `game_top.sv` from `sprites/player.txt`.

**The memory delay.** A block RAM answers one clock cycle after it is asked, which the course guide warns about. Working out a sprite's address (comparing the pixel with every enemy or projectile, then subtracting) and reading the memory in the same cycle was too slow for the 83 MHz pixel clock: Vivado reported failing timing. So each lookup is split over two cycles. `drawcon` works out the address for the pixel **two** to the right and stores it in a register; in the next cycle the memory reads that address; its answer arrives just as that pixel is drawn. Whether the pixel is inside the sprite is delayed by two registers to match. This is pipelining: each step gets a whole clock cycle. The only pixels this gets wrong are the first two of each row, which are always under the white frame.

**Tiles.** Platforms and walls are filled with a repeating 32 × 32 picture drawn by `sprites/make_tiles.py` (original art, so no credits needed). The tile is fixed to the level, not the screen: the column is the level x mod 32 and the row is the half y mod 32, which are just the low 5 bits of each, so the bricks scroll with the level. Each memory word holds the wall colour and the platform colour for the same spot side by side, so the memory can be asked before knowing which kind of solid the next pixel is in. The address is `{half, row, column}`. To change the tiles, edit `make_tiles.py` and run `python3 sprites/make_tiles.py`.

**Backgrounds.** Each half has a 256 × 100 picture drawn by `sprites/make_backgrounds.py` (original art), shown 4 times as big: the picture position is the screen position with its 2 lowest bits dropped, so no division is needed. The picture is 256 wide, so the column wraps around by itself and the background repeats every 1024 pixels; it is drawn to join up seamlessly. It moves at half the camera's speed (`cam_x >> 1`), which makes it look further away (parallax). A full-screen picture at full size would need about 12 Mbit, more than the FPGA's 4.9 Mbit of block RAM; at a quarter of the size in each direction it needs 0.8 Mbit. Sky gradients are dithered, mixing the two nearest of the 4096 colours in a fixed pattern, so they do not show bands.

**Choosing the frame.** `game_top` picks each twin's frame once per tick: the jump frame in the air, the shooting pose for 0.2 s after firing, the run animation while left or right is held, and idle otherwise. A counter steps the animations 12 times a second; it counts 0 to 11, a multiple of every animation's length, so each one loops evenly. The top half shows the past twin's frame and the bottom half the future twin's, from the same position. Facing left reads each row backwards, so no mirrored copies are stored. Enemies face the twins, and are drawn at half brightness once shot.

**Art credits.** The character, enemy and projectile art comes from a previous Unity project. Record its original source and licence here before the report.

## Board I/O

`src/board_io.sv` shows the twins' health on the board as well as on the screen.

- **LEDs:** a health bar. All 16 are lit at full health and they go out from the left (LED 15) as health drops. LED `i` is lit while `health * 16 > i * 100`, one comparator per LED, so each LED is worth 6.25 health.
- **7-segment display:** `HP` on the two left digits and the health as a number on the right, for example `HP   100`, with leading zeros left blank. The tens and ones digits come from dividing by the constant 10, which synthesis builds as plain logic.
- **Multiplexing:** the 8 digits share the 7 segment wires (CA to CG), so only one digit can be lit at a time. A 16-bit counter on the 5 MHz clock picks the digit from its top 3 bits; each digit is lit for 1.6 ms and all 8 take 13 ms, about 76 times a second, so the eye sees them all at once. Anodes and segments are active low.
- The live simulator decodes the display and the LEDs into its window title, and its self-test checks they read `HP   100` and 16/16 at the start.

### Keyboard

`src/ps2_keyboard.sv` lets a plain wired USB keyboard, plugged into the board's **USB HOST** port, play the game alongside the buttons: the arrow keys or **WASD** move and jump, **space** fires, and **R** restarts the level (as does the board's **down** button). In `game_top` each control is the board button OR the matching key.

- The board's USB helper chip turns the keyboard into the old **PS/2** signal: a clock and a data wire (`PS2_CLK` F4, `PS2_DATA` B2), high when idle. Each byte is 11 bits (start 0, 8 data bits lowest first, parity, stop 1), read on the falling edges of the PS/2 clock.
- A key press sends the key's scan code; a release sends `F0` and then the code. Arrow keys send `E0` first. The module keeps one "held" flag per game key: left `E0 6B` or A `1C`, right `E0 74` or D `23`, up `E0 75` or W `1D`, down `E0 72` or S `1B`, fire: space `29`, reset: R `2D`.
- Both wires come from outside the FPGA, so they pass through two flip-flops (a synchroniser) first. If a byte stops half way, the bit count starts over after 1 ms with no clock edges.
- It runs on the 5 MHz clock, hundreds of times faster than the PS/2 clock, so no edge is missed.
- `sim/ps2_keyboard_tb.sv` pretends to be a keyboard, sending real PS/2 bytes, and checks presses, releases, arrows against WASD, keys held together, and recovery from a broken byte. Wireless keyboards, keyboards with a built-in hub and Bluetooth keyboards may not work with the board's USB chip.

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
| `LEVEL_W` | Width of the level: 6400 |
| `PLATFORM`, `WALL`, `TOP`, `BOTTOM`, `BOTH` | The kinds and halves used in the tables |
| `NUM_SOLID`, `solid(i)` | The number of platforms and walls (34), and the table of them |
| `solid_kind(i)`, `solid_half(i)`, `solid_x0(i)`, `solid_x1(i)`, `solid_y0(i)`, `solid_y1(i)` | Solid `i`'s kind, half, left edge, right edge (exclusive), top edge and bottom edge (exclusive) |
| `NUM_ENEMY`, `ENEMY_W`, `ENEMY_H`, `enemy(i)` | The number of enemies (17), their size (64×64), and the table of them |
| `enemy_half(i)`, `enemy_x0(i)`, `enemy_x1(i)`, `enemy_y(i)` | Enemy `i`'s half, left edge, right edge (exclusive) and top edge |

To change the level, edit the two tables in this file, then run `sim/standalone/level_check.py`, which reads them directly.

### `drawcon.sv`: drawing logic

| Port | Direction | Width | Purpose |
| --- | --- | --- | --- |
| `blkpos_x` | in | 13 | Level x of the twins' left edge |
| `blkpos_y` | in | 10 | Half y of the twins' top edge |
| `blk_visible` | in | 1 | 0 while the twins blink |
| `cam_x` | in | 13 | Level x shown at the left edge of the screen |
| `bullet_active`, `bullet_x`, `bullet_y` | in | 1, 13, 10 per slot | Which projectile slots are in flight, and their level x and half y |
| `enemy_alive`, `enemy_hit` | in | 1 per enemy | Which enemies are alive, and which have been shot once |
| `health` | in | 7 | Health left, for the health bar |
| `draw_x`, `draw_y` | in | 11, 10 | Screen pixel currently being drawn |
| `r`, `g`, `b` | out | 4 each | Colour of that pixel |

This module has no clock and no memory, so its output depends only on its current inputs. It works out `half_y`, `in_bottom` and `world_x`, then each layer (health bar, background, platforms and walls, enemies, projectiles, twins), and a final `always_comb` block picks the front-most layer. See [Drawing](#drawing-drawconsv) above.

### `game_top.sv`: top level

| Port | Direction | Width | Purpose |
| --- | --- | --- | --- |
| `clk` | in | 1 | 100 MHz board clock |
| `btn_c`, `btn_u`, `btn_d`, `btn_l`, `btn_r` | in | 1 each | Buttons, active high. Centre fires, up jumps, left and right walk. `btn_d` is not used yet |
| `pix_r`, `pix_g`, `pix_b`, `hsync`, `vsync` | out | | VGA connector |

It contains the following:

- **Pixel clock:** `clk_wiz_0` (instance `clk_div_83mhz`) makes the 83.46 MHz `pixclk` for `vga_out`.
- **Game clock:** `clk_wiz_1` (instance `clk_div_60hz`) makes a 5 MHz `slowclk`. A counter divides it further: `gameclk` toggles every 41,667 cycles, which gives 5 MHz ÷ (2 × 41,667) ≈ 60 Hz.
- **Game logic:** four `always_comb` blocks work out the next state (touching enemies; walking, knockback, walls and camera; jump, gravity, landing, ceiling and floor; facing and the projectile), and one `always_ff` on `gameclk` stores it. See [What happens on every game tick](#what-happens-on-every-game-tick) and [Health, firing and enemies](#health-firing-and-enemies).

All the movement constants are `localparam`s near the top of the file:

| Constant | Value | Meaning |
| --- | --- | --- |
| `X_STEP` | 4 | Walking speed, pixels per tick |
| `JUMP_V` | 15 | Upward speed at the start of a jump |
| `GRAVITY` | 1 | Added to the speed every tick |
| `MAX_FALL` | 12 | Fastest falling speed |
| `CAM_LEFT`, `CAM_RIGHT` | 400, 848 | The camera's dead zone, in screen x |
| `X_START`, `Y_START` | 40, 326 | Where the twins start |
| `FLOOR_Y`, `CEIL_Y` | 326, 10 | Lowest and highest `blkpos_y` |
| `MAX_HEALTH`, `ENEMY_DAMAGE` | 100, 20 | Starting health, and the cost of touching an enemy |
| `INVUL_TICKS` | 30 | Invulnerability after a hit (half a second) |
| `KNOCK_TICKS`, `KNOCK_STEP`, `KNOCK_HOP` | 8, 8, 6 | Knockback length in ticks, pixels per tick, and the hop's upward speed |
| `NUM_BULLETS` | 10 | The most projectiles in flight at once |
| `BULLET_SIZE`, `BULLET_SPEED`, `BULLET_RANGE` | 8, 16, 960 | A projectile's size, speed in pixels per tick, and how far it flies |

## How the design is tested

There are four kinds of test. All of them run on a Mac, Linux or Windows without Vivado.

> **The testbenches and the mutation test are out of date.** They were written for the previous test level and single projectile, so they now fail. They will be updated once the new level is settled. The level check and the interactive simulator's self-test are up to date.

1. **Testbenches** (`sim/*.sv`), each comparing the design against its own independent model:
   - `vga_out_tb` checks the counters, sync pulses, blanking and `curr_x`/`curr_y` on every clock cycle of two frames.
   - `drawcon_tb` checks the colour of **every pixel on the screen** for nine combinations: seven twin and camera positions, including the start, standing on a platform, standing on a wall, overlapping a platform and the frame, partway along the level and at its right end; and two combat states, with the projectile in front of a once-shot enemy and 40 health, and with the twins blinking, the enemy dead, no health and the projectile partly behind the frame.
   - `game_top_tb` presses buttons and checks the twins' position after each step: walking, a jump (15 pixels on the first tick, no second jump in mid-air, 120 pixels at the top, back on the floor), landing on platform 0, falling off it, each wall stopping the twins from either side (including wall 1, which is in the other half), standing on a wall, the camera following and stopping at both ends, and both ends of the level. For combat, it checks the facing direction, firing both ways, one projectile at a time, holding the button not firing again, the projectile's speed and range, hitting the enemy in the other half, two hits killing it, a dead enemy doing no harm, damage, blinking, the knockback's distance and direction, no damage while invulnerable, and the restart when health runs out. It also checks individual pixels at the VGA outputs, and the clock rates. A `teleport` task moves the twins past a wall so a test can start there, and `set_health` sets the health to test running out.
2. **The interactive simulator's self-test** (`run_live.sh --selftest`) presses keys in the real design running in Verilator and checks the picture.
3. **Mutation testing** (`mutation_test.py`) deliberately puts 80 different bugs into the design, one at a time, such as a wall that stops a pixel early, a camera that never moves, platforms drawn in both halves, an enemy that dies in one shot or a projectile that fires while the button is held, and checks that the testbenches catch every one. This shows the tests really check what they claim to.
4. **The level check** (`level_check.py`) reads the level straight from `level_pkg.sv`, and uses a Python model of the game logic to try every button combination from every state the twins can reach, about 94,000 states. It proves that every platform can be stood on, that the end of the level can be reached, and that the twins can never end up inside a solid. It also checks that every enemy stands on something in its own half, and reports the fastest possible finish. It leaves out enemies and projectiles: enemies are not solid and can always be shot, so they cannot block the way. When the current level was designed, the model was checked against the real SystemVerilog: along the fastest route through the whole level, 1772 ticks, the two agreed on the twins' position on every tick.

## Vivado setup

Menu names can differ slightly between Vivado versions. Vivado only runs on Windows and Linux, so on a Mac you need a lab PC or a remote machine. On **KAUST's Linux remote workstations**, open a terminal and run `module load xilinx`, then `vivado &`.

### 1. Create the project

1. **Create Project → Next**. Name it `vivado_project` and set the location to this repository's folder, which Git already ignores, or any folder of your own.
2. Select **RTL Project** and tick **Do not specify sources at this time**.
3. On the Default Part page, open the **Boards** tab and choose your board: **Nexys A7-100T** (part `xc7a100tcsg324-1`) or **Nexys A7-50T**. The pins used here are identical on both. If no boards are listed, choose the part on the **Parts** tab instead. **Finish**.

### 2. Add the design sources

1. **File → Add Sources… → Add or create design sources → Add Files**.
2. Select **all seven** files in `src/`: `vga_out.sv`, `drawcon.sv`, `game_top.sv`, `level_pkg.sv`, `sprite_rom.sv`, `board_io.sv` and `ps2_keyboard.sv`.
3. **Also add the five memory files** in `sprites/`: `player.mem`, `enemy.mem`, `bullet.mem`, `tiles.mem` and `backgrounds.mem`. Vivado lists them as *Memory Initialization Files*. Without them the sprites come out blank.
4. **Untick "Copy sources into project"**, so that edits go to the files Git tracks. **Finish**.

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

**What you should see:** two halves with city backgrounds, each with a white frame, and an orange twin standing on the floor at the left of each. A green health bar is in the top-left corner of the bottom half, and a red enemy stands near the start, in the bottom half only. The left and right buttons walk, up jumps and the centre button fires a yellow projectile. Walking into the enemy costs health, knocks the twins back and makes them blink; two shots kill it. Walking right, the level scrolls; brick and steel platforms alternate between the halves, and dark brick and dark steel walls stop both twins.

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
python3 sim/standalone/mutation_test.py    # injects 80 bugs and checks each is caught (takes 15-30 minutes)
python3 sim/standalone/level_check.py      # proves the level can be finished (takes a few seconds)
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
| Spacebar | `btn_c` (centre) | Fire |
| Esc | | Quits the simulator |

Do not touch the keyboard while `--selftest` runs: a real key press reaches the window and can make it fail.

**It runs slower than the real board**, because every pixel of every frame is simulated. It reaches about 12 fps on a recent Mac, compared with the board's 60, and the window title shows the current rate. The game logic keeps its real ratio of about one game tick per frame, so everything happens at the same fraction of real speed: jumps look floaty in the window but are normal on the board.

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

- **Clock domains:** the game state (`blkpos_x`, `blkpos_y`, `cam_x`) changes on `gameclk` but is read by logic producing pixels on `pixclk`, and the two clocks are not synchronised. If the state changes partway through a frame, that one frame can show the top of the picture in the old position and the bottom in the new one, a small tear. This comes with the structure in the handout. It is most visible on the projectile: the interactive simulator has shown it 16 pixels further on in the bottom half than in the top half, one tick's movement. On the board, the game tick and the frame run at almost the same rate, so the point where the picture splits drifts only slowly, and could stay in view for minutes at a time. If it becomes a problem, the state could be updated only during vertical blanking.
- **Button input:** buttons go straight into the game logic without a synchroniser. Reading them at only 60 Hz makes bounce a non-issue and problems very unlikely, but a two-flip-flop synchroniser would be the textbook addition.
- **Combinational outputs:** `pix_*`, `hsync` and `vsync` come from combinational logic, as the handout's `assign` statements specify, so they are not perfectly clean at the instant they change. Sprite memories will add a clock cycle of delay, so this alignment will need revisiting at that stage.
- **Walking and landing use the new x:** the landing check uses the position *after* walking and wall collisions. If it used the old position, walking off the edge of a wall while falling could put the twins inside the wall's corner.
