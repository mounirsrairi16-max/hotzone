"""Faces around the sole heel tip (right foot): print vertices/normals to find the crease."""
import bpy, bmesh

ob = bpy.data.objects["HZ_Boots"]
bm = bmesh.new()
bm.from_mesh(ob.data)
bm.normal_update()
fs = [f for f in bm.faces if f.calc_center_median().y > 0.0885 and 0.186 < f.calc_center_median().x < 0.194 and f.calc_center_median().z < 0.036]
print("faces", len(fs))
for f in sorted(fs, key=lambda f: (round(f.calc_center_median().z, 3), f.calc_center_median().x)):
    c = f.calc_center_median()
    print("  c=(%.4f,%.4f,%.4f) n=(%.2f,%.2f,%.2f) area=%.7f  v=%s" % (c.x, c.y, c.z, f.normal.x, f.normal.y, f.normal.z, f.calc_area(),
          [(round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4)) for v in f.verts]))
bm.free()
