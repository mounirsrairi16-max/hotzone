import bpy
for o in bpy.data.objects:
    if o.type == 'MESH':
        zs = [ (o.matrix_world @ v.co).z for v in o.data.vertices ]
        ys = [ (o.matrix_world @ v.co).y for v in o.data.vertices ]
        t = sum(len(p.vertices)-2 for p in o.data.polygons)
        print("OBJ %-14s tris=%6d z[%.3f,%.3f] y[%.3f,%.3f] mats=%s" % (o.name, t, min(zs), max(zs), min(ys), max(ys), [s.material.name if s.material else None for s in o.material_slots]))
