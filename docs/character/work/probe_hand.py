import bpy, math
import numpy as np
from mathutils import Vector
base = bpy.data.objects["HZ_Soldier"]
dg = bpy.context.evaluated_depsgraph_get()
ev = base.evaluated_get(dg); me = ev.to_mesh()
P = [base.matrix_world @ v.co for v in me.vertices]
N = [base.matrix_world.to_3x3() @ v.normal for v in me.vertices]
ARM=[Vector((0.193,-0.019,1.523)),Vector((0.386,-0.028,1.304)),Vector((0.520,-0.222,1.174)),Vector((0.585,-0.350,1.075))]
def ap(p):
    best=(9,0,None)
    for i in range(3):
        a,b=ARM[i],ARM[i+1]; ab=b-a
        t=max(0,min(1,(p-a).dot(ab)/ab.length_squared)); d=(a+ab*t-p).length
        if d<best[0]: best=(d,i+t,(a+ab*t))
    return best
hand=[(p,n) for p,n in zip(P,N) if p.x>0.45 and p.z>1.0]
hp=[p for p,n in hand if ap(p)[1]>=2.02 and ap(p)[0]<0.08]
c=sum(hp,Vector())/len(hp)
X=np.array([[p.x-c.x,p.y-c.y,p.z-c.z] for p in hp])
cov=X.T@X/len(X); w,v=np.linalg.eigh(cov)
ax=[Vector([float(x) for x in v[:,i]]) for i in range(3)]
print("C", [round(float(x),3) for x in c])
for i in range(3):
    pr=X@np.array([float(x) for x in ax[i]])
    print("AX%d"%i, [round(float(x),3) for x in ax[i]], "ext", round(float(pr.min()),3), round(float(pr.max()),3))
# normals in central back region
sel=[(p,n) for p,n in hand if ap(p)[1]>=2.12 and ap(p)[1]<=2.38]
mn=sum((n for p,n in sel),Vector())/len(sel)
print("MEANNORMAL central hand", [round(float(x),3) for x in mn])
for sgn in (1,-1):
    a=ax[0]*sgn
    sel2=[p for p in hp if (p-c).dot(a)>0.028]
    print("SIDE ax0*%d"%sgn, len(sel2), "mean pos", [round(float(x),3) for x in (sum(sel2,Vector())/len(sel2))])
# thumb: verts far along +-axis1, print their center
for sgn in (1,-1):
    a=ax[1]*sgn
    s=[p for p in hp if (p-c).dot(a)>0.045]
    print("THUMBSIDE ax1*%d n=%d center=%s"%(sgn,len(s), [round(float(x),3) for x in (sum(s,Vector())/len(s))] if s else None))
# cuff rings
for prm in (1.80,1.86,1.90,1.94,1.98,2.02,2.10):
    pts=[p for p in P if p.x>0 and p.z>1.0 and abs(ap(p)[1]-prm)<0.02 and ap(p)[0]<0.10]
    if pts:
        xs=[p.x for p in pts]; ys=[p.y for p in pts]; zs=[p.z for p in pts]
        print("ARM %.2f n=%d x[%.3f,%.3f] y[%.3f,%.3f] z[%.3f,%.3f]"%(prm,len(pts),min(xs),max(xs),min(ys),max(ys),min(zs),max(zs)))
for z in (0.45,0.48,0.50,0.52,0.55,0.58):
    pts=[p for p in P if p.x>0.02 and abs(p.z-z)<0.012 and p.x<0.30 and p.z<0.6]
    if pts:
        xs=[p.x for p in pts]; ys=[p.y for p in pts]
        print("KNEE z=%.2f n=%d x[%.3f,%.3f] y[%.3f,%.3f]"%(z,len(pts),min(xs),max(xs),min(ys),max(ys)))
for z in (0.10,0.14,0.20,0.26,0.32,0.40):
    pts=[p for p in P if p.x>0.02 and abs(p.z-z)<0.015 and p.z<0.5]
    if pts:
        xs=[p.x for p in pts]; ys=[p.y for p in pts]
        print("LEG z=%.2f n=%d x[%.3f,%.3f] y[%.3f,%.3f]"%(z,len(pts),min(xs),max(xs),min(ys),max(ys)))
for z in (1.18,1.22,1.26,1.30,1.36,1.42,1.47,1.52,1.56,1.59):
    pts=[p for p in P if abs(p.z-z)<0.010 and ap(p)[0]>0.165 and abs(p.x)<0.31]
    if pts:
        xs=[p.x for p in pts]; ys=[p.y for p in pts]
        print("TORSO z=%.2f n=%d x[%.3f,%.3f] y[%.3f,%.3f]"%(z,len(pts),min(xs),max(xs),min(ys),max(ys)))
for x0 in (0.07,0.105,0.13):
    pts=[p for p in P if abs(abs(p.x)-x0)<0.02 and p.z>1.5]
    if pts:
        top=max(pts,key=lambda p:p.z)
        print("SHOULDER x0=%.3f top z=%.3f y=%.3f n=%d"%(x0,top.z,top.y,len(pts)))
ev.to_mesh_clear()
