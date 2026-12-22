import bpy
def rep(name, pred, lab):
    o = bpy.data.objects[name]
    me = o.data
    bad = [v for v in me.vertices if pred(v.co)]
    print("BAD %s %s n=%d" % (name, lab, len(bad)))
    for v in bad[:8]:
        mats = set(me.polygons[p].material_index for p in (pl for pl in [] ) )
        print("   v", v.index, [round(c,3) for c in v.co], "groups", [(o.vertex_groups[g.group].name, round(g.weight,2)) for g in v.groups][:4], "polys", len(v.link_edges) if hasattr(v,'link_edges') else '?')
rep("HZ_Belt", lambda c: c.z < 0.9 or c.z > 1.15, "out of band")
rep("HZ_Vest", lambda c: c.z < 1.1, "low")
rep("HZ_Trousers", lambda c: c.y < -0.2, "forward")
rep("HZ_Soldier", lambda c: c.z < -0.005, "below floor")
