"""Render a single action (clip) from the built GLB at a chosen frame."""
import bpy, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hz_preview

argv = sys.argv[sys.argv.index("--") + 1:]
glb, action, frame, out = argv[0], argv[1], float(argv[2]), argv[3]
view = argv[4] if len(argv) > 4 else "three_quarter"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb))
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
ad = arm.animation_data or arm.animation_data_create()
for t in ad.nla_tracks:
    t.mute = True
    for s in t.strips:
        s.mute = True
for t in ad.nla_tracks:
    if t.name == action:
        t.mute = False
        for s in t.strips:
            s.mute = False
bpy.context.scene.frame_set(int(frame))
bpy.context.view_layer.update()
hz_preview.setup_scene()
hz_preview.render_views(out, [view], samples=32, res=(620, 900))
print("RENDERED_ACTION", action, frame, out)
