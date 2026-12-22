"""Clay debug render: grey diffuse, no normal maps. Usage: blender -b boot_test.blend --python t_clay.py -- prefix views"""
import bpy, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hz_preview
a = sys.argv[sys.argv.index("--") + 1:]
prefix, views = a[0], a[1].split(",")
flat = len(a) > 2 and a[2] == "flat"
m = bpy.data.materials.new("CLAY")
m.use_nodes = True
b = m.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (0.62, 0.60, 0.55, 1.0)
b.inputs["Roughness"].default_value = 0.7
for ob in bpy.data.objects:
    if ob.type != 'MESH' or not ob.name.startswith("HZ_Boots"):
        continue
    if flat:
        for p in ob.data.polygons:
            p.use_smooth = False
    for s in ob.material_slots:
        s.material = m
hz_preview.setup_scene()
hz_preview.render_views(prefix, views, samples=24)
