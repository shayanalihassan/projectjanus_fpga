# Project Janus: FPGA Ver.

A two-screen platformer written in SystemVerilog for the **Digilent Nexys A7** FPGA board, built for the class project of CS256 Digital Design and Computer Architecture at KAUST.

![The game running in the Verilator simulator](docs/screenshot.png)

The game is inspired by the Nintendo DS game [*Chronos Twins*](https://en.wikipedia.org/wiki/Chronos_Twins) ([longplay](https://www.youtube.com/watch?v=aCbCB-6hZIU)), and is a simplified remake of *Project Janus*, an earlier Unity game by Shayan. One player exists at two points in time at once: the screen is split into the **past** (top half) and the **future** (bottom half), with a copy of the player, a *twin*, in each.

The twins share one body. They are controlled together, and whatever one of them hits, both feel. If a wall in either half blocks one twin, both stop. If a platform in either half catches one twin, both stop falling, so the other is left standing on thin air. Each half on its own often looks impossible, so you have to watch both to find a way through the five-screen level, past enemies that only one half can see.

- **Move and jump** across platforms, walls and ceilings that exist in the past, the future, or both.
- **Fire** projectiles, up to 10 at once. Enemies stand still and take two hits to kill.
- **Health:** touching an enemy costs 20 of your 100 health, with a knockback and a moment of invulnerability. At 0, the level restarts.
- Health is shown on screen, on the board's **16 LEDs** as a bar, and on the **7-segment display** as `HP 100`.
- Animated **sprites**, tiled platforms and scrolling backgrounds, all drawn from block RAM.

There is more detail on every module, the game logic and the design decisions in [`README_DETAILED.md`](README_DETAILED.md), which is kept for reference.

## Controls

| Action | Board button | USB keyboard |
| --- | --- | --- |
| Walk | Left, right | Left and right arrows, or A and D |
| Jump | Up | Up arrow, or W |
| Fire | Centre | Space |
| Restart the level | Down | R |

A plain wired USB keyboard goes in the board's **USB HOST** port. Wireless keyboards, and keyboards with a built-in hub, may not work.

## Vivado setup

Vivado runs on Windows and Linux only. Menu names can differ slightly between versions; the project was built with Vivado 2020.2. On KAUST's Linux remote workstations, run `module load xilinx`, then `vivado &`.

1. **Create the project:** choose **Create Project**, then **RTL Project**, and tick **Do not specify sources at this time**. On the **Boards** tab, choose **Nexys A7-100T** (part `xc7a100tcsg324-1`) or **Nexys A7-50T**.
2. **Add the design sources:** use **File → Add Sources… → Add or create design sources → Add Files**. Select all seven files in `src/`, **and** the five `.mem` files in `sprites/` (without them the sprites come out blank). Untick **Copy sources into project**.
3. **Create the two Clocking Wizards** from the **IP Catalog** (search for *Clocking Wizard*). For both, keep the input at 100 MHz, set **Source** to **No buffer**, enable `clk_out1`, and untick `reset` and `locked`:

   | Component Name | `clk_out1` |
   | --- | --- |
   | `clk_wiz_0` | 83.46 MHz (the pixel clock) |
   | `clk_wiz_1` | 5 MHz (divided down to the 60 Hz game clock) |

   Both wizards share one clock buffer in `game_top.sv`, which is why their input must be **No buffer**. If `clk_wiz_1` does not come out at exactly 5 MHz, set `TICK_DIVIDE` in `game_top.sv` to that frequency in Hz ÷ 120.
4. **Add the constraints:** use **File → Add Sources… → Add or create constraints**, select `constraints/nexys_a7.xdc`, and untick the copy option. It already enables the clock, buttons, VGA port, LEDs, 7-segment display and keyboard pins.
5. **Set the top module:** right-click `game_top` under *Design Sources* and choose **Set as Top**.

## Running the behavioural simulations

Add the `.sv` files directly in `sim/` (not `sim/standalone/`) with **File → Add Sources… → Add or create simulation sources**. To run one:

1. Right-click the testbench under *Simulation Sources* and choose **Set as Top**.
2. Click **Run Simulation → Run Behavioral Simulation**.
3. Type `run all` in the **Tcl Console**. The testbench prints `PASS` or `FAIL` at the end.

`vga_out_tb` (VGA timing on every cycle of two frames) and `ps2_keyboard_tb` (keyboard input) pass on the final design. `drawcon_tb` and `game_top_tb` were written for an earlier version of the level, so they no longer match the final game.

To see the waveforms, right-click `uut` in the **Scope** window and choose **Add to Wave Window**, restart, then use `run 25 us` (one line, with `hcount` wrapping at 1679) or `run 17 ms` (a whole frame).

## Generating the bitstream and playing on the board

1. Click **PROGRAM AND DEBUG → Generate Bitstream** and accept the prompts. This takes a few minutes.
2. Optionally, check **Open Implemented Design → Report Timing Summary**: the worst negative slack (WNS) should be 0 or positive. The final build gave +0.353 ns.
3. Connect the board's **PROG/UART** port to your computer and a VGA monitor to the VGA port, and switch the board on.
4. Click **Open Hardware Manager → Open Target → Auto Connect → Program Device**, and program `game_top.bit` (in `<project>.runs/impl_1/`).

If you use a **VGA-to-HDMI converter**, it needs its own power, usually through a separate USB cable, or there is no picture at all.

Warnings about the clock being redefined, registers with no clock (the game clock is made by a counter), and missing input or output delays are expected, and do not stop the design working.

**From a Mac:** Vivado does not run on macOS, but the free [openFPGALoader](https://github.com/trabucayre/openFPGALoader) can program a bitstream built elsewhere:

```bash
brew install openfpgaloader
openFPGALoader -b nexys_a7_100 game_top.bit     # nexys_a7_50 for the 50T board
```

## Simulating without Vivado

### Playing the game in a window

The interactive simulator runs the real design with [Verilator](https://www.veripool.org/verilator/) and shows its VGA output in a window, with the keyboard standing in for the board's buttons (the same keys as above). The window title also shows the LEDs and the 7-segment display.

```bash
brew install verilator sdl2
sim/standalone/live/run_live.sh              # play
sim/standalone/live/run_live.sh --selftest   # automatic check of the keys and picture
```

It simulates every pixel of every frame, so it runs at about 6 frames per second on a recent Mac, compared with 60 on the board. The whole game runs at that same fraction of real speed. It only tests the logic: the clocks are replaced by simple stand-ins, and there are no real pins or monitor.

If the build fails on a Mac with `'cstddef' file not found`, update macOS, or run `export CPLUS_INCLUDE_PATH="$(xcrun --show-sdk-path)/usr/include/c++/v1"` first.

### Testbenches and the level check

```bash
brew install icarus-verilog
sim/standalone/run_sims.sh                 # the testbenches, with Icarus Verilog
python3 sim/standalone/level_check.py      # proves the level can be finished, in a few seconds
```

As in Vivado, `vga_out_tb` and `ps2_keyboard_tb` pass, while `drawcon_tb` and `game_top_tb` report `FAIL` because they describe an earlier version of the level. `level_check.py` reads the level from `src/level_pkg.sv`, so run it again after changing the level.

## Credits

Built by Shayan Ali Hassan and Yousef Alkhunaizi, with the help of AI coding assistants (Claude Code and Claude).

- Past twin and enemies: [2D Platformer Detective Character Sprite](https://momongaa.itch.io/2d-platformer-detective-character-sprite) by MOMONGA.
- Future twin and enemies: [2D Platformer Shooter Space Combat Suit Character Sprite](https://momongaa.itch.io/2d-platformer-shooter-space-combat-suit-character-sprite) by MOMONGA.
- Projectile: [Fire Pixel Bullet 16x16](https://bdragon1727.itch.io/fire-pixel-bullet-16x16) by BDragon1727.
- The tiles and backgrounds are original art, drawn by the scripts in `sprites/`.
