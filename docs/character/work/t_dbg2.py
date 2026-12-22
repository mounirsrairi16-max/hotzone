import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ob = bpy.data.objects["HZ_Soldier"]; me = ob.data
mats = [m.name for m in me.materials]
bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
tree = BVHTree.FromBMesh(bm)
hits = {}
for iz in range(0, 26):
    z = 1.50 + iz * 0.006
    for ix in range(0, 31):
        x = ix * 0.004
        loc, nrm, idx, dist = tree.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
        if loc and mats[bm.faces[idx].material_index] == "HZEX_Skin":
            hits.setdefault(round(z, 3), []).append(round(x, 3))
for z in sorted(hits):
    print("SKIN z=%.3f x=%s" % (z, hits[z][:14]))
