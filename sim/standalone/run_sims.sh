#!/usr/bin/env bash
# Runs every testbench with Icarus Verilog, without needing Vivado.
# Usage: sim/standalone/run_sims.sh        (requires: brew install icarus-verilog)
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$here/../.."
out="$repo/sim/standalone/out"
mkdir -p "$out"

run() {
    local top="$1"
    shift
    echo "=== $top ==="
    iverilog -g2012 -s "$top" -o "$out/$top.vvp" "$@"
    (cd "$out" && vvp "$top.vvp")
}

src="$repo/src"

# The sprite memories load their .mem files by name, and the testbenches run in $out
cp "$repo"/sprites/*.mem "$out/"

run vga_out_tb "$src/vga_out.sv" "$repo/sim/vga_out_tb.sv"
run ps2_keyboard_tb "$src/ps2_keyboard.sv" "$repo/sim/ps2_keyboard_tb.sv"
run drawcon_tb "$src/level_pkg.sv" "$src/sprite_rom.sv" "$src/drawcon.sv" "$repo/sim/drawcon_tb.sv"
run game_top_tb "$src/vga_out.sv" "$src/level_pkg.sv" "$src/sprite_rom.sv" "$src/drawcon.sv" "$src/board_io.sv" "$src/ps2_keyboard.sv" "$src/game_top.sv" \
    "$here/ip_stubs.sv" "$repo/sim/game_top_tb.sv"
run frame_dump_tb "$src/vga_out.sv" "$src/level_pkg.sv" "$src/sprite_rom.sv" "$src/drawcon.sv" "$src/board_io.sv" "$src/ps2_keyboard.sv" "$src/game_top.sv" \
    "$here/ip_stubs.sv" "$here/frame_dump_tb.sv"

for frame in start combat hurt moved; do
    python3 "$here/ppm_to_png.py" "$out/frame_$frame.ppm" "$out/frame_$frame.png"
done
rm -f "$out"/*.ppm
echo "Frames saved in $out"
