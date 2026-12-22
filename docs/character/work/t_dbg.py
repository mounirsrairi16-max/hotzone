import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ob = bpy.data.objects["HZ_Soldier"]; me = ob.data
mats = [m.name for m in me.materials]
# 1. knee pads: bounds per material
kp = {}
for p in me.polygons:
    mn = mats[p.material_index]
    if mn in ("HZEX_DarkOliveFabric", "HZEX_Rubber", "HZEX_BlackFabric"):
        zs = [me.vertices[v].co.z for v in p.vertices]; ys = [me.vertices[v].co.y for v in p.vertices]; xs=[me.vertices[v].co.x for v in p.vertices]
        if 0.40 < min(zs) and max(zs) < 0.62 and max(xs) < 0.3:
            d = kp.setdefault(mn, [9, -9, 9, -9, 0])
            d[0]=min(d[0], min(ys)); d[1]=max(d[1], max(ys)); d[2]=min(d[2], min(zs)); d[3]=max(d[3], max(zs)); d[4]+=1
print("KNEE MATS", kp)
# 2. raycast front of the neck base: from y=-0.4 toward +y at x=0..0.06, z=1.54..1.60 (only front faces hit)
bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
tree = BVHTree.FromBMesh(bm)
for z in (1.545, 1.555, 1.565, 1.572, 1.58, 1.59, 1.60, 1.62):
    row=[]
    for x in (0.0, 0.03, 0.06, 0.08, 0.10):
        loc, nrm, idx, dist = tree.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
        row.append("%s@%.3f" % (mats[bm.faces[idx].material_index].replace("HZEX_","") if loc else "-", loc.y if loc else 0))
    print("NECK z=%.3f" % z, " | ".join(row))
