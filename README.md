# Project Janus A7 (working title)

A game written in SystemVerilog for the **Digilent Nexys A7** FPGA board, as the class project for CS256 (Computer Architecture). It is a simplified remake of an earlier game of mine, *Project Janus*, and recreates the idea behind the Nintendo DS game *Chronos Twins*: one player who exists in two points in time at once. See [the game concept](#game-concept).

**Current stage: split screen, platforms, walls, gravity and scrolling.** The design drives a 1280×800 @ 60 Hz VGA signal split into two 1280×400 halves. A twin (an orange 32×32 block) appears at the same spot in each half. Left and right walk, up jumps, and gravity pulls the twins down. The level is three screens wide (3840 pixels) with 12 grey platforms alternating between the halves and 3 brown walls. The twins land on a platform or wall in **either** half, so one twin can stand on thin air, and a wall in either half stops both. A camera scrolls the level smoothly to keep the twins between screen x 400 and 848; the white frame stays fixed while the level slides behind it. The centre button returns them to the start. Enemies, projectiles and sprites come later.

| Check | Status |
| --- | --- |
| All testbenches pass in Icarus Verilog and Verilator | Done |
| Maps to Xilinx 7-series cells in Yosys | Done |
| All three testbenches pass in Vivado's behavioural simulator | Done |
| Test on the board | Done: the picture and controls behave as in the interactive simulator, at the full 60 Hz |

## Contents

- [Game concept](#game-concept)
- [Contributions](#contributions)
- [Repository layout](#repository-layout)
- [How the design works](#how-the-design-works)
- [The modules](#the-modules)
- [Vivado setup](#vivado-setup)
- [Running the behavioural simulations](#running-the-behavioural-simulations)
- [Generating the bitstream and testing on the board](#generating-the-bitstream-and-testing-on-the-board)
- [Viewing the circuit](#viewing-the-circuit)
- [Troubleshooting](#troubleshooting)
- [Simulating without Vivado](#simulating-without-vivado)
- [Design notes and known limitations](#design-notes-and-known-limitations)

## Game concept

> This section describes the game as the project owner has explained it. Anything listed under [Not decided yet](#not-decided-yet) still needs a decision from the owner, so please do not treat suggestions here as settled.

### Inspiration

*Project Janus A7* is a simple recreation of [*Chronos Twins*](https://www.nintendoworldreport.com/game/1369/chronos-twins-nintendo-ds), a 2D platformer for the Nintendo DS, released in Europe in 2007 and developed by EnjoyUp Games. The DS has two screens, and the game used them to show the same player at two different points in time simultaneously.

### The twin mechanic

- **Two halves, two times.** The screen is split into a top half and a bottom half. Each half shows the same level at a different point in time, so each has its own platforms, walls and enemies.
- **One player, two bodies.** A copy of the player, a *twin*, appears in each half. The same buttons control both, and they always move together.
- **Locked physics.** The twins share a single physical state: they are always at the same position within their own half, and move with the same velocity.
- **What one twin hits, both feel.** If either twin runs into a wall, both stop, even if the other has nothing in front of it. If either twin lands on a platform, both stop falling, even if the other is left standing in mid-air.

**The challenge** is that neither half makes sense on its own. One half might show the player standing on nothing; the other half explains why. To get through a level, the player has to watch both halves at once.

For example, imagine three floating platforms that must be jumped across. The first is in the top half, the second in the bottom half, and the third in the top half again. Each half on its own has an impossible gap, but together they form a path.

### Combat

- The player can fire a **projectile** that travels horizontally across the screen.
- **Enemies are static.** They die when hit by a projectile.
- If the player runs into an enemy, the player **loses health**.

### How this maps to hardware

These follow from the mechanic, and should guide the design:

- **One position, not two.** The player's position and velocity are a single set of registers. Each half draws the player at that same position, offset into its own half. Two independent players that are kept in step would be more work and more error-prone.
- **Collisions combine both halves.** A point counts as solid for the player if it is solid in the top half **or** the bottom half, at the same position within the half. That single rule produces both the wall behaviour and the platform behaviour above.
- **Each half is 1280 × 400 pixels.** `drawcon` can tell which half it is drawing from `draw_y`, and the position within that half is `draw_y` for the top and `draw_y - 400` for the bottom.

### Not decided yet

The owner has yet to decide:

- **Controls:** up jumps, left and right walk, centre restarts. Which button fires is still open (down is free).
- **Projectiles:** do both twins fire? Does a projectile only affect enemies in its own half?
- **Enemies:** does an enemy exist in only one half, and can only the twin in that half collide with it?
- **Health:** is it shared? How is it shown, for example on screen, or using the board's LEDs or 7-segment display? And what happens when it runs out?
- **Levels:** one screen per level, or scrolling? What counts as finishing a level?
- **Movement:** first values in `game_top.sv`: walking 4 px per tick, jump speed 15 (about 120 px high), gravity 1 px per tick², falling speed capped at 12. Platforms are one-way: the twins jump up through them and land on top. Still to tune by playing.
- **Graphics:** which sprites to use, and where they come from.

### How the game covers the demo marking scheme

| Group Demo criterion (marks) | How the game covers it |
| --- | --- |
| User control of a moving object, respecting screen boundaries (2.5) | Done: the twins walk, jump and fall, and stay inside the border |
| A map or multiple objects, and interactions between them such as collisions (2.5) | Done in part: a scrolling three-screen map with platforms and walls, and the twin collision rule. Enemies and projectiles still to come |
| Extra features using other board inputs and outputs (2) | Not decided. Showing health on the LEDs or 7-segment display is one option |
| Use of sprites from a memory block (2) | The next stage: see `classproject/sprites/README.md` in the course material |
| Creative design ideas (1) | The twin mechanic itself |

### Notes for contributors and coding agents

- **Keep the handout's structure.** We are graded on following the course's structure. Keep `vga_out` as it is, keep all of `drawcon` combinational, and run game logic on the ~60 Hz `gameclk` in `game_top`. The handout allows moving game logic into its own module if that helps. Keep the handout's names, such as `curr_x`, `draw_r` and `blkpos_x`, wherever they still apply.
- **Keep the tests working.** Update the testbenches in `sim/` along with the code, and make sure `sim/standalone/run_sims.sh` passes. Add matching bugs to `sim/standalone/mutation_test.py` for new logic. If you add a top-level input, also add a key for it in `sim/standalone/live/live_main.cpp`.
- **Keep this README current**, including the status table and the list below.
- **Record what you did** in [Contributions](#contributions), because the written reports are individual, and each of us has to explain our own part.

## Contributions

| Work | By |
| --- | --- |
| VGA output, drawing logic, moving block, testbenches, interactive simulator, this README | shayanalihassan, with Claude Code (an AI coding assistant) |
| Split screen with twins; platforms, gravity, jumping and the shared landing rule; three-screen level with a scrolling camera; walls; updated tests | YousefAlkhunaizi123, with Claude (an AI assistant) |

## Repository layout

```
projectjanus_fpga/
├── src/                     Design sources (these go on the FPGA)
│   ├── game_top.sv          Top level: clocks, position logic, wiring
│   ├── vga_out.sv           Sync pulses, current pixel coordinates, blanking
│   ├── drawcon.sv           Decides the colour of each pixel
│   └── level_pkg.sv         Level width, platforms and walls, shared by drawcon and game_top
├── sim/                     Testbenches for Vivado
│   ├── vga_out_tb.sv        Checks all VGA timing, cycle by cycle
│   ├── drawcon_tb.sv        Checks every pixel for several block positions
│   ├── game_top_tb.sv       Checks clocks, block movement and limits, output pixels
│   └── standalone/          Only for simulating WITHOUT Vivado. Do not add to the project
│       ├── ip_stubs.sv      Stand-ins for the Clocking Wizards and BUFG
│       ├── frame_dump_tb.sv Saves simulated frames as images
│       ├── ppm_to_png.py    Converts those frames to PNG
│       ├── run_sims.sh      Runs everything with Icarus Verilog
│       ├── mutation_test.py Injects bugs to prove the testbenches catch them
│       └── live/            Interactive simulator: play the design in a window
│           ├── run_live.sh  Builds and runs it
│           ├── live_main.cpp The window, keyboard input and "monitor" logic
│           └── live_stubs.sv Stand-ins for the Clocking Wizards and BUFG
└── constraints/
    └── nexys_a7.xdc         Pin mapping (Digilent's master file, with used lines enabled)
```

The Clocking Wizard IP is **not** in the repository. Everyone generates it in their own Vivado project by following the steps below.

## How the design works

```
                ┌───────────────────────────── game_top ─────────────────────────────┐
 btn_c,u,d,l,r  │  ┌──────────┐ blkpos_x ┌─────────┐ draw_r,g,b ┌─────────┐ pix_r,g,b │
 ───────────────┼─▶│ position │─────────▶│ drawcon │───────────▶│ vga_out │───────────┼─▶ VGA
                │  │  logic   │ blkpos_y │         │            │         │ hsync     │
                │  └────▲─────┘          │         │◀───────────│         │ vsync     │
                │       │ gameclk ~60 Hz └─────────┘ curr_x,y   └────▲────┘           │
                │  ┌────┴──────┐                                     │ pixclk 83.46 MHz
                │  │  ÷ counter│                                     │                │
                │  └────▲──────┘                                     │                │
                │       │ slowclk 5 MHz                              │                │
                │  ┌────┴──────┐                              ┌──────┴────┐           │
                │  │ clk_wiz_1 │                              │ clk_wiz_0 │           │
                │  └────▲──────┘                              └──────▲────┘           │
 clk 100 MHz    │       └───────────────┬────────────────────────────┘                │
 ───────────────┼──────────────────▶ [BUFG]                                           │
                └─────────────────────────────────────────────────────────────────────┘
```

A VGA monitor does not store an image. It is sent one pixel at a time, left to right and top to bottom, 60 times a second, and each pixel's colour must be on the wires at the moment that pixel is being drawn. There is no frame buffer here: the colour of every pixel is worked out **live, while it is being sent**.

Every 12 nanoseconds, this happens:

1. `vga_out` counts one pixel further and reports its position as `curr_x` and `curr_y`.
2. `drawcon` asks "what colour belongs at that position?", given the block's position.
3. `vga_out` puts that colour on the output pins, or black if the position is off-screen.

Separately, about 60 times a second, the position logic reads the buttons and updates the block's position. The next frame automatically draws the block in its new place, so nothing has to be "erased".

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

### `drawcon.sv`: drawing logic

| Port | Direction | Width | Purpose |
| --- | --- | --- | --- |
| `blkpos_x`, `blkpos_y` | in | 11, 10 | Top-left corner of the block |
| `draw_x`, `draw_y` | in | 11, 10 | Pixel currently being drawn |
| `r`, `g`, `b` | out | 4 each | Colour of that pixel |

This module has no clock and no memory, so its output depends only on its current inputs. It has three `always_comb` blocks:

1. **Background (`bg_r,g,b`):** white if the pixel is within 10 pixels of a screen edge, otherwise navy.
2. **Block (`blk_r,g,b`):** orange if the pixel is inside the 32×32 square starting at `blkpos`, otherwise 0.
3. **Combine (`r,g,b`):** if the block colour is non-zero, use it. Otherwise use the background. A value of 0 therefore means "transparent", and more objects can be layered the same way later.

### `game_top.sv`: top level

| Port | Direction | Width | Purpose |
| --- | --- | --- | --- |
| `clk` | in | 1 | 100 MHz board clock |
| `btn_c`, `btn_u`, `btn_d`, `btn_l`, `btn_r` | in | 1 each | Buttons, active high |
| `pix_r`, `pix_g`, `pix_b`, `hsync`, `vsync` | out | | VGA connector |

It contains the following:

- **Pixel clock:** `clk_wiz_0` (instance `clk_div_83mhz`) makes the 83.46 MHz `pixclk` for `vga_out`.
- **Game clock:** `clk_wiz_1` (instance `clk_div_60hz`) makes a 5 MHz `slowclk`. A counter divides it further: `gameclk` toggles every 41,667 cycles, which gives 5 MHz ÷ (2 × 41,667) ≈ 60 Hz.
- **Position logic:** an `always_ff` block on `gameclk`:
  - The centre button sets the block back to the centre, (624, 384), and takes priority over everything.
  - Otherwise, a direction button moves the block by 4 pixels per tick, provided the move stays inside the limits.

**Why the block stops 2 pixels from the border:** the block's top-left corner must stay between 10 and 1238 horizontally, and 10 and 758 vertically. It starts on a multiple of 4 and moves in steps of 4, so the closest positions it can reach are 12 and 1236, and 12 and 756. That leaves a matching 2-pixel gap on all four sides, so it never touches the border.

## Vivado setup

Menu names can differ slightly between Vivado versions. Vivado only runs on Windows and Linux, so on a Mac you need a lab PC or a virtual machine.

### 1. Create the project

1. **Create Project → Next**. Name it `vivado_project` and set the location to this repository's folder. Git already ignores that folder.
2. Select **RTL Project** and tick **Do not specify sources at this time**.
3. On the Default Part page, open the **Boards** tab and choose your board: **Nexys A7-100T** (part `xc7a100tcsg324-1`) or **Nexys A7-50T**. The pins used here are identical on both. **Finish**.

### 2. Add the design sources

1. **File → Add Sources… → Add or create design sources → Add Files**.
2. Select the four files in `src/`.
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
| `drawcon_tb` | Every pixel on screen, for four block positions | 4.1 ms | No |
| `game_top_tb` | Clock rates, movement in all directions, all four limits, centre button, pixels at the outputs | About 25 ms | Yes |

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
3. When it finishes, check **Open Implemented Design → Report Timing Summary**. **WNS** (Worst Negative Slack) should be 0 or positive. A negative number means part of the design is too slow for its clock.
4. Connect the board's **PROG/UART** micro-USB port to your computer and connect a VGA cable to a monitor. Turn the board on.
5. Click **Open Hardware Manager → Open Target → Auto Connect → Program Device**, choose your device, leave the suggested `.bit` file and click **Program**.

**What you should see:** a white border, a navy background and an orange square in the centre. The four direction buttons move the square, which stops just before the border. The centre button returns it to the middle.

### Warnings you can expect

You may see these, and they should not stop the design working:

- **Clock overridden or redefined** on `clk`: the XDC and the wizards both describe the same 100 MHz clock.
- **Registers with no clock defined** (`no_clock` in the timing checks), for the block position registers: `gameclk` is made by a counter rather than a clock primitive, as the handout specifies, so Vivado does not analyse its timing. At about 60 Hz this is not a concern. See [the notes](#design-notes-and-known-limitations).
- **Missing input or output delays** on the buttons and VGA pins: these are not constrained.
- **Sequential element removed** for `blkpos_x[1:0]` and `blkpos_y[1:0]`: these bits are always 0, because the block moves in steps of 4 from a multiple of 4.

## Viewing the circuit

To compare the design with the handout's block diagram, use the elaborated schematic, which shows the design as you wrote it before it is mapped to FPGA cells:

1. Make sure `game_top` is the top module under *Design Sources*.
2. In the Flow Navigator, click **RTL ANALYSIS → Open Elaborated Design**, then **Schematic**.
3. Click the **+** on a block's corner to look inside it.

The named blocks are `u_vga`, `u_drawcon`, `clk_div_83mhz` and `clk_div_60hz`. The position logic and the ÷ counter have no block of their own, because they are written directly in `game_top`, as the handout specifies. They appear as loose registers, adders and multiplexers such as `blkpos_x_reg` and `tick_count_reg`.

To save the schematic that is currently open as a PDF, run this in the Tcl Console:

```tcl
write_schematic -format pdf -orientation landscape -force schematic.pdf
```

## Troubleshooting

| Symptom | Things to check |
| --- | --- |
| Errors mentioning `IBUF`, overlapping instances, or placement of a clock pin and MMCM | Both wizards must have **Source = No buffer**. Re-customise them, then regenerate. |
| `clk_wiz_0` or `clk_wiz_1` not found | Component names must match exactly, and the IP must be generated. |
| Monitor says "no signal" or "out of range" | Check the cable and input source. Check that the monitor supports 1280×800, since a few do not. Check the bitstream was programmed. **If you use a VGA-to-HDMI converter, it needs its own power**, usually through a separate USB cable. Without it, there is no picture at all. |
| Picture is shifted or unstable | Check `clk_wiz_0` really is 83.46 MHz and is driving `vga_out`. Run `vga_out_tb`. |
| Picture is there but the block does not move | Check the button pins in the XDC, and that `clk_wiz_1` is generated and running at about 5 MHz. |
| Block moves much too fast or slow | `TICK_DIVIDE` should be `frequency of clk_wiz_1 in Hz ÷ 120`. |
| `game_top_tb` reports a wrong period | Allow the wizards longer to lock by raising the `#200us` wait in the testbench. |

## Simulating without Vivado

You can run every testbench on any computer, including a Mac, using [Icarus Verilog](https://steveicarus.github.io/iverilog/):

```bash
brew install icarus-verilog
sim/standalone/run_sims.sh                 # all testbenches, plus frames saved as PNGs in sim/standalone/out/
python3 sim/standalone/mutation_test.py    # injects 51 bugs and checks each is caught
```

These use simple stand-ins for the Clocking Wizards (`sim/standalone/ip_stubs.sv`), so they test the logic and not the real clocks. They do not replace running the design in Vivado and on the board.

### Playing the design in a window

The interactive simulator runs the real `game_top` and shows its VGA outputs in a window, so you can try the game logic with your keyboard. It uses [Verilator](https://www.veripool.org/verilator/) rather than Icarus Verilog, which is far too slow for this.

```bash
brew install verilator sdl2
sim/standalone/live/run_live.sh              # play
sim/standalone/live/run_live.sh --selftest   # automatic check of the keys and picture
```

| Key | Board button |
| --- | --- |
| Arrow keys | `btn_u`, `btn_d`, `btn_l`, `btn_r` |
| Spacebar | `btn_c` (centre) |
| Esc | Quits the simulator |

**It runs slower than the real board**, because every pixel of every frame is simulated. It reached about 15 fps on an Apple M5 Pro, compared with the board's 60, and the window title shows the current rate. The game logic keeps its real ratio of about one game tick per frame, so everything happens at the same fraction of real speed: at 15 fps, the block moves about a quarter as fast as on the board.

It builds from the source files each time, so any change to `src/` is included the next time you run it. Like a monitor, it only uses the top-level outputs and finds its place in each frame from `hsync` and `vsync`, so broken sync gives a broken picture.

This tests the logic only. It replaces the clocks with simple stand-ins, and has no real pins, cable or monitor, so it cannot find problems in those.

## Design notes and known limitations

### Why the BUFG is there

**This is the one intentional difference from the handout's circuit.** The handout's diagram connects the board clock directly to both clock dividers. By default each Clocking Wizard inserts its own input buffer, and forum reports describe conflicts when two IP cores each put an input buffer on the same pin. So the design has one `BUFG` between the `clk` pin and both wizards, with each wizard's input set to **No buffer**. Everything else, including the two dividers, is as the diagram shows.

I did not find a source covering this exact two-wizard case, so treat it as a precaution. Behavioural simulation cannot settle it, because buffer and placement conflicts only appear during implementation. To test the literal handout wiring, use a **copy** of the project:

1. Use **File → Project → Save As** to copy the project outside this repository, and make sure the copy's `game_top.sv` is not the file in `src/`.
2. In that copy, delete the `BUFG` line and connect both `.clk_in1` ports to `clk`.
3. Re-customise both wizards by double-clicking them in the Sources pane, set **Source** back to **Single ended clock capable pin**, then regenerate them.
4. Run **Generate Bitstream**, and check the **Messages** tab for errors and critical warnings.
5. If it builds, test it on the board. A stable picture shows `clk_wiz_0` is working, and a moving block shows `clk_wiz_1` is working.

If all of that succeeds, the literal wiring can replace this arrangement.

### Other notes

- **Clock domains:** `blkpos_x` and `blkpos_y` change on `gameclk` but are read by logic producing pixels on `pixclk`, and the two clocks are not synchronised. If a position changes partway through a frame, the block can be drawn with a small tear for that one frame. This comes with the structure in the handout and should not be noticeable. If it ever is, the position could be updated only during vertical blanking.
- **Button input:** buttons go straight into the position logic without a synchroniser. Reading them at only 60 Hz makes bounce a non-issue and problems very unlikely, but a two-flip-flop synchroniser would be the textbook addition.
- **Combinational outputs:** `pix_*`, `hsync` and `vsync` come from combinational logic, as the handout's `assign` statements specify, so they are not perfectly clean at the instant they change. Sprite memories will add a clock cycle of delay, so this alignment will need revisiting at that stage.
