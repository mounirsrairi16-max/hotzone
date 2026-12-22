"""HOTZONE — MPFB 2 character base (stage 1).
Run: tools/bin/blender -b --factory-startup --python docs/character/work/create_base.py
Creates a realistic male soldier body with MPFB 2 (MakeHuman Community, CC0 assets),
skin, eyes, eyebrows, eyelashes, teeth, short hair and the game_engine rig.
"""
import bpy, os, sys, time, json

HERE = os.path.dirname(os.path.abspath(__file__))
UD = os.environ.get("MPFB_USER_DATA") or "/workspace/homes/4cde15cc992d1f39fa5fe350/.config/blender/4.5/extensions/.user/user_default/mpfb"
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", "..", "..", "projects", "hotzone", "assets", "models", "characters"))
if not os.path.isdir(OUT):
    OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "assets", "models", "characters"))
os.makedirs(OUT, exist_ok=True)
t0 = time.time()

import addon_utils
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService
from bl_ext.user_default.mpfb.services.objectservice import ObjectService

bpy.ops.wm.read_factory_settings(use_empty=True)

# --- macro shape: adult male, athletic, lean, tall-ish, caucasian
MACRO = {
    "gender": 1.0, "age": 0.56, "muscle": 0.82, "weight": 0.42,
    "proportions": 0.80, "height": 0.95, "cupsize": 0.5, "firmness": 0.5,
    "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0},
}
basemesh = HumanService.create_human(mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True,
                                     feet_on_ground=True, scale=0.1, macro_detail_dict=MACRO)
basemesh.name = "HZ_Soldier"
# detail targets: strong square jaw, low brow, chiselled cheekbones, V torso, thick neck
TARGETS = [
    ("head/head-square", 0.45), ("chin/chin-width-incr", 0.35), ("chin/chin-prominent-incr", 0.30),
    ("chin/chin-bones-incr", 0.30), ("l-cheek/l-cheek-bones-incr", 0.45), ("r-cheek/r-cheek-bones-incr", 0.45),
    ("l-cheek/l-cheek-volume-decr", 0.30), ("r-cheek/r-cheek-volume-decr", 0.30),
    ("eyebrows/eyebrows-trans-down", 0.35), ("eyebrows/eyebrows-angle-down", 0.20),
    ("mouth/mouth-scale-horiz-incr", 0.15), ("mouth/mouth-angles-down", 0.15),
    ("nose/nose-scale-horiz-incr", 0.10), ("nose/nose-hump-incr", 0.15), ("nose/nose-greek-incr", 0.20),
    ("forehead/forehead-temple-incr", 0.20), ("torso/torso-vshape-incr", 0.40),
    ("torso/torso-muscle-pectoral-incr", 0.35), ("torso/torso-muscle-dorsi-incr", 0.30),
    ("neck/neck-scale-horiz-incr", 0.35),
]
try:
    TargetService.bulk_load_targets(basemesh, [{"target": t, "value": v} for t, v in TARGETS])
    print("TARGETS applied", len(TARGETS))
except Exception as exc:
    print("TARGETS failed:", exc)
basemesh.use_shape_key_edit_mode = True
_gn = {g.index: g.name for g in basemesh.vertex_groups}
_stats = {}
for v in basemesh.data.vertices:
    for g in v.groups:
        if g.weight > 0.5:
            st = _stats.setdefault(_gn[g.group], [0, 9, -9, 9, -9, 9, -9])
            st[0] += 1
            st[1] = min(st[1], v.co.x); st[2] = max(st[2], v.co.x)
            st[3] = min(st[3], v.co.y); st[4] = max(st[4], v.co.y)
            st[5] = min(st[5], v.co.z); st[6] = max(st[6], v.co.z)
print("GROUPS", len(_gn), "with verts", len(_stats))
for name, st in sorted(_stats.items()):
    print("GRP %-18s n=%5d x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f]" % (name, st[0], st[1], st[2], st[3], st[4], st[5], st[6]))
print("HUMAN created", basemesh.name, "verts", len(basemesh.data.vertices), "polys", len(basemesh.data.polygons), "t=%.1f" % (time.time() - t0))

# apply shape keys into the mesh (same as the MPFB from-scratch operator)
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = basemesh
basemesh.select_set(True)
bpy.ops.object.mode_set(mode='EDIT', toggle=False)
bpy.ops.object.mode_set(mode='OBJECT', toggle=False)

# --- rig (game engine skeleton: root + spine + limbs, no toe bones)
rig = HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
print("RIG", rig.name, "bones", len(rig.data.bones), "t=%.1f" % (time.time() - t0))

# --- skin (Aksel: diffuse + normal + specular, CC0)
skin = os.path.join(UD, "skins", "young_caucasian_male", "young_caucasian_male.mhmat")
HumanService.set_character_skin(skin, basemesh, bodyproxy=None, skin_type="MAKESKIN", material_instances=True)
print("SKIN", skin, "t=%.1f" % (time.time() - t0))


def add(subdir, name, atype, **kw):
    path = os.path.join(UD, subdir, name, name + ".mhclo")
    if not os.path.isfile(path):
        path = os.path.join(UD, subdir, name + ".mhclo")
    if not os.path.isfile(path):
        raise IOError("asset not found: " + path)
    ob = HumanService.add_mhclo_asset(path, basemesh, asset_type=atype, subdiv_levels=0, **kw)
    print("ASSET", atype, name, "->", ob.name if ob else None, "verts", len(ob.data.vertices) if ob else 0)
    return ob


eyes = add("eyes/low-poly", "low-poly", "Eyes")
brows = add("eyebrows", "eyebrow001", "Eyebrows")
lashes = add("eyelashes", "eyelashes01", "Eyelashes")
teeth = add("teeth", "teeth_base", "Teeth")
hair = add("hair", "short01", "Hair")

# clearer, lighter brown iris (the default 'brown' eye reads too dark/red under a helmet shadow)
eyes_m = bpy.data.materials.get("HZ_Soldier.low-poly")
if eyes_m:
    eye_img = bpy.data.images.load(os.path.join(UD, "eyes", "materials", "brownlight_eye.png"))
    eye_img.colorspace_settings.name = 'sRGB'
    eyes_m.node_tree.nodes["diffuseTexture"].image = eye_img
    eyes_m.node_tree.nodes["diffuseIntensity"].inputs[2].default_value = (0.9, 0.9, 0.9, 1.0)
    eyes_m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.42
    try:
        eyes_m.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.18
    except Exception:
        pass
    try:
        eyes_m.node_tree.nodes["Principled BSDF"].inputs["Coat Weight"].default_value = 0.0
    except Exception:
        pass
    print("EYES material -> brownlight")

# report materials
for o in bpy.data.objects:
    if o.type == 'MESH':
        mats = [s.material.name if s.material else None for s in o.material_slots]
        print("OBJ", o.name, "parent", o.parent.name if o.parent else None, "mats", mats)

# --- sun-tanned skin: multiply the diffuse through MakeSkin's diffuseIntensity Color1
bm = bpy.data.materials.get("HZ_Soldier.body")
if bm:
    mix = bm.node_tree.nodes.get("diffuseIntensity")
    if mix:
        mix.inputs[1].default_value = (1.0, 0.83, 0.72, 1.0)
    bsdf = bm.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Roughness"].default_value = 0.52
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.45
    print("SKIN tinted (sun-tanned)")

# --- bake shape keys (targets + macro) into the mesh, then scale the whole character to 1.86 m
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = basemesh
basemesh.select_set(True)
if basemesh.data.shape_keys:
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    print("SHAPE KEYS baked, left:", 0 if not basemesh.data.shape_keys else len(basemesh.data.shape_keys.key_blocks))
dg = bpy.context.evaluated_depsgraph_get()
ev = basemesh.evaluated_get(dg).to_mesh()
body_top = max((basemesh.matrix_world @ v.co).z for v in ev.vertices)
k = 1.86 / body_top
rig.scale = (k, k, k)
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
for o in bpy.data.objects:
    if o.type == 'MESH':
        o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
dg = bpy.context.evaluated_depsgraph_get()
ev = basemesh.evaluated_get(dg).to_mesh()
print("SCALE k=%.4f body_top %.3f -> %.3f m" % (k, body_top, max((basemesh.matrix_world @ v.co).z for v in ev.vertices)))

# --- save
blend = os.path.join(HERE, "stage1_base.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend)
print("SAVED", blend, "t=%.1f" % (time.time() - t0))

# --- quick preview (Cycles CPU, low samples) to check proportions and face
sys.path.insert(0, HERE)
import hz_preview
print("STAGE1 OK t=%.1f" % (time.time() - t0))
