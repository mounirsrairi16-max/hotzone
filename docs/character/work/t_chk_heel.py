"""Print the heel-end vertices of the sole (right foot) to see the real outline shape."""
import bpy, bmesh

ob = bpy.data.objects["HZ_Boots"]
bm = bmesh.new()
bm.from_mesh(ob.data)
vs = [v.co for v in bm.verts if 0.085 <= v.co.y <= 0.092 and v.co.x > 0 and v.co.z < 0.05 and v.co.z < 0.04]
for z in sorted(set(round(c.z, 3) for c in vs)):
    row = sorted([(round(c.y, 4), round(c.x, 4)) for c in vs if abs(c.z - z) < 0.0006])
    print("z=%.3f n=%d" % (z, len(row)), row)
bm.free()
