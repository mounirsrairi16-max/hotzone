"""Builds HOTZONE's four real maps in Blender and exports them to
assets/maps/<id>.glb:
  outpost  - Desert Outpost (golden-hour sand fort: barracks, containers, towers)
  depot    - Industrial Depot (two warehouses with mezzanines, container yard)
  district - City District (streets, shops, plaza, cars, market stalls)
  camp     - Mountain Camp (cliff ring, raised rock platforms, cabins, tents)
Run: tools/bin/blender -b --factory-startup --python tools/blender/build_maps.py [map_id]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
import hz_common as C
from hz_common import export_glb
from hz_map import MapBuilder

OUT = os.path.join(C.ROOT, "assets", "maps")
D2R = math.pi / 180.0


def T(name, tex, tile, **kw):
    return C.mat_pbr(name, tex, tile, **kw)


def F(name, color, rough=0.8, metal=0.0, **kw):
    return C.mat_flat(name, color, metal, rough, **kw)


def spawn_line(g, team, x, yaw_deg, ys):
    for y in ys:
        g.spawn(team, x, -y, yaw_deg)


def paint(g, cx, cy, z, w, d, mat, rotz=0.0):
    """Thin non-colliding ground decal (road paint, snow patch...)."""
    g.cbox("Details", (cx, cy, z), (w, d, 0.02), mat, 0.0, rot=(0, 0, rotz))


# ===================================================================== OUTPOST
def build_outpost():
    g = MapBuilder("outpost")
    L = 43.0
    W = 31.0
    sand = T("sand", "sand_01", 7.0)
    gravel = T("gravel", "sandy_gravel", 5.0)
    stone = T("sandstone", "sandstone_blocks_05", 3.0)
    plaster = T("plaster_ochre", "yellow_plaster_02", 3.0)
    iron = T("corrugated_iron", "corrugated_iron_02", 2.5)
    rust = T("rust_metal", "rusty_metal_02", 2.0)
    conc = T("concrete_floor", "concrete_floor_worn_001", 3.0)
    concw = T("concrete_wall", "concrete_wall_003", 3.0)
    wood = T("wood_planks", "wood_planks", 2.0)
    rock = T("desert_rock", "dark_rock", 9.0, tint=(2.1, 1.65, 1.2))
    sb = F("sandbag", (0.52, 0.44, 0.30), 0.95)
    desert_tint = F("desert_paint", (0.60, 0.52, 0.36), 0.8)
    # ground + road
    g.box("Ground", 0, 0, -0.6, 150, 120, 0.6, sand)
    g.box("Ground", 0, 0, 0.0, 86, 5.5, 0.025, gravel)
    for x in range(-36, 40, 6):
        paint(g, x, 0.0, 0.035, 2.4, 0.16, F("road_paint", (0.78, 0.74, 0.62), 0.8))
    # perimeter wall, 5 m high
    for s in (-1, 1):
        g.box("Walls", s * (L + 0.4), 0, 0, 0.8, W * 2 + 2, 5.2, stone)
        g.box("Walls", 0, s * (W + 0.4), 0, L * 2 + 2, 0.8, 5.2, stone)
        g.box("Details", s * (L + 0.4), 0, 5.2, 1.0, W * 2 + 2, 0.22, plaster)
        g.box("Details", 0, s * (W + 0.4), 5.2, L * 2 + 2, 1.0, 0.22, plaster)
    # corner watchtowers
    for sx in (-1, 1):
        for sy in (-1, 1):
            g.tower("Walls", sx * 39.5, sy * 27.5, 0.0, 4.0, 4.6, rust, wood, plaster, iron)
            g.sandbags("Walls", sx * 41.2, sy * 25.0, sx * 41.2, sy * 30.0, 3, sb)
    # barracks (4): enterable, doors face the road
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * 17.0, sy * 18.0
            door_side = "S" if sy > 0 else "N"
            side_long = "W" if sx > 0 else "E"
            g.room("Walls", cx, cy, 12.0, 7.0, 3.2, plaster, conc, iron, doors=[(door_side, 0.0, 1.9, 2.3), (door_side, 3.6, 1.9, 2.3)],
                   windows=[(door_side, -3.6, 1.5, 1.05, 2.1), (door_side, -1.8, 1.5, 1.05, 2.1), ("N", -3.5, 1.6), ("N", 3.5, 1.6), ("S", -3.5, 1.6), ("S", 3.5, 1.6), (side_long, 0.0, 1.8, 1.05, 2.1)])
            # interior cover and roof clutter
            g.crate("Props", cx - 3.6, cy + sx * sy * -1.8, 0.12, 1.2, wood, 0.2, desert_tint)
            g.crate("Props", cx + 3.4, cy + 2.0 * sx, 0.12, 1.0, wood, -0.3, desert_tint)
            g.box("Props", cx + 3.4, cy + 2.0 * sx, 1.12, 0.9, 0.9, 0.7, desert_tint, 0.04)
            g.barrel("Props", cx - 0.5, cy - 2.2, 0.12, rust)
            # roof air-con box + antenna
            g.cbox("Details", (cx - 2.5, cy, 3.55), (1.6, 1.0, 0.5), concw, 0.05)
            g.cyl("Details", cx + 3.0, cy - 1.0, 3.4, 0.04, 2.6, rust, verts=8)
    # shipping containers: two doubled stacks flanking the road
    for (cx, cy, r) in ((-5.5, -9.5, 90.0), (5.5, 9.5, 90.0)):
        g.container("Props", cx, cy, 0.0, 6.2, 2.5, 2.65, rust, r, rust)
        g.container("Props", cx + (0.0 if cy < 0 else 0.0), cy, 2.65, 6.2, 2.5, 2.65, iron if cy > 0 else rust, r, rust)
    g.container("Props", -7.0, 8.5, 0.0, 6.2, 2.5, 2.65, desert_tint, 0.0, rust)
    g.container("Props", 7.0, -8.5, 0.0, 6.2, 2.5, 2.65, iron, 0.0, rust)
    # centre: sandbag ring, crates, radio mast
    g.sandbags("Props", -4.2, -1.6, -4.2, 2.6, 3, sb)
    g.sandbags("Props", 4.2, -2.6, 4.2, 1.6, 3, sb)
    g.sandbags("Props", -1.2, 3.6, 2.2, 4.6, 2, sb)
    g.sandbags("Props", -2.2, -4.6, 1.2, -3.6, 2, sb)
    g.crate("Props", 0.0, 0.0, 0.0, 1.5, wood, 0.1, desert_tint)
    g.crate("Props", 0.15, 0.05, 1.5, 1.2, wood, -0.2, desert_tint)
    g.crate("Props", 1.7, -0.4, 0.0, 1.1, wood, 0.5, desert_tint)
    g.barrel("Props", -1.6, 0.4, 0.0, rust)
    g.barrel("Props", 2.6, 1.2, 0.0, desert_tint)
    # radio mast in the north yard
    g.cyl("Details", 0, 25.0, 0.0, 0.09, 15.0, rust, r2=0.04, verts=8)
    for i in range(4):
        g.cbox("Details", (0, 25.0, 3.0 + i * 3.0), (1.6 - i * 0.3, 0.05, 0.05), rust, 0)
    g.box("Props", 0.0, 23.2, 0.0, 3.0, 2.4, 2.5, concw, 0.03)
    g.box("Props", 0.0, 23.2, 2.5, 3.4, 2.8, 0.18, iron)
    # jersey barriers along the road and lanes
    for (x, y, r) in ((-12.0, 4.2, 0.0), (-12.0, -4.2, 0.0), (12.0, 4.2, 0.0), (12.0, -4.2, 0.0),
                      (-24.0, 7.0, 0.0), (24.0, -7.0, 0.0), (-24.0, -7.0, 0.0), (24.0, 7.0, 0.0),
                      (-2.0, -12.5, 90.0), (2.0, 12.5, 90.0)):
        g.barrier("Props", x, y, r, 2.6, concw)
    # concrete blocks (HESCO-like) around the spawn yards
    for sx in (-1, 1):
        for y in (-14.0, -8.0, 8.0, 14.0):
            g.box("Props", sx * 29.0, y, 0.0, 1.3, 1.9, 1.25, concw, 0.05, rot=(0, 0, 0.1 * sx))
        g.sandbags("Props", sx * 33.5, -5.0, sx * 33.5, 0.0, 2, sb)
        g.sandbags("Props", sx * 33.5, 0.5, sx * 33.5, 5.5, 2, sb)
        g.crate("Props", sx * 31.0, sx * 3.0, 0.0, 1.3, wood, 0.3, desert_tint)
        g.barrel("Props", sx * 32.0, sx * 4.0, 0.0, rust)
    # scattered crates & barrels in the open lanes
    for (x, y, s, r) in ((-13.0, -13.0, 1.3, 0.2), (13.0, 13.0, 1.3, -0.15), (-20.0, 9.5, 1.1, 0.4), (20.0, -9.5, 1.1, -0.4),
                         (-13.0, 25.0, 1.4, 0.1), (13.0, -25.0, 1.4, -0.1), (25.0, 20.0, 1.2, 0.3), (-25.0, -20.0, 1.2, -0.3)):
        g.crate("Props", x, y, 0.0, s, wood, r, desert_tint)
    for (x, y) in ((-25.2, -20.0), (-25.2, 19.4), (25.2, 20.0), (25.2, -19.4), (9.0, -22.0), (-9.0, 22.0)):
        g.barrel("Props", x, y, 0.0, rust if (x + y) > 0 else desert_tint)
    # far desert rocks / mesas (non-colliding backdrop)
    rnd = random.Random(7)
    for i in range(16):
        ang = i / 16.0 * math.tau
        rx = math.cos(ang) * rnd.uniform(58, 78)
        ry = math.sin(ang) * rnd.uniform(46, 62)
        if abs(rx) < 50 and abs(ry) < 39:
            rx *= 1.25; ry *= 1.25
        g.rock("Far", rx, ry, -1.0, rnd.uniform(9, 20), rnd.uniform(8, 16), rnd.uniform(6, 17), rock, seed=100 + i, subdiv=2)
    # spawns
    spawn_line(g, "blue", -36.5, -90.0, (-12.0, -6.0, 0.0, 6.0, 12.0))
    spawn_line(g, "red", 36.5, 90.0, (-12.0, -6.0, 0.0, 6.0, 12.0))
    g.finish()
    export_glb(os.path.join(OUT, "outpost.glb"))


# ===================================================================== DEPOT
def build_depot():
    g = MapBuilder("depot")
    LX, WY = 41.0, 31.0
    floor = T("depot_floor", "concrete_floor_worn_001", 4.0)
    conc = T("depot_concrete", "concrete_wall_008", 3.0)
    iron = T("depot_iron", "corrugated_iron_02", 2.5)
    rust = T("depot_rust", "rusty_metal_02", 2.2)
    rust2 = T("depot_rust2", "rusty_metal_04", 2.2)
    plate = T("depot_plate", "metal_plate_02", 2.0)
    wood = T("depot_wood", "wood_planks", 2.0)
    red = F("container_red", (0.36, 0.11, 0.07), 0.62, 0.25)
    blue = F("container_blue", (0.09, 0.17, 0.28), 0.62, 0.25)
    green = F("container_green", (0.12, 0.19, 0.13), 0.62, 0.25)
    yellow = F("paint_yellow", (0.72, 0.55, 0.10), 0.75)
    white = F("paint_white", (0.78, 0.78, 0.74), 0.75)
    g.box("Ground", 0, 0, -0.6, 150, 110, 0.6, floor)
    g.box("Ground", 0, 0, 0.0, 86, 60, 0.02, T("depot_asphalt", "asphalt_02", 4.0))
    # lane paint
    for x in range(-34, 38, 8):
        paint(g, x, 0.0, 0.03, 3.0, 0.18, yellow)
    for y in range(-26, 28, 8):
        paint(g, 0.0, y, 0.03, 0.18, 3.0, yellow)
    # perimeter: concrete wall + fence posts
    for s in (-1, 1):
        g.box("Walls", s * (LX + 0.4), 0, 0, 0.8, WY * 2 + 2, 6.0, conc)
        g.box("Walls", 0, s * (WY + 0.4), 0, LX * 2 + 2, 0.8, 6.0, conc)
        g.box("Details", s * (LX + 0.4), 0, 6.0, 1.1, WY * 2 + 2, 0.25, plate)
        g.box("Details", 0, s * (WY + 0.4), 6.0, LX * 2 + 2, 1.1, 0.25, plate)
        # yellow safety stripe on the inner face
        g.cbox("Details", (s * (LX - 0.02), 0, 0.5), (0.03, WY * 2, 0.25), yellow, 0)
        g.cbox("Details", (0, s * (WY - 0.02), 0.5), (LX * 2, 0.03, 0.25), yellow, 0)
    # two warehouses at x = -24 and +24, each 20 x 28, 8 m high
    for sx in (-1, 1):
        cx, cy = sx * 24.0, 0.0
        w, d, h = 20.0, 28.0, 8.0
        inner_side = "E" if sx < 0 else "W"
        outer_side = "W" if sx < 0 else "E"
        g.room("Walls", cx, cy, w, d, h, iron, floor, conc, thick=0.4,
               doors=[(inner_side, 0.0, 6.0, 5.0), (outer_side, 0.0, 5.0, 4.6), ("S", 0.0, 4.2, 4.6), ("N", 0.0, 4.2, 4.6)],
               windows=[("S", -6.0, 2.2, 3.6, 5.2), ("S", 6.0, 2.2, 3.6, 5.2), ("N", -6.0, 2.2, 3.6, 5.2), ("N", 6.0, 2.2, 3.6, 5.2)])
        # concrete lower band outside
        for s2 in (-1, 1):
            g.cbox("Details", (cx + s2 * (w * 0.5 + 0.2), cy, 0.7), (0.06, d + 0.4, 1.4), conc, 0)
            g.cbox("Details", (cx, cy + s2 * (d * 0.5 + 0.2), 0.7), (w + 0.4, 0.06, 1.4), conc, 0)
        # steel columns (I-beams) inside, 2 rows
        for ix in (-5.5, 0.0, 5.5):
            for iy in (-9.0, -3.0, 3.0, 9.0):
                g.box("Props", cx + ix, cy + iy, 0.0, 0.32, 0.32, h - 0.05, plate)
        # roof trusses (decor)
        for iy in range(-12, 13, 4):
            g.cbox("Details", (cx, cy + iy, h - 0.45), (w - 0.6, 0.14, 0.30), plate, 0.01)
        # mezzanine along the outer wall, top at 3.0 m, with ramp
        mx = cx + sx * (w * 0.5 - 2.6)  # platform centre x
        pf_w = 4.6
        g.box("Props", mx, cy, 2.75, pf_w, 20.0, 0.25, plate, 0.02)
        # support posts
        for iy in (-9.5, -3.2, 3.2, 9.5):
            g.box("Props", mx - sx * (pf_w * 0.5 - 0.15), cy + iy, 0.0, 0.22, 0.22, 2.75, plate)
        # railing (decor)
        rx = mx - sx * (pf_w * 0.5 - 0.05)
        for iy in range(-10, 11, 2):
            g.cbox("Details", (rx, cy + iy, 3.5), (0.06, 0.06, 1.0), yellow, 0)
        g.cbox("Details", (rx, cy, 4.0), (0.07, 20.0, 0.07), yellow, 0)
        g.cbox("Details", (rx, cy, 3.5), (0.05, 20.0, 0.05), yellow, 0)
        # ramp: from the warehouse interior floor up along Y to the mezzanine
        ramp_y0 = cy + sx * 15.7   # foot of ramp (open floor)
        ramp_y1 = cy + sx * 9.9    # top edge meeting the platform
        g.ramp("Props", (mx, ramp_y0), (mx, ramp_y1, 3.0), 3.0, plate)
        # little landing strip on top of the ramp to bridge to the platform edge
        # (ramp top ends at y = cy + sx*5.2, platform spans y in [-10, 10]) -> fine
        # interior cargo: crate rows and pallets
        for (ix, iy, s, r) in ((-2.0, -11.5, 1.3, 0.1), (-2.0, 11.5, 1.3, 0.2), (-2.0, 3.5, 1.2, 0.0), (3.5, 11.5, 1.2, 0.3), (3.5, 4.0, 1.1, -0.2)):
            g.crate("Props", cx + ix, cy + iy, 0.0, s, wood, r, plate)
        g.crate("Props", cx + 3.5, cy + 11.5, 1.2, 1.0, wood, -0.2, plate)
        # pallets (flat, no collision so players walk over them visually)
        pal = F("pallet", (0.36, 0.28, 0.17), 0.9)
        for iy in (-7.0, -1.0, 5.0):
            g.cbox("Details", (cx - sx * 2.5, cy + iy, 0.07), (1.3, 1.1, 0.14), pal, 0.01)
        # dock bumpers by the big door
        for s2 in (-3.6, 3.6):
            g.cbox("Props", (cx + sx * (w * 0.5 + 0.25), cy + s2, 0.45), (0.4, 0.5, 0.9), F("bumper", (0.05, 0.05, 0.05), 0.9), 0.08)
        # wall sign (yellow plate above the inner door)
        g.cbox("Details", (cx + sx * (w * 0.5 + 0.24), cy, 6.2), (0.08, 7.0, 1.1), yellow, 0.02)
    # central container yard
    conts = [
        (0.0, -15.0, 0.0, 0.0, red), (0.0, 15.0, 0.0, 0.0, blue),
        (-7.0, -6.0, 0.0, 90.0, blue), (7.0, 6.0, 0.0, 90.0, red),
        (-7.0, -6.0, 2.65, 90.0, green), (7.0, 6.0, 2.65, 90.0, green),
        (7.0, -7.5, 0.0, 90.0, green), (-7.0, 7.5, 0.0, 90.0, red),
        (0.0, 0.0, 0.0, 0.0, green), (0.0, 0.0, 2.65, 0.0, blue),
    ]
    for (x, y, z, r, m) in conts:
        g.container("Props", x, y, z, 6.2, 2.5, 2.65, m, r, plate)
    # vertical storage tanks
    for (x, y) in ((12.5, 21.0), (-12.5, -21.0)):
        g.cyl("Props", x, y, 0.0, 2.3, 6.5, rust2, verts=24)
        g.cyl("Details", x, y, 6.5, 2.4, 0.2, plate, verts=24)
        g.cyl("Details", x, y, 0.0, 2.42, 0.35, plate, verts=24)
        for i in range(3):
            g.cyl("Details", x, y, 1.5 + i * 1.8, 2.36, 0.12, rust, verts=24)
    # horizontal pipes on stands along the north/south lanes (decor)
    for s in (-1, 1):
        g.ccyl("Details", (0, s * 24.0, 0.75), 0.28, 44.0, rust2, axis='X')
        g.ccyl("Details", (0, s * 24.75, 0.45), 0.18, 44.0, rust, axis='X')
        for x in range(-20, 21, 5):
            g.box("Props", x, s * 24.4, 0.0, 0.5, 1.3, 0.45, plate)
    # barriers, crates, barrels around the yard
    for (x, y, r) in ((-13.0, -4.0, 0.0), (13.0, 4.0, 0.0), (-13.0, 4.0, 0.0), (13.0, -4.0, 0.0),
                      (-2.5, -22.0, 90.0), (2.5, 22.0, 90.0), (-30.0, 19.5, 0.0), (30.0, -19.5, 0.0)):
        g.barrier("Props", x, y, r, 2.6, conc)
    for (x, y, s, r) in ((-11.5, 20.0, 1.3, 0.2), (11.5, -20.0, 1.3, -0.2), (-19.0, -25.0, 1.2, 0.3), (19.0, 25.0, 1.2, -0.1),
                         (34.5, 10.0, 1.3, 0.0), (-34.5, -10.0, 1.3, 0.0), (34.5, -10.0, 1.1, 0.2), (-34.5, 10.0, 1.1, -0.2)):
        g.crate("Props", x, y, 0.0, s, wood, r, plate)
    for (x, y) in ((9.5, 22.5), (-9.5, -22.5), (35.0, 12.0), (35.0, -12.0), (-35.0, 12.0), (-35.0, -12.0), (20.0, -26.0), (-20.0, 26.0)):
        g.barrel("Props", x, y, 0.0, rust if (x * y) > 0 else rust2)
    # forklift-like industrial box near blue warehouse door
    g.box("Props", -9.0, 5.0, 0.0, 1.3, 2.2, 1.9, yellow, 0.05)
    g.box("Props", -9.0, -5.0, 0.0, 1.3, 2.2, 1.9, yellow, 0.05)
    spawn_line(g, "blue", -36.0, -90.0, (-12.0, -6.0, 0.0, 6.0, 12.0))
    spawn_line(g, "red", 36.0, 90.0, (-12.0, -6.0, 0.0, 6.0, 12.0))
    g.finish()
    export_glb(os.path.join(OUT, "depot.glb"))


# ===================================================================== DISTRICT
def _upper_floors(g, cx, cy, w, d, z0, h, mat, frames_mat, glass, rows=None):
    """Non-enterable upper storeys as a decorated block (visual only)."""
    g.cbox("Details", (cx, cy, z0 + h * 0.5), (w, d, h), mat, 0.03)
    g.cbox("Details", (cx, cy, z0 + h + 0.15), (w + 0.5, d + 0.5, 0.3), frames_mat, 0.03)
    floors = max(1, int(h / 3.0))
    for f in range(floors):
        fz = z0 + 1.55 + f * 3.0
        for sx, sy, ln in ((1, 0, d), (-1, 0, d), (0, 1, w), (0, -1, w)):
            n = max(1, int(ln / 2.6))
            for i in range(n):
                t = (i + 0.5) / n - 0.5
                if sx != 0:
                    px, py = cx + sx * (w * 0.5 + 0.02), cy + t * d
                    g.cbox("Details", (px, py, fz), (0.06, 1.25, 1.5), glass, 0.01)
                    g.cbox("Details", (px, py, fz - 0.85), (0.14, 1.45, 0.10), frames_mat, 0.01)
                else:
                    px, py = cx + t * w, cy + sy * (d * 0.5 + 0.02)
                    g.cbox("Details", (px, py, fz), (1.25, 0.06, 1.5), glass, 0.01)
                    g.cbox("Details", (px, py, fz - 0.85), (1.45, 0.14, 0.10), frames_mat, 0.01)


def build_district():
    g = MapBuilder("district")
    LX, WY = 40.0, 28.0
    asphalt = T("city_asphalt", "worn_asphalt", 5.0)
    walk = T("city_sidewalk", "concrete_pavement", 2.5)
    brick = T("city_brick", "brick_wall_001", 2.2)
    plaster = T("city_plaster", "damaged_plaster", 2.5)
    whitew = T("city_white", "white_plaster_02", 2.5)
    concw = T("city_concrete", "concrete_wall_003", 3.0)
    concf = T("city_floor", "concrete_floor_worn_001", 3.0)
    iron = T("city_roof", "corrugated_iron_02", 2.5)
    glass = F("city_glass", (0.03, 0.05, 0.07), 0.08, 0.85)
    frames = F("city_frames", (0.07, 0.065, 0.06), 0.6, 0.2)
    steel = F("city_steel", (0.12, 0.12, 0.13), 0.45, 0.7)
    canvas = F("awning_red", (0.45, 0.10, 0.08), 0.9)
    canvas2 = F("awning_teal", (0.08, 0.30, 0.28), 0.9)
    canvas3 = F("awning_sand", (0.62, 0.52, 0.36), 0.9)
    leaf = F("tree_leaf", (0.14, 0.24, 0.09), 0.9)
    trunk = F("tree_trunk", (0.20, 0.14, 0.09), 0.9)
    sb = F("sandbag", (0.52, 0.44, 0.30), 0.95)
    line = F("road_line", (0.82, 0.80, 0.72), 0.8)
    g.box("Ground", 0, 0, -0.6, 150, 120, 0.6, asphalt)
    # sidewalk strips along the main street and the cross street
    for s in (-1, 1):
        g.box("Ground", 0, s * 6.9, 0.0, 84, 3.4, 0.12, walk)
        g.box("Ground", s * 6.9, 0, 0.0, 3.4, 60, 0.12, walk)
        g.cbox("Details", (0, s * 5.22, 0.07), (84, 0.10, 0.14), F("curb", (0.55, 0.54, 0.50), 0.8), 0)
        g.cbox("Details", (s * 5.22, 0, 0.07), (0.10, 60, 0.14), F("curb", (0.55, 0.54, 0.50), 0.8), 0)
    # road markings
    for x in range(-36, 38, 6):
        if abs(x) > 8:
            paint(g, x, 0.0, 0.025, 3.0, 0.18, line)
    for y in range(-25, 27, 6):
        if abs(y) > 8:
            paint(g, 0.0, y, 0.025, 0.18, 3.0, line)
    for i in range(5):  # zebra crossing near the plaza
        paint(g, 8.4 + 0 * i, -2.0 + i * 1.0, 0.025, 2.6, 0.5, line)
        paint(g, -8.4, -2.0 + i * 1.0, 0.025, 2.6, 0.5, line)
    # perimeter: tall facade blocks closing the district
    for s in (-1, 1):
        g.box("Walls", s * (LX + 0.5), 0, 0, 1.0, WY * 2 + 2, 11.0, brick if s < 0 else whitew)
        g.box("Walls", 0, s * (WY + 0.5), 0, LX * 2 + 2, 1.0, 11.0, plaster if s < 0 else brick)
    # city blocks in the 4 quadrants
    for sx in (-1, 1):
        for sy in (-1, 1):
            # main shop building (enterable ground floor): centre (17.5, 16) size 13 x 11
            bx, by = sx * 18.5, sy * 17.0
            wmat = (brick if sx < 0 else whitew) if sy > 0 else (plaster if sx < 0 else brick)
            umat = (whitew if sx < 0 else plaster) if sy > 0 else (brick if sx < 0 else whitew)
            door_side = "S" if sy > 0 else "N"
            g.room("Walls", bx, by, 13.0, 11.0, 3.6, wmat, concf, concw,
                   doors=[(door_side, -2.0, 2.0, 2.4), (door_side, 2.6, 2.4, 2.6)],
                   windows=[(door_side, 0.3, 1.6, 1.0, 2.3), ("W", 0.0, 1.8, 1.0, 2.2), ("E", 0.0, 1.8, 1.0, 2.2), ("N", -2.5, 1.8, 1.0, 2.2), ("N", 2.5, 1.8, 1.0, 2.2)])
            _upper_floors(g, bx, by, 13.0, 11.0, 3.6, 6.0, umat, frames, glass)
            # interior: counter, shelves, crates
            g.box("Props", bx + sx * -3.5, by + sy * 1.5, 0.12, 1.0, 3.2, 1.05, concw if sx > 0 else frames, 0.03)
            g.crate("Props", bx + sx * 3.8, by - sy * 2.2, 0.12, 1.1, concw, 0.2, frames)
            g.box("Props", bx + sx * 3.8, by - sy * 2.2, 1.22, 0.9, 0.9, 0.8, concw, 0.03)
            # second building: (32, 11) 10 x 9, enterable ground + upper
            bx2, by2 = sx * 32.0, sy * 13.5
            side2 = "W" if sx > 0 else "E"
            g.room("Walls", bx2, by2, 10.0, 9.0, 3.6, brick if sy < 0 else plaster, concf, concw,
                   doors=[(side2, 0.0, 2.2, 2.4)], windows=[(side2, -2.8, 1.5, 1.0, 2.2), (side2, 2.8, 1.5, 1.0, 2.2), ("N", 0.0, 1.8, 1.0, 2.2), ("S", 0.0, 1.8, 1.0, 2.2)])
            _upper_floors(g, bx2, by2, 10.0, 9.0, 3.6, 4.2, whitew if sy < 0 else brick, frames, glass)
            g.barrel("Props", bx2 - sx * 3.0, by2 + sy * 2.5, 0.12, steel)
            # second building far corner (33, 24?) smaller block as extra cover near edge
            g.room("Walls", sx * 32.0, sy * 24.4, 12.0, 5.2, 3.4, concw, concf, concw, doors=[("S" if sy > 0 else "N", 0.0, 1.8, 2.3)],
                   windows=[("S" if sy > 0 else "N", -3.5, 1.6, 1.0, 2.1), ("S" if sy > 0 else "N", 3.5, 1.6, 1.0, 2.1), ("W", 0.0, 1.6, 1.0, 2.1), ("E", 0.0, 1.6, 1.0, 2.1)])
            _upper_floors(g, sx * 32.0, sy * 24.4, 12.0, 5.2, 3.4, 3.0, plaster, frames, glass)
            # awnings over the shop fronts (facing the main street)
            awn = (canvas, canvas2, canvas3)[((1 if sx > 0 else 0) + (2 if sy > 0 else 0)) % 3]
            ay = by - sy * (5.5 + 0.9)
            g.cbox("Details", (bx, ay, 2.95), (6.5, 1.9, 0.08), awn, 0.02, rot=(-sy * 0.28, 0, 0))
            for px in (-3.0, 3.0):
                g.cbox("Details", (bx + px, ay - sy * 0.7, 2.55), (0.06, 0.06, 0.8), frames, 0)
    # market stalls on the sidewalks near the plaza
    for (x, y, c, r) in ((-12.0, 6.6, canvas3, 0.0), (-15.5, 6.6, canvas2, 0.0), (12.0, -6.6, canvas3, 0.0), (15.5, -6.6, canvas, 0.0),
                         (21.0, 6.6, canvas2, 0.0), (-21.0, -6.6, canvas, 0.0)):
        g.box("Props", x, y, 0.12, 2.2, 1.0, 0.95, frames, 0.03)
        g.box("Props", x, y - 0.2, 1.07, 1.6, 0.5, 0.28, c, 0.05)
        for px in (-1.0, 1.0):
            for py in (-0.45, 0.45):
                g.cbox("Details", (x + px, y + py, 2.1), (0.06, 0.06, 1.9), steel, 0)
        g.cbox("Details", (x, y, 3.05), (2.9, 1.7, 0.08), c, 0.03)
    # plaza: planter with tree + kiosk, covered by features around the crossing
    g.cyl("Props", 0, 0, 0.0, 3.0, 0.75, concw, verts=8, bevel=0.04)
    g.cyl("Details", 0, 0, 0.75, 2.7, 0.08, F("soil", (0.12, 0.09, 0.06), 0.95), verts=8)
    g.cyl("Details", 0, 0, 0.8, 0.18, 4.2, trunk, r2=0.12, verts=10)
    for (ox, oy, oz, rr) in ((0, 0, 5.3, 1.9), (0.9, 0.4, 4.9, 1.4), (-0.8, -0.5, 5.0, 1.5), (0.2, -0.9, 5.6, 1.3), (-0.4, 0.9, 5.5, 1.2)):
        g.sphere("Details", (ox, oy, oz), rr, leaf, (1.1, 1.1, 0.8))
    # second planter on each approach
    for (x, y) in ((-11.0, 0.0), (11.0, 0.0), (0.0, -12.0), (0.0, 12.0)):
        g.box("Props", x, y, 0.0, 1.6, 1.6, 0.8, concw, 0.04)
        g.cyl("Details", x, y, 0.8, 0.12, 3.4, trunk, r2=0.08, verts=10)
        g.sphere("Details", (x, y, 4.5), 1.35, leaf, (1.1, 1.1, 0.85))
    # sandbags and barriers near the centre
    g.sandbags("Props", -3.8, -3.2, -3.8, 0.2, 3, sb)
    g.sandbags("Props", 3.8, -0.2, 3.8, 3.2, 3, sb)
    for (x, y, r) in ((-7.5, 2.2, 90.0), (7.5, -2.2, 90.0), (-14.0, -2.6, 0.0), (14.0, 2.6, 0.0), (2.4, -8.5, 0.0), (-2.4, 8.5, 0.0)):
        g.barrier("Props", x, y, r, 2.4, concw)
    # cars
    car_paints = [F("car_white", (0.72, 0.72, 0.70), 0.35, 0.3), F("car_grey", (0.16, 0.17, 0.18), 0.35, 0.4),
                  F("car_red", (0.42, 0.08, 0.07), 0.35, 0.3), F("car_blue", (0.08, 0.16, 0.30), 0.35, 0.3),
                  F("car_sand", (0.50, 0.44, 0.32), 0.40, 0.3)]
    tires = F("tire", (0.02, 0.02, 0.02), 0.92)
    cars = [(-17.0, -3.0, 0.0, 0), (15.0, 3.0, 3.14, 1), (2.8, -16.5, 1.57, 2), (-2.8, 16.5, -1.57, 3),
            (27.0, -3.2, 0.0, 4), (-27.0, 3.2, 3.14, 2), (3.0, 21.5, 1.57, 0), (-3.0, -21.5, -1.57, 1),
            (22.0, 3.0, 0.15, 3), (-22.0, -3.0, 3.3, 4)]
    for (x, y, r, ci) in cars:
        g.car("Props", x, y, 0.0, r, car_paints[ci], glass, tires)
    # street lamps at the corners
    for (x, y, r) in ((-6.6, -6.6, 0.0), (6.6, 6.6, 3.14), (-6.6, 6.6, -1.57), (6.6, -6.6, 1.57),
                      (-16.0, 6.6, -1.57), (16.0, -6.6, 1.57), (16.0, 6.6, -1.57), (-16.0, -6.6, 1.57),
                      (-27.0, 6.6, -1.57), (27.0, -6.6, 1.57)):
        g.lamp("Details", x, y, 0.12, 5.6, steel, F("lamp_glow", (0.95, 0.9, 0.75), 0.4, 0.0, emission=(0.6, 0.55, 0.4)), r)
    # trash bins & planters along the sidewalks
    for (x, y) in ((-9.0, 6.4), (9.0, -6.4), (-19.0, -6.4), (19.0, 6.4), (-26.0, 6.4), (26.0, -6.4), (6.4, 15.0), (-6.4, -15.0)):
        g.cyl("Props", x, y, 0.12, 0.34, 0.95, F("bin", (0.10, 0.22, 0.14), 0.6, 0.3), verts=14)
    # spawns in the side streets near the edges
    for i, y in enumerate((-4.0, -2.0, 0.0, 2.0, 4.0)):
        g.spawn("blue", -38.5, -y, -90.0)
        g.spawn("red", 38.5, -y, 90.0)
    g.finish()
    export_glb(os.path.join(OUT, "district.glb"))


# ===================================================================== CAMP
def build_camp():
    g = MapBuilder("camp")
    ground = T("camp_ground", "rocky_terrain_02", 6.0)
    mud = T("camp_mud", "brown_mud_02", 5.0)
    cliff = T("camp_cliff", "dark_rock", 8.0, tint=(1.55, 1.55, 1.68))
    snow = T("camp_snow", "snow_01", 5.0)
    wood = T("camp_wood", "wood_planks", 2.0)
    iron = T("camp_iron", "corrugated_iron_02", 2.5)
    conc = T("camp_concrete", "concrete_wall_003", 3.0)
    sb = F("sandbag", (0.46, 0.42, 0.30), 0.95)
    tent = F("tent_canvas", (0.27, 0.29, 0.20), 0.92)
    tent2 = F("tent_canvas_dark", (0.16, 0.17, 0.12), 0.92)
    leaf = F("pine_leaf", (0.06, 0.15, 0.08), 0.9)
    trunk = F("pine_trunk", (0.15, 0.10, 0.07), 0.9)
    steel = F("camp_steel", (0.14, 0.15, 0.15), 0.5, 0.6)
    mark = F("helipad_paint", (0.85, 0.82, 0.72), 0.75)
    g.box("Ground", 0, 0, -0.6, 160, 140, 0.6, ground)
    # snow drifts and mud patches (decorative, irregular ovals)
    rnd = random.Random(11)
    snow2 = T("camp_snow_soft", "snow_01", 6.0, tint=(0.82, 0.86, 0.94))
    for i in range(16):
        x = rnd.uniform(-33, 33); y = rnd.uniform(-23, 23)
        if abs(x) < 10 and abs(y) < 8:
            continue
        ob = g.cyl("Details", x, y, 0.005, 1.0, 0.03, snow2, verts=11)
        ob.scale = (rnd.uniform(2.6, 4.8), rnd.uniform(1.8, 3.2), 1.0)
        ob.rotation_euler = (0, 0, rnd.uniform(0, 3.14))
    for i in range(10):
        x = rnd.uniform(-30, 30); y = rnd.uniform(-20, 20)
        ob = g.cyl("Details", x, y, 0.004, 1.0, 0.03, mud, verts=10)
        ob.scale = (rnd.uniform(1.6, 3.0), rnd.uniform(1.2, 2.2), 1.0)
        ob.rotation_euler = (0, 0, rnd.uniform(0, 3.14))
    # boundary: invisible-ish rock base wall ring + big cliffs around it
    LX, WY = 37.0, 27.0
    for s in (-1, 1):
        g.box("Walls", s * (LX + 0.5), 0, 0, 1.0, WY * 2 + 2, 7.0, cliff)
        g.box("Walls", 0, s * (WY + 0.5), 0, LX * 2 + 2, 1.0, 7.0, cliff)
    for i in range(30):
        ang = i / 30.0 * math.tau
        rx = math.cos(ang); ry = math.sin(ang)
        t = min((LX + 3.0) / max(abs(rx), 1e-3), (WY + 3.0) / max(abs(ry), 1e-3))
        x, y = rx * t, ry * t
        g.rock("Details", x, y, -1.5, rnd.uniform(5.5, 9.0), rnd.uniform(5.0, 8.5), rnd.uniform(7.0, 13.0), cliff, seed=300 + i, subdiv=2)
    # far snow-capped peaks
    for i in range(14):
        ang = i / 14.0 * math.tau + 0.2
        d = rnd.uniform(58, 80)
        x, y = math.cos(ang) * d * 1.15, math.sin(ang) * d * 0.9
        h = rnd.uniform(26, 44)
        g.rock("Far", x, y, -2.0, rnd.uniform(16, 26), rnd.uniform(14, 22), h, cliff, seed=400 + i, subdiv=2)
        g.rock("Details", x, y, h * 0.62, rnd.uniform(8, 13), rnd.uniform(7, 11), h * 0.34, snow, seed=450 + i, subdiv=1)
    # raised rock platforms (two diagonals) with ramps and cover, top at 2.4 m
    for sx in (-1, 1):
        px, py = sx * 15.0, sx * 9.0
        g.box("Walls", px, py, 0.0, 11.0, 9.0, 2.4, cliff)
        g.box("Details", px, py, 2.4, 11.3, 9.3, 0.12, ground)
        # ramp on the outer side (y direction)
        g.ramp("Props", (px, py - sx * 4.5), (px, py - sx * (4.5 + 5.6), 2.4), 3.6, cliff)
        # timber edge + parapet pieces on the platform
        g.cbox("Details", (px, py + sx * 4.5, 2.95), (11.0, 0.16, 0.14), wood, 0.02)
        g.sandbags("Props", px - 3.2, py - sx * 4.0, px + 1.2, py - sx * 4.0, 3, sb, 0.0)
        g.crate("Props", px + 3.4, py + sx * 1.0, 2.52, 1.2, wood, 0.2, steel)
        g.barrel("Props", px + 3.6, py + sx * 2.8, 2.52, steel)
    # central low rocky mound with sandbags and crates
    g.box("Walls", 0.0, 0.0, 0.0, 9.0, 6.0, 1.1, cliff)
    g.box("Details", 0.0, 0.0, 1.1, 9.3, 6.3, 0.1, ground)
    g.ramp("Props", (-4.5, 0.0), (-8.2, 0.0, 1.1), 3.0, cliff)
    g.ramp("Props", (4.5, 0.0), (8.2, 0.0, 1.1), 3.0, cliff)
    g.sandbags("Props", -2.5, 2.7, 2.5, 2.7, 2, sb, 0.0)
    g.sandbags("Props", -2.5, -2.7, 2.5, -2.7, 2, sb, 0.0)
    g.crate("Props", 0.0, 0.2, 1.2, 1.3, wood, 0.15, steel)
    # log cabins (3): enterable
    for (cx, cy, w, d, side) in ((-21.0, 12.0, 8.0, 6.0, "E"), (21.0, -12.0, 8.0, 6.0, "W"), (0.0, 19.0, 9.0, 6.0, "S")):
        g.room("Walls", cx, cy, w, d, 3.0, wood, wood, iron, doors=[(side, 0.0, 1.7, 2.25)],
               windows=[(side, -2.6, 1.3, 1.0, 2.0), (side, 2.6, 1.3, 1.0, 2.0), ("N", 0.0, 1.4, 1.0, 2.0), ("S", 0.0, 1.4, 1.0, 2.0)])
        # log ends decor
        for i in range(5):
            zz = 0.35 + i * 0.6
            for sgn in (-1, 1):
                g.cbox("Details", (cx + sgn * (w * 0.5 + 0.2), cy - d * 0.5, zz), (0.14, 0.3, 0.2), wood, 0.03)
                g.cbox("Details", (cx + sgn * (w * 0.5 + 0.2), cy + d * 0.5, zz), (0.14, 0.3, 0.2), wood, 0.03)
        g.crate("Props", cx - 2.4, cy + 2.0, 0.12, 1.0, wood, 0.2, steel)
        g.crate("Props", cx + 2.6, cy - 1.6, 0.12, 1.1, wood, -0.3, steel)
        g.cyl("Details", cx - 2.6, cy - 2.2, 3.0, 0.12, 1.4, steel, verts=10)
    # military tents (A-frame, colliding) either side
    def tent_at(cx, cy, rotz, L, W, H, mat):
        # profile triangle across X, extruded along Y, rotated about Z
        g.prism("Props", [(-W * 0.5, 0.0), (W * 0.5, 0.0), (0.0, H)], L, (0, 0, 0), mat, axis='Y')
        ob = g.groups["Props"][-1]
        from mathutils import Matrix
        ob.data.transform(Matrix.Translation((cx, cy, 0)) @ Matrix.Rotation(rotz, 4, 'Z'))
        ca, sa = math.cos(rotz), math.sin(rotz)
        # ridge pole and door flaps (decor)
        g.cbox("Details", (cx, cy, H + 0.03), (0.10, L + 0.5, 0.08), steel, 0, rot=(0, 0, rotz))
        for sgn in (-1, 1):
            ex = cx - sa * sgn * (L * 0.5 + 0.02); ey = cy + ca * sgn * (L * 0.5 + 0.02)
            g.cbox("Details", (ex, ey, 0.85), (W * 0.42, 0.04, 1.5), tent2, 0.02, rot=(0, 0, rotz))
    tent_at(-9.0, 15.0, 0.15, 6.0, 4.4, 2.5, tent)
    tent_at(9.0, -15.0, 0.1, 6.0, 4.4, 2.5, tent)
    tent_at(-25.0, -11.0, -0.2, 6.0, 4.4, 2.5, tent2)
    tent_at(25.0, 11.0, 0.2, 6.0, 4.4, 2.5, tent2)
    # watchtower near the centre-north
    g.tower("Walls", 0.0, -20.0, 0.0, 3.6, 4.2, steel, wood, wood, iron)
    # helipad (red side marker, visual)
    g.cyl("Details", 25.0, -19.5, 0.02, 5.0, 0.06, conc, verts=28)
    for (w, d, x, y) in ((0.35, 2.6, -0.65, 0), (0.35, 2.6, 0.65, 0), (1.65, 0.35, 0, 0)):
        paint(g, 25.0 + x, -19.5 + y, 0.10, w, d, mark)
    g.cyl("Details", 25.0, -19.5, 0.085, 5.0, 0.02, F("helipad_ring", (0.8, 0.68, 0.2), 0.8), verts=28)
    # sandbag lines, boulders, crates, barrels around the map
    for (x0, y0, x1, y1, lays) in ((-12.0, -5.0, -8.5, -2.0, 3), (12.0, 5.0, 8.5, 2.0, 3), (-6.0, 12.0, -6.0, 16.0, 2), (6.0, -12.0, 6.0, -16.0, 2),
                                    (-29.0, 3.0, -29.0, 7.5, 2), (29.0, -3.0, 29.0, -7.5, 2)):
        g.sandbags("Props", x0, y0, x1, y1, lays, sb)
    for i, (x, y, s) in enumerate(((-11.0, 1.5, 1.8), (11.0, -1.5, 1.8), (-4.0, -13.0, 1.6), (4.0, 13.0, 1.6), (-27.0, -4.0, 1.9), (27.0, 4.0, 1.9),
                                    (-10.0, 21.0, 1.5), (10.0, -21.0, 1.5), (-31.0, 18.0, 2.0), (31.0, -18.0, 2.0))):
        g.rock("Props", x, y, 0.0, s, s * 0.85, s * 0.95, cliff, seed=500 + i, subdiv=2)
    for (x, y, s, r) in ((-18.0, -3.0, 1.2, 0.2), (18.0, 3.0, 1.2, -0.2), (-8.0, 6.0, 1.1, 0.3), (8.0, -6.0, 1.1, -0.3),
                         (-20.0, 20.0, 1.3, 0.1), (20.0, -20.0, 1.3, -0.1), (29.0, 17.0, 1.2, 0.4), (-29.0, -17.0, 1.2, -0.4)):
        g.crate("Props", x, y, 0.0, s, wood, r, steel)
    for (x, y) in ((-19.0, -8.0), (19.0, 8.0), (-11.0, 17.0), (11.0, -17.0), (-26.0, 14.0), (26.0, -14.0), (-3.0, -22.0), (3.0, 22.0)):
        g.barrel("Props", x, y, 0.0, steel)
    # pine trees (decor) around the edges and a few inside
    for i, (x, y, s) in enumerate(((-31.0, 22.0, 1.0), (-33.0, 14.0, 0.85), (-33.0, -22.0, 1.1), (-24.0, -23.0, 0.9), (-16.0, 23.5, 1.0),
                                   (31.0, -22.0, 1.0), (33.0, -14.0, 0.85), (33.0, 22.0, 1.1), (24.0, 23.0, 0.9), (16.0, -23.5, 1.0),
                                   (-28.0, 0.0, 0.9), (28.0, 0.0, 0.9), (-9.0, -24.0, 0.8), (9.0, 24.0, 0.8))):
        g.pine("Details", x, y, 0.0, s, trunk, leaf, seed=i)
    # spawns
    spawn_line(g, "blue", -31.5, -90.0, (-12.0, -6.0, 0.0, 6.0, 12.0))
    spawn_line(g, "red", 31.5, 90.0, (-12.0, -6.0, 0.0, 6.0, 12.0))
    g.finish()
    export_glb(os.path.join(OUT, "camp.glb"))


BUILDERS = {"outpost": build_outpost, "depot": build_depot, "district": build_district, "camp": build_camp}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ids = args or list(BUILDERS.keys())
    for mid in ids:
        BUILDERS[mid]()
        print("MAP_DONE", mid)
