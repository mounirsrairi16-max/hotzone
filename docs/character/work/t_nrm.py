import bpy, bmesh
ob = bpy.data.objects["HZ_Boots"]
bm = bmesh.new(); bm.from_mesh(ob.data); bm.normal_update()
def report(tag):
    fs = [f for f in bm.faces if f.calc_center_median().z < 0.0005 and f.calc_center_median().x > 0 and f.calc_center_median().y < -0.1]
    print(tag, "sole-bottom faces", len(fs), "nz>0:", sum(1 for f in fs if f.normal.z > 0), "nz<0:", sum(1 for f in fs if f.normal.z < 0))
    fs2 = [f for f in bm.faces if f.calc_center_median().z > 0.29 and abs(f.calc_center_median().x - 0.183) < 0.03 and f.calc_center_median().y < 0.01]
    print(tag, "shaft-top faces", len(fs2))
report("before")
r = bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
bm.normal_update()
report("after ")
bm.free()
