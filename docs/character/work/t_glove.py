import bpy, bmesh, math
from mathutils import Vector
base = bpy.data.objects["HZ_Soldier"]
dg = bpy.context.evaluated_depsgraph_get(); ev = base.evaluated_get(dg)
me = bpy.data.meshes.new_from_object(ev)
P = [v.co.copy() for v in me.vertices]
ARM_PTS = {1: [Vector((0.193,-0.019,1.523)),Vector((0.386,-0.028,1.304)),Vector((0.520,-0.222,1.174)),Vector((0.585,-0.350,1.075))],
          -1: [Vector((-0.193,-0.019,1.523)),Vector((-0.386,-0.028,1.304)),Vector((-0.520,-0.222,1.174)),Vector((-0.585,-0.350,1.075))]}
def arm_param(p):
    best=(9.0,0.0)
    for pts in ARM_PTS.values():
        for i in range(3):
            a,b=pts[i],pts[i+1]; ab=b-a
            t=max(0.0,min(1.0,(p-a).dot(ab)/ab.length_squared)); d=(a+ab*t-p).length
            if d<best[0]: best=(d,i+t)
    return best[1],best[0]
keep=[p for p in P if arm_param(p)[0]>=1.86 and arm_param(p)[1]<0.095]
print("KEEP", len(keep))
G_END = ARM_PTS[1][1] + 0.885*(ARM_PTS[1][2]-ARM_PTS[1][1])
G_DIR = (ARM_PTS[1][2]-ARM_PTS[1][1]).normalized()
print("G_END", G_END, "G_DIR", G_DIR)
r=[p for p in keep if p.x>0]; l=[p for p in keep if p.x<0]
print("R", len(r), "L", len(l))
print("R right-of-plane", sum(1 for p in r if (p-G_END).dot(G_DIR)>0), "wrong", sum(1 for p in r if (p-G_END).dot(G_DIR)<0))
nl=Vector((G_DIR.x,-G_DIR.y,-G_DIR.z)); pl=Vector((-G_END.x,G_END.y,G_END.z))
print("L kept", sum(1 for p in l if (p-pl).dot(nl)<0), "removed", sum(1 for p in l if (p-pl).dot(nl)>0))
