"""HOTZONE - build the character animation clips (batch 1) and export them.

Run from the workspace root:
  tools/bin/blender -b --python friend_hotzone/docs/character/work/build_anims.py -- <out.glb> [--only CLIP,CLIP]

Reads rig_ready.blend (55-bone rig, 1.80 m), creates one Action per clip with the
exact clip name, pushes every action to its own NLA track (track name = clip
name), saves anims_work.blend and exports a GLB (mesh + skeleton + animations,
30 fps, sampled every frame) that Godot imports with one AnimationPlayer.
"""
import bpy, os, sys, json, struct, time

HERE = os.path.dirname(os.path.abspath(__file__))
ANIMS_BLEND = os.path.join(HERE, "anims_work.blend")
sys.path.insert(0, HERE)
import hz_anim_core as core
import hz_anim_clips as clips
import hz_anim_clips2 as clips2

argv = sys.argv[sys.argv.index("--") + 1:]
OUT_GLB = argv[0]
ONLY = None
if "--only" in argv:
    ONLY = set(argv[argv.index("--only") + 1].split(","))

t0 = time.time()
bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "rig_ready.blend"))
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
mesh = [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == arm][0]
sc = bpy.context.scene
sc.render.fps = 30
sc.render.fps_base = 1.0
sc.frame_start = 0
sc.frame_end = 90

if arm.animation_data:
    arm.animation_data_clear()
arm.animation_data_create()
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
for pb in arm.pose.bones:
    pb.rotation_mode = 'QUATERNION'

rig = core.Rig(arm)
print("RIG bones=%d order0=%s" % (len(rig.order), rig.order[:3]))

layer_bones = {"L": core.lower_bones(rig), "U": core.upper_bones(rig), "F": core.all_bones(rig)}
report = {}
for clip in (clips.CLIPS + clips2.CLIPS2):
    if ONLY and clip["name"] not in ONLY:
        continue
    poses = clip["fn"](rig)
    bones = layer_bones[clip["layer"]]
    act = core.bake_action(rig, clip["name"], poses, bones)
    core.push_nla(arm, act, clip["name"])
    clamps = {}
    for p in poses:
        for b, over in p.clamped:
            clamps[b] = max(clamps.get(b, 0.0), over)
    info = {"frames": len(poses) - 1, "layer": clip["layer"], "loop": clip["loop"],
            "bones": len(bones), "clamps": {k: round(v, 4) for k, v in sorted(clamps.items())}}
    report[clip["name"]] = info
    print("CLIP %-18s frames=%3d layer=%s bones=%2d clamps=%s" % (clip["name"], info["frames"], info["layer"], info["bones"], info["clamps"]))

clamp_total = sum(len(v["clamps"]) for v in report.values())
print("BUILD clips=%d frames_total=%d clamp_bones=%d t=%.1fs" % (len(report), sum(v["frames"] for v in report.values()), clamp_total, time.time() - t0))

# leave the armature in its rest pose in the saved file (otherwise the pose left
# behind by NLA evaluation lingers on bones that a clip does not key)
arm.animation_data.action = None
for pb in arm.pose.bones:
    pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
    pb.location = (0.0, 0.0, 0.0)
    pb.scale = (1.0, 1.0, 1.0)
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=ANIMS_BLEND)
out_blend = ANIMS_BLEND
with open(os.path.join(HERE, "anims_report.json"), "w") as f:
    json.dump(report, f, indent=1)

bpy.ops.object.select_all(action='DESELECT')
mesh.select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB, export_format='GLB', use_selection=True, export_apply=False, export_yup=True,
    # materials/textures are NOT exported: this GLB is the animation library only (the
# game uses hotzone_soldier.glb for the visuals); skipping them keeps it small and
# stops Godot from extracting a second copy of every texture.
    export_texcoords=False, export_normals=False, export_tangents=False, export_materials='NONE',
    export_image_format='NONE', export_skins=True, export_animations=True, export_animation_mode='NLA_TRACKS',
    export_force_sampling=True, export_optimize_animation_size=False, export_anim_single_armature=True,
    export_rest_position_armature=True, export_frame_range=False, export_frame_step=1,
    export_def_bones=False, export_cameras=False, export_lights=False, export_extras=False,
)
d = open(OUT_GLB, "rb").read()
l, = struct.unpack('<I', d[12:16])
j = json.loads(d[20:20 + l])
acc = j["accessors"]
anims = []
for a in j.get("animations", []):
    s0 = a["samplers"][0]
    dur = acc[s0["input"]].get("max", [None])[0]
    cnt = acc[s0["input"]]["count"]
    anims.append((a.get("name"), cnt, round(dur, 4) if dur is not None else None))
print("GLB %s bytes=%d joints=%d clips=%d" % (OUT_GLB, len(d), len(j["skins"][0]["joints"]), len(anims)))
for n, c, dur in anims:
    print("  ANIM %-18s keys=%3d dur=%.4fs" % (n, c, dur))
print("DONE t=%.1fs" % (time.time() - t0))
