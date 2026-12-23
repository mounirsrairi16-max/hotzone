"""HOTZONE - compose the in-engine animation captures into contact sheets.

The frames come from tests/anim_capture.gd (Godot renderer, 480x360 PNGs):

  godot --path . --resolution 480x360 -s res://tests/anim_capture.gd -- --out /tmp/hz_caps

Then, with Pillow + numpy installed (the QA venv has both):

  python docs/character/work/compose_sheets.py /tmp/hz_caps docs/character/work/previews

Writes ingame_L_base.jpg, ingame_L_dirs.jpg, ingame_U.jpg, ingame_R.jpg,
ingame_F.jpg (one row per clip: 5 evenly spaced frames, loop clips cover 0..80 %
of the cycle, one-shots 0..100 %) and ingame_transitions.jpg (state-machine
transitions, one row per scenario). Clip lengths come from anims_report.json.
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else "/tmp/hz_caps"
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "previews")
REPORT = json.load(open(os.path.join(HERE, "anims_report.json")))

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
if not os.path.exists(FONT):
    FONT = "/workspace/chats/e7c9bb4f1609564534db964b/work/hotzone/visx/root/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
f_name = ImageFont.truetype(FONT, 15)
f_sub = ImageFont.truetype(FONT, 12)
f_title = ImageFont.truetype(FONT, 20)

CELL_W, CELL_H = 336, 252   # 480x360 scaled by 0.7
LABEL_W = 200
HEADER = 34

CLS = ["RIFLE", "SHOTGUN", "BOLT", "LEVER", "PISTOL"]
L_BASE = ["L_IDLE", "L_WALK_F", "L_SPRINT_F", "L_CROUCH_IDLE", "L_CROUCH_F", "L_FALL", "L_JUMP", "L_LAND",
          "L_LAND_HARD", "L_TO_CROUCH", "L_TO_STAND"]
L_DIRS = ["L_WALK_FL", "L_WALK_FR", "L_WALK_L", "L_WALK_R", "L_WALK_B", "L_WALK_BL", "L_WALK_BR",
          "L_SPRINT_FL", "L_SPRINT_FR", "L_CROUCH_FL", "L_CROUCH_FR", "L_CROUCH_L", "L_CROUCH_R", "L_CROUCH_B",
          "L_CROUCH_BL", "L_CROUCH_BR"]
U_BASE = ["U_%s_%s" % (c, s) for c in CLS for s in ["IDLE", "MOVE", "SPRINT", "AIM", "AIR", "RAISE"]]
R_CLIPS = ["U_ak47_RELOAD", "U_mp5_RELOAD", "U_m14_RELOAD", "U_suomi_RELOAD", "U_m700_RELOAD", "U_lever_RELOAD",
           "U_m1911_RELOAD", "U_SHOTGUN_RELOAD_START", "U_SHOTGUN_RELOAD_SHELL", "U_SHOTGUN_RELOAD_END",
           "U_BOLT_RACK", "U_LEVER_RACK", "U_SHOTGUN_PUMP"]
F_CLIPS = ["F_MELEE_SLASH_R", "F_MELEE_SLASH_L", "F_MELEE_STAB", "F_GRENADE_OVER", "F_GRENADE_UNDER",
           "F_DEATH_FRONT", "F_DEATH_BACK", "F_DEATH_HEAD", "F_SPAWN"]
TR = [
    ("move_fwd", "idle -> walk 4.2 m/s -> sprint 6.2 m/s -> stop -> idle"),
    ("strafe", "idle -> strafe right -> strafe back-left -> stop -> idle"),
    ("crouch", "stand -> crouch -> crouch walk 2.2 m/s -> stop -> stand"),
    ("jump_land", "jump -> fall 0.9 s -> L_LAND_HARD -> idle"),
    ("hop_land", "short hop 0.5 s -> L_LAND -> idle"),
    ("fire_m700", "m700 shot 0.15 s -> U_BOLT_RACK -> U_BOLT_IDLE"),
    ("fire_lever", "lever shot 0.15 s -> U_LEVER_RACK -> U_LEVER_IDLE"),
    ("fire_shotgun", "shotgun shot 0.15 s -> U_SHOTGUN_PUMP -> U_SHOTGUN_IDLE"),
    ("reload_ak47", "ak47 reload (138 ticks) -> U_RIFLE_IDLE"),
    ("switch_mp5", "weapon switch: U_RIFLE_RAISE -> U_RIFLE_IDLE"),
    ("melee", "melee: F_MELEE_SLASH_R -> idle"),
    ("grenade_over", "grenade (pitch 0): F_GRENADE_OVER -> idle"),
    ("grenade_under", "grenade (pitch -0.6): F_GRENADE_UNDER -> idle"),
    ("death_spawn", "death: F_DEATH_BACK -> hold -> F_SPAWN -> idle"),
]


def cell(path):
    return Image.open(path).convert("RGB").resize((CELL_W, CELL_H), Image.LANCZOS)


def sheet(rows, out_name, title):
    ncol = max(len(frames) for _, frames, _ in rows)
    W = LABEL_W + ncol * CELL_W
    H = HEADER + len(rows) * CELL_H
    img = Image.new("RGB", (W, H), (24, 26, 30))
    d = ImageDraw.Draw(img)
    d.text((10, 7), title, font=f_title, fill=(240, 240, 240))
    for ri, (label, frames, sub) in enumerate(rows):
        y = HEADER + ri * CELL_H
        d.text((8, y + CELL_H // 2 - 18), label, font=f_name, fill=(245, 245, 245))
        d.text((8, y + CELL_H // 2 + 2), sub, font=f_sub, fill=(170, 176, 186))
        for ci, p in enumerate(frames):
            img.paste(cell(p), (LABEL_W + ci * CELL_W, y))
            d.rectangle([LABEL_W + ci * CELL_W, y, LABEL_W + (ci + 1) * CELL_W - 1, y + CELL_H - 1],
                        outline=(48, 52, 60))
    out = os.path.join(OUT, out_name)
    img.save(out, quality=84, optimize=True)
    print("SHEET %-28s %dx%d  %.1f KB" % (out_name, W, H, os.path.getsize(out) / 1024.0))


def clip_rows(names):
    rows = []
    missing = []
    for n in names:
        grp = "R" if n in R_CLIPS else n[0]
        d = os.path.join(SRC, grp)
        files = sorted(os.path.join(d, f) for f in os.listdir(d) if f.startswith(n + "_")) if os.path.isdir(d) else []
        if not files:
            missing.append(n)
            continue
        info = REPORT.get(n, {})
        frames = info.get("frames", 0)
        loop = info.get("loop", False)
        sub = "%d frames  %.2f s  %s" % (frames, frames / 30.0, "loop" if loop else "one-shot")
        rows.append((n, files[:5], sub))
    if missing:
        print("MISSING", missing)
    return rows


os.makedirs(OUT, exist_ok=True)
sheet(clip_rows(L_BASE), "ingame_L_base.jpg",
      "HOTZONE in engine (Godot 4.8, mobile renderer) - L layer: base locomotion + U_RIFLE_IDLE")
sheet(clip_rows(L_DIRS), "ingame_L_dirs.jpg",
      "HOTZONE in engine - L layer: 8-way walk / sprint / crouch clips + U_RIFLE_IDLE")
sheet(clip_rows(U_BASE), "ingame_U.jpg",
      "HOTZONE in engine - U layer: 5 weapon classes x 6 states (lower body: L_IDLE / L_WALK_F / L_SPRINT_F / L_FALL)")
sheet(clip_rows(R_CLIPS), "ingame_R.jpg",
      "HOTZONE in engine - U layer: reloads (8), shotgun reload parts, bolt / lever / pump cycles (lower body: L_IDLE)")
sheet(clip_rows(F_CLIPS), "ingame_F.jpg",
      "HOTZONE in engine - F layer: full-body one-shots (melee, grenade, death, spawn)")
tr_rows = []
for row, desc in TR:
    d = os.path.join(SRC, "tr")
    files = sorted(os.path.join(d, f) for f in os.listdir(d) if f.startswith(row + "_")) if os.path.isdir(d) else []
    tr_rows.append((row, files, desc))
sheet(tr_rows, "ingame_transitions.jpg",
      "HOTZONE in engine - state machine transitions (game/soldier_visual.gd)")
