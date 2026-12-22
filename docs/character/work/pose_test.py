"""Pose test: deform the rigged character and render it, to check that every garment follows the skeleton."""
import bpy, sys, os, math
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hz_preview

rig = bpy.data.objects["HZ_Soldier.rig"]
POSES = {
    "upperarm_r": (-40, 0, 0), "lowerarm_r": (-65, 0, 0),
    "upperarm_l": (15, 0, 25), "lowerarm_l": (-35, 0, 0),
    "thigh_l": (-50, 0, 0), "calf_l": (75, 0, 0),
    "thigh_r": (20, 0, 0),
    "spine_02": (8, 12, 0), "spine_03": (0, 10, 0), "head": (-8, -22, 0),
    "hand_r": (-15, 0, 0),
}
for name, eul in POSES.items():
    pb = rig.pose.bones.get(name)
    if pb is None:
        print("NO BONE", name)
        continue
    pb.rotation_mode = 'XYZ'
    pb.rotation_euler = tuple(math.radians(a) for a in eul)

hz_preview.setup_scene()
bpy.context.scene.cycles.samples = 24
hz_preview.render_views(os.path.join(HERE, "final_pose"), ["three_quarter"], samples=24, res=(640, 1000))
