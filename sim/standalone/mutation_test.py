#!/usr/bin/env python3
"""Injects one bug at a time into a copy of the design and checks that the matching
testbench reports a failure. Shows that the testbenches can actually catch mistakes.
Requires Icarus Verilog (brew install icarus-verilog)."""
import concurrent.futures as cf
import pathlib
import shutil
import subprocess
import tempfile

repo = pathlib.Path(__file__).resolve().parents[2]
work = pathlib.Path(tempfile.mkdtemp(prefix="janus_mutants_"))
iverilog, vvp = shutil.which("iverilog"), shutil.which("vvp")

MUTANTS = [
    ("vga_out", "H_MAX 1680", "H_MAX       = 11'd1679", "H_MAX       = 11'd1680"),
    ("vga_out", "V_MAX 828", "V_MAX       = 10'd827", "V_MAX       = 10'd828"),
    ("vga_out", "H sync 137 long", "H_SYNC_END  = 11'd135", "H_SYNC_END  = 11'd136"),
    ("vga_out", "V sync 4 long", "V_SYNC_END  = 10'd2", "V_SYNC_END  = 10'd3"),
    ("vga_out", "H visible starts late", "H_VIS_START = 11'd336", "H_VIS_START = 11'd337"),
    ("vga_out", "H visible ends late", "H_VIS_END   = 11'd1615", "H_VIS_END   = 11'd1616"),
    ("vga_out", "V visible ends late", "V_VIS_END   = 10'd826", "V_VIS_END   = 10'd827"),
    ("vga_out", "hsync inverted", "? 1'b0 : 1'b1", "? 1'b1 : 1'b0"),
    ("vga_out", "vsync inverted", "? 1'b1 : 1'b0", "? 1'b0 : 1'b1"),
    ("vga_out", "curr_x off by one", "(hcount - H_VIS_START)", "(hcount - H_VIS_START + 11'd1)"),
    ("vga_out", "curr_y off by one", "(vcount - V_VIS_START)", "(vcount - V_VIS_START + 10'd1)"),
    ("vga_out", "no blanking", "assign pix_g = visible ? draw_g : 4'd0", "assign pix_g = draw_g"),
    ("vga_out", "channels swapped", "assign pix_b = visible ? draw_b", "assign pix_b = visible ? draw_g"),
    ("drawcon", "border 11 wide", "draw_x < BORDER", "draw_x <= BORDER"),
    ("drawcon", "right border missing", "draw_x >= SCREEN_W - BORDER ||", ""),
    ("drawcon", "block 33 wide", "draw_x < blkpos_x + BLK_SIZE", "draw_x <= blkpos_x + BLK_SIZE"),
    ("drawcon", "block 33 tall", "half_y < blkpos_y + BLK_SIZE", "half_y <= blkpos_y + BLK_SIZE"),
    ("drawcon", "background on top", "blk_r != 4'h0 || blk_g != 4'h0 || blk_b != 4'h0", "1'b0"),
    ("game_top", "X step 5", "X_STEP   = 4", "X_STEP   = 5"),
    ("game_top", "Y step 2", "Y_STEP   = 4", "Y_STEP   = 2"),
    ("game_top", "no left limit", "btn_l && blkpos_x >= X_MIN + X_STEP", "btn_l"),
    ("game_top", "no right limit", "btn_r && blkpos_x <= X_MAX - X_STEP", "btn_r"),
    ("game_top", "no top limit", "btn_u && blkpos_y >= Y_MIN + Y_STEP", "btn_u"),
    ("game_top", "no bottom limit", "btn_d && blkpos_y <= Y_MAX - Y_STEP", "btn_d"),
    ("game_top", "left/right swapped", "blkpos_x <= blkpos_x - X_STEP", "blkpos_x <= blkpos_x + X_STEP"),
    ("game_top", "centre button dead", "if (btn_c) begin", "if (1'b0) begin"),
    ("game_top", "wrong centre", "(SCREEN_W - BLK_SIZE) / 2", "SCREEN_W / 2"),
    ("game_top", "divider off", "tick_count == TICK_DIVIDE - 1", "tick_count == TICK_DIVIDE"),
    ("game_top", "VGA on slow clock", ".clk(pixclk)", ".clk(slowclk)"),
]

BENCHES = {
    "vga_out": [("vga_out_tb", ["src/vga_out.sv", "sim/vga_out_tb.sv"])],
    "drawcon": [("drawcon_tb", ["src/drawcon.sv", "sim/drawcon_tb.sv"])],
    "game_top": [("game_top_tb", ["src/vga_out.sv", "src/drawcon.sv", "src/game_top.sv",
                                  "sim/standalone/ip_stubs.sv", "sim/game_top_tb.sv"])],
}


def run(index):
    module, label, old, new = MUTANTS[index]
    root = work / f"m{index}"
    shutil.rmtree(root, ignore_errors=True)
    shutil.copytree(repo, root, ignore=shutil.ignore_patterns("out", ".git", "vivado_project"))
    path = root / "src" / f"{module}.sv"
    text = path.read_text()
    if old not in text:
        return label, "PATTERN NOT FOUND"
    path.write_text(text.replace(old, new, 1))
    for top, files in BENCHES[module]:
        binary = root / f"{top}.vvp"
        subprocess.run([iverilog, "-g2012", "-s", top, "-o", str(binary)] + [str(root / f) for f in files], check=True)
        try:
            out = subprocess.run([vvp, str(binary)], capture_output=True, text=True, timeout=500).stdout
        except subprocess.TimeoutExpired:
            return label, "CAUGHT (hang)"
        if "PASS" in out and "FAIL" not in out:
            return label, "SURVIVED"
    shutil.rmtree(root, ignore_errors=True)
    return label, "caught"


with cf.ThreadPoolExecutor(max_workers=8) as pool:
    results = list(pool.map(run, range(len(MUTANTS))))
for label, status in results:
    print(f"{status:18} {label}")
caught = sum(1 for _, s in results if s.lower().startswith("caught"))
print(f"{caught}/{len(results)} caught")
shutil.rmtree(work, ignore_errors=True)
