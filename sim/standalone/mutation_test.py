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
    ("drawcon", "block 33 wide", "world_x < blkpos_x + BLK_SIZE", "world_x <= blkpos_x + BLK_SIZE"),
    ("drawcon", "block 33 tall", "half_y < blkpos_y + BLK_SIZE", "half_y <= blkpos_y + BLK_SIZE"),
    ("drawcon", "background on top", "blk_r != 4'h0 || blk_g != 4'h0 || blk_b != 4'h0", "1'b0"),
    ("game_top", "X step 5", "X_STEP   = 4", "X_STEP   = 5"),
    ("game_top", "no left limit", "btn_l && blkpos_x >= X_MIN + X_STEP", "btn_l"),
    ("game_top", "no right limit", "btn_r && blkpos_x <= X_MAX - X_STEP", "btn_r"),
    ("game_top", "left/right swapped", "x_next = blkpos_x - X_STEP", "x_next = blkpos_x + X_STEP"),
    ("game_top", "no restart when out of health", "if (dead) begin", "if (1'b0) begin"),
    ("game_top", "divider off", "tick_count == TICK_DIVIDE - 1", "tick_count == TICK_DIVIDE"),
    ("drawcon", "platforms invisible", "plat_r = 4'hA;", "plat_r = 4'h0;"),
    ("drawcon", "platforms in both halves", "(plat_half(i) == 1) == in_bottom &&", "1'b1 &&"),
    ("drawcon", "platform layer skipped", "end else if (plat_r != 4'h0 || plat_g != 4'h0 || plat_b != 4'h0) begin", "end else if (1'b0) begin"),
    ("game_top", "wrong start", "X_START  = 12'd40", "X_START  = 12'd44"),
    ("game_top", "no gravity", "vy_next = vel_y + GRAVITY;", "vy_next = vel_y;"),
    ("game_top", "jump in mid-air", "if (btn_u && on_ground)", "if (btn_u)"),
    ("game_top", "low jump", "JUMP_V   = 15", "JUMP_V   = 14"),
    ("game_top", "platforms ignored", "if (vy_next > 0) begin", "if (1'b0) begin"),
    ("game_top", "land at wrong height", "y_next = plat_y(i) - BLK_SIZE;", "y_next = plat_y(i) - BLK_SIZE + 1;"),
    ("game_top", "sinks into floor", "y_next = FLOOR_Y;", "y_next = FLOOR_Y + 1;"),
    ("game_top", "never leaves ground", "on_ground <= landed;", "on_ground <= 1'b1;"),
    ("drawcon", "frame scrolls", "assign in_frame = draw_x < BORDER", "assign in_frame = world_x < BORDER"),
    ("drawcon", "frame behind platforms", "end else if (in_frame) begin", "end else if (1'b0) begin"),
    ("drawcon", "platforms do not scroll", "world_x >= plat_x0(i) && world_x < plat_x1(i)", "draw_x >= plat_x0(i) && draw_x < plat_x1(i)"),
    ("drawcon", "no background dots", "world_x[5:1] == 5'd16", "world_x[5:1] == 5'd17"),
    ("game_top", "camera never moves", "cam_x     <= cam_next[11:0];", "cam_x     <= cam_x;"),
    ("game_top", "camera lags", "CAM_RIGHT = 848", "CAM_RIGHT = 852"),
    ("game_top", "camera runs off the end", "if (cam_next > CAM_MAX)            cam_next = CAM_MAX;", ""),
    ("game_top", "platform hitbox shifted", "if (x_next + BLK_SIZE > plat_x0(i) && x_next < plat_x1(i) &&", "if (blkpos_x + BLK_SIZE > plat_x0(i) + 200 && blkpos_x < plat_x1(i) &&"),
    ("drawcon", "walls invisible", "wall_r = 4'h8;", "wall_r = 4'h0;"),
    ("drawcon", "walls in both halves", "(wall_half(i) == 1) == in_bottom &&", "1'b1 &&"),
    ("drawcon", "walls float", "half_y >= wall_y(i)) begin", "half_y >= wall_y(i) && half_y < wall_y(i) + 16) begin"),
    ("game_top", "walls do not block", "blkpos_y + BLK_SIZE > wall_y(i)) begin", "1'b0) begin"),
    ("game_top", "wall stops one pixel early", "x_next = wall_x0(i) - BLK_SIZE;", "x_next = wall_x0(i) - BLK_SIZE - 1;"),
    ("game_top", "wall pushes the wrong way", "x_next = wall_x1(i);", "x_next = wall_x0(i) - BLK_SIZE;"),
    ("game_top", "cannot stand on walls", "y_next = wall_y(i) - BLK_SIZE;", "y_next = y_next;"),
    ("game_top", "never turns round", "if (btn_l)       facing_left_next = 1'b1;", "if (1'b0)       facing_left_next = 1'b1;"),
    ("game_top", "holding fire fires repeatedly", "assign fire = btn_c && !btn_c_prev;", "assign fire = btn_c;"),
    ("game_top", "two projectiles at once", "if (fire && !bullet_active) begin", "if (fire) begin"),
    ("game_top", "fires the wrong way", "b_left_next   = facing_left_next;", "b_left_next   = 1'b0;"),
    ("game_top", "projectile falls", "by_next       = bullet_y;", "by_next       = bullet_y + 1;"),
    ("game_top", "projectile too slow", "BULLET_SPEED = 16", "BULLET_SPEED = 15"),
    ("game_top", "projectile range off by one", "bdist_next >= BULLET_RANGE", "bdist_next > BULLET_RANGE"),
    ("game_top", "projectile passes through enemies", "                shot[i]       = 1'b1;\n                b_active_next = 1'b0;", "                shot[i]       = 1'b1;"),
    ("game_top", "one shot kills", "enemy_alive <= enemy_alive & ~(shot & enemy_hit);", "enemy_alive <= enemy_alive & ~shot;"),
    ("game_top", "dead enemy still hurts", "if (enemy_alive[i] &&\n                blkpos_x + BLK_SIZE > enemy_x0(i)", "if (1'b1 &&\n                blkpos_x + BLK_SIZE > enemy_x0(i)"),
    ("game_top", "no damage", "health     <= health - ENEMY_DAMAGE;", "health     <= health;"),
    ("game_top", "no invulnerability", "hit            = touching && invul == 6'd0;", "hit            = touching;"),
    ("game_top", "invulnerable too long", "INVUL_TICKS  = 30", "INVUL_TICKS  = 31"),
    ("game_top", "no knockback", "if (knocking) begin", "if (1'b0) begin"),
    ("game_top", "knockback towards the enemy", "push_left = blkpos_x + BLK_SIZE / 2 < enemy_x0(i) + ENEMY_W / 2;", "push_left = blkpos_x + BLK_SIZE / 2 >= enemy_x0(i) + ENEMY_W / 2;"),
    ("game_top", "knockback too short", "knock      <= KNOCK_TICKS - 1;", "knock      <= KNOCK_TICKS - 2;"),
    ("game_top", "no hop when hit", "vy_next = -KNOCK_HOP;", "vy_next = 0;"),
    ("game_top", "twins never blink", "assign blk_visible = (invul == 6'd0) || invul[2];", "assign blk_visible = 1'b1;"),
    ("game_top", "dies one hit late", "dead           = hit && health <= ENEMY_DAMAGE;", "dead           = hit && health < ENEMY_DAMAGE;"),
    ("game_top", "restart without full health", "health        <= MAX_HEALTH;", "health        <= health;"),
    ("game_top", "restart keeps enemy damage", "enemy_hit     <= '0;", "enemy_hit     <= enemy_hit;"),
    ("drawcon", "health bar always full", "assign in_hud_fill  = draw_x < HUD_X + 2 + 2 * health;", "assign in_hud_fill  = draw_x < HUD_X + 2 + 200;"),
    ("drawcon", "health bar in the top half", "assign in_hud       = in_bottom &&", "assign in_hud       = !in_bottom &&"),
    ("drawcon", "projectile invisible", "bul_r = 4'hF;", "bul_r = 4'h0;"),
    ("drawcon", "projectile only in the top half", "if (bullet_active &&\n", "if (bullet_active && !in_bottom &&\n"),
    ("drawcon", "enemies in both halves", "(enemy_half(i) == 1) == in_bottom &&", "1'b1 &&"),
    ("drawcon", "dead enemies drawn", "if (enemy_alive[i] && (enemy_half(i) == 1)", "if (1'b1 && (enemy_half(i) == 1)"),
    ("drawcon", "shot enemies not darker", "enemy_r = enemy_hit[i] ? 4'h8 : 4'hF;", "enemy_r = 4'hF;"),
    ("drawcon", "twins drawn while blinking", "if (blk_visible && world_x >= blkpos_x", "if (world_x >= blkpos_x"),
    ("game_top", "VGA on slow clock", ".clk(pixclk)", ".clk(slowclk)"),
]

BENCHES = {
    "vga_out": [("vga_out_tb", ["src/vga_out.sv", "sim/vga_out_tb.sv"])],
    "drawcon": [("drawcon_tb", ["src/level_pkg.sv", "src/sprite_rom.sv", "src/drawcon.sv", "sim/drawcon_tb.sv"])],
    "game_top": [("game_top_tb", ["src/vga_out.sv", "src/level_pkg.sv", "src/sprite_rom.sv", "src/drawcon.sv", "src/board_io.sv", "src/ps2_keyboard.sv", "src/game_top.sv",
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
            out = subprocess.run([vvp, str(binary)], capture_output=True, text=True, timeout=500,
                                 cwd=root / "sprites").stdout   # where the .mem files are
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
