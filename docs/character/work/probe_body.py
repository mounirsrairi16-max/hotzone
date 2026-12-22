import bpy, sys, os
from mathutils import Vector
base = bpy.data.objects["HZ_Soldier"]
dg = bpy.context.evaluated_depsgraph_get()
me = bpy.data.meshes.new_from_object(base.evaluated_get(dg))
P = [base.matrix_world @ v.co for v in me.vertices]
print("BODY verts", len(P))
def row(label, pts):
    if not pts: print(label, "none"); return
    xs=[p.x for p in pts]; ys=[p.y for p in pts]; zs=[p.z for p in pts]
    print("%-28s n=%4d x[%.3f,%.3f] y[%.3f,%.3f] z[%.3f,%.3f]" % (label, len(pts), min(xs),max(xs),min(ys),max(ys),min(zs),max(zs)))
for z in (0.02,0.05,0.08,0.10,0.12,0.15,0.20,0.30,0.40,0.46,0.50,0.55,0.60,0.70,0.80,0.90,1.00,1.05,1.08,1.12,1.20,1.30,1.40,1.45,1.50,1.55,1.58,1.60,1.62,1.64,1.66,1.68,1.70,1.72,1.75,1.80,1.85,1.86):
    row("z=%.2f"%z, [p for p in P if abs(p.z-z)<0.008 and p.x>0])
# right foot only (x>0)
for z in (0.0,0.01,0.02,0.03,0.04,0.05,0.06,0.08,0.10,0.12,0.14,0.16):
    row("foot z=%.2f"%z, [p for p in P if abs(p.z-z)<0.006 and p.x>0.0 and p.z<0.2])
# head/neck
for z in (1.60,1.63,1.66,1.70,1.74,1.78,1.82):
    row("head z=%.2f"%z, [p for p in P if abs(p.z-z)<0.008 and abs(p.x)<0.12])
# arm right: shoulder, elbow, wrist positions
ARM=[Vector((0.193,-0.019,1.523)),Vector((0.386,-0.028,1.304)),Vector((0.520,-0.222,1.174)),Vector((0.585,-0.350,1.075))]
for p in P:
    if p.x>0.17 and p.z>1.0:
        pass
def nearest(p):
    best=(9,0,None)
    for i in range(3):
        a,b=ARM[i],ARM[i+1]; ab=b-a
        t=max(0,min(1,(p-a).dot(ab)/ab.length_squared)); d=(a+ab*t-p).length
        if d<best[0]: best=(d,i+t,(a+ab*t))
    return best
for prm in (0.5,0.75,1.0,1.25,1.5,1.75,1.9,2.0,2.2,2.5,2.8,2.95):
    pts=[]
    for p in P:
        if p.x>0 and p.z>0.9:
            d,t,c=nearest(p)
            if abs(t-prm)<0.03 and d<0.12: pts.append(p)
    row("arm prm=%.2f"%prm, pts)
