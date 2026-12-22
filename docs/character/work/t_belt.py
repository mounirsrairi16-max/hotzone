import bpy, bmesh, sys, os, math
HERE=os.getcwd(); WS=os.path.abspath(os.path.join(HERE,"..","..","..","..",".."))
sys.path.insert(0, os.path.join(WS, "tools", "blender"))
import hz_common as C
base = bpy.data.objects["HZ_Soldier"]; scene = bpy.context.scene
def body_bmesh():
    ev = base.evaluated_get(bpy.context.evaluated_depsgraph_get()); me = bpy.data.meshes.new_from_object(ev)
    bm = bmesh.new(); bm.from_mesh(me); bpy.data.meshes.remove(me); return bm
bm = body_bmesh()
dl = bm.verts.layers.deform.active
if dl:
    for v in bm.verts: v[dl].clear()
kill=[v for v in bm.verts if not (1.045 <= v.co.z <= 1.093)]
bmesh.ops.delete(bm, geom=kill, context='VERTS'); bm.normal_update()
print("after keep", len(bm.verts), min(v.co.z for v in bm.verts), max(v.co.z for v in bm.verts))
for co,no,co_,ci_ in (((0,0,1.045),(0,0,1),False,True),((0,0,1.093),(0,0,1),True,False)):
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:]+bm.edges[:]+bm.faces[:], dist=0.0008, plane_co=co, plane_no=no, clear_outer=co_, clear_inner=ci_)
print("after cuts", len(bm.verts), min(v.co.z for v in bm.verts), max(v.co.z for v in bm.verts), len(bm.faces))
bm.normal_update()
for v in bm.verts:
    v.co += v.normal * 0.038
print("after inflate", min(v.co.z for v in bm.verts), max(v.co.z for v in bm.verts))
bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.3, use_axis_x=True, use_axis_y=True, use_axis_z=True)
print("after smooth", min(v.co.z for v in bm.verts), max(v.co.z for v in bm.verts))
me=bpy.data.meshes.new("B"); bm.to_mesh(me); ob=bpy.data.objects.new("B", me); scene.collection.objects.link(ob); bm.free()
bm=bmesh.new(); bm.from_mesh(ob.data); bm.normal_update()
print("pre-solidify z", min(v.co.z for v in bm.verts), max(v.co.z for v in bm.verts), "normals ok", sum(1 for v in bm.verts if v.normal.length<0.5))
bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.006)
print("post-solidify z", min(v.co.z for v in bm.verts), max(v.co.z for v in bm.verts), len(bm.verts), len(bm.faces))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bm.to_mesh(ob.data); bm.free()
bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active = ob
mod = ob.modifiers.new("HZD", 'DECIMATE'); mod.decimate_type='COLLAPSE'; mod.ratio=700.0/max(1,len(ob.data.polygons)); mod.use_collapse_triangulate=True
print("pre-decimate z", min(v.co.z for v in ob.data.vertices), max(v.co.z for v in ob.data.vertices), "polys", len(ob.data.polygons))
bpy.ops.object.modifier_apply(modifier=mod.name)
print("post-decimate z", min(v.co.z for v in ob.data.vertices), max(v.co.z for v in ob.data.vertices))
