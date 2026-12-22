import bpy, bmesh
from mathutils import Vector
base = bpy.data.objects["HZ_Soldier"]
dg = bpy.context.evaluated_depsgraph_get(); ev = base.evaluated_get(dg)
me = bpy.data.meshes.new_from_object(ev)
bm = bmesh.new(); bm.from_mesh(me)
for (z0,z1) in ((0.450,0.478),(0.552,0.580),(0.45,0.49),(0.54,0.585)):
    b2 = bm.copy()
    kill=[v for v in b2.verts if not (z0 <= v.co.z <= z1)]
    print("band",z0,z1,"keep",len(b2.verts)-len(kill))
    bmesh.ops.delete(b2, geom=kill, context='VERTS')
    print("  after keep", len(b2.verts))
    for co,no,co_,ci_ in (((0,0,z0),(0,0,1),False,True),((0,0,z1),(0,0,1),True,False)):
        geom=b2.verts[:]+b2.edges[:]+b2.faces[:]
        bmesh.ops.bisect_plane(b2, geom=geom, dist=0.0008, plane_co=Vector(co), plane_no=Vector(no), clear_outer=co_, clear_inner=ci_)
        print("  after cut",co[2],len(b2.verts), len(b2.faces))
    b2.free()
