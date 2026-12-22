"""Render the in-game procedural poses (dumped by tests/soldier_visual_check.gd
in pose_dump.json) on the exported GLB, to check visually that the clothes,
gear and boots follow the rig and that the boots stay on the ground.
The dump holds each bone's armature-space deform matrix (pose * rest^-1) in
Godot coordinates; this script converts them to Blender space and sets the
pose bones, so the render shows exactly what the game shows.
Run: tools/bin/blender -b --factory-startup --python render_poses.py -- [samples]
"""
import bpy, sys, os, json
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hz_preview

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
samples = int(argv[0]) if len(argv) > 0 else 20

GLB = os.path.abspath(os.path.join(HERE, "..", "..", "..", "assets", "models", "characters", "hotzone_soldier.glb"))
POSES = json.load(open(os.path.join(HERE, "pose_dump.json")))["poses"]

# Godot (x right, y up, z forward) -> Blender (x, -z, y)
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CI = C.inverted()

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
hz_preview.setup_scene()

PLAN = {
    "idle": ["front", "three_quarter", "side"],
    "run_0": ["three_quarter", "side"],
    "run_1": ["three_quarter", "side"],
    "run_2": ["three_quarter", "side"],
    "run_3": ["three_quarter", "side"],
    "crouch": ["three_quarter", "side"],
}

for p in POSES:
    label = p["label"]
    mats = p["mats"]
    target = {}
    for bn, a in mats.items():
        # a = [basis cols x,y,z, origin]
        m = Matrix(((a[0], a[3], a[6], a[9]), (a[1], a[4], a[7], a[10]), (a[2], a[5], a[8], a[11]), (0, 0, 0, 1)))
        target[bn] = C @ m @ CI
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.matrix_basis = Matrix.Identity(4)
    pose_m = {}
    for pb in arm.pose.bones:  # pose bones are stored parent-first
        bone = pb.bone
        bl_rest = bone.matrix_local  # armature space rest
        # pose matrix = deform matrix * rest; rest^-1 restore at identity
        pose = target.get(pb.name, Matrix.Identity(4)) @ bl_rest
        if bone.parent is not None:
            base = pose_m[bone.parent.name] @ (bone.parent.matrix_local.inverted() @ bl_rest)
        else:
            base = bl_rest
        pb.matrix_basis = base.inverted() @ pose
        pose_m[pb.name] = pose
    bpy.context.view_layer.update()
    views = PLAN.get(label, ["three_quarter"])
    hz_preview.render_views(os.path.join(HERE, "pose_" + label), views, samples=samples, res=(560, 860))
print("POSE_RENDERS_DONE")
