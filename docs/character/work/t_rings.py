import bpy
base = bpy.data.objects["HZ_Soldier"]
dg = bpy.context.evaluated_depsgraph_get(); ev = base.evaluated_get(dg)
me = bpy.data.meshes.new_from_object(ev)
P=[v.co.copy() for v in me.vertices]
for lo,hi,lab in ((0.42,0.60,"knee"),(0.22,0.36,"below knee"),(0.02,0.13,"foot")):
    zs=sorted(set(round(p.z,3) for p in P if lo<=p.z<=hi and p.x>0.03))
    print(lab, zs)
