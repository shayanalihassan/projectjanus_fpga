#!/usr/bin/env bash
# Builds and runs the interactive simulator.
# Usage: sim/standalone/live/run_live.sh [--selftest]    (requires: brew install verilator sdl2)
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$here/../../.."
out="$repo/sim/standalone/out/live"
mkdir -p "$out"

for tool in verilator sdl2-config; do
    if ! command -v "$tool" > /dev/null; then
        echo "$tool not found. Install with: brew install verilator sdl2" >&2
        exit 1
    fi
done

verilator --cc --exe --build -j 0 -O3 --x-assign fast --x-initial fast --noassert \
    -Wno-fatal -Wno-WIDTH -Wno-WIDTHTRUNC -Wno-WIDTHEXPAND \
    --top-module game_top --Mdir "$out" -o janus_live \
    -CFLAGS "-O3 $(sdl2-config --cflags)" -LDFLAGS "$(sdl2-config --libs) -Wl,-rpath,$(sdl2-config --prefix)/lib" \
    "$repo/src/vga_out.sv" "$repo/src/level_pkg.sv" "$repo/src/sprite_rom.sv" "$repo/src/drawcon.sv" "$repo/src/board_io.sv" "$repo/src/ps2_keyboard.sv" \
    "$repo/src/game_top.sv" \
    "$here/live_stubs.sv" "$here/live_main.cpp" > "$out.log" 2>&1 || {
    cat "$out.log" >&2
    exit 1
}

# The sprite memories load their .mem files by name, from the sprites folder
cd "$repo/sprites"
"$out/janus_live" "$@"
