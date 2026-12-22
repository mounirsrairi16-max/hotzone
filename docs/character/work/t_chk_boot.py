"""Inspect HZ_Boots geometry in boot_test.blend: boundaries, non-manifold, loose parts, bounds, orientation."""
import bpy, bmesh

ob = bpy.data.objects["HZ_Boots"]
bm = bmesh.new()
bm.from_mesh(ob.data)
bm.verts.ensure_lookup_table()
bm.normal_update()
print("HZ_Boots verts %d faces %d tris %d" % (len(bm.verts), len(bm.faces), sum(len(f.verts) - 2 for f in bm.faces)))
bnd = [e for e in bm.edges if len(e.link_faces) == 1]
multi = [e for e in bm.edges if len(e.link_faces) > 2]
inc = [e for e in bm.edges if len(e.link_faces) == 2 and not e.is_contiguous]
zero = [f for f in bm.faces if f.calc_area() < 1e-10]
print("boundary edges %d  multi(>2) %d  inconsistent %d  zero-area %d" % (len(bnd), len(multi), len(inc), len(zero)))
seen = set()
comps = []
for v in bm.verts:
    if v.index in seen:
        continue
    stack = [v]
    seen.add(v.index)
    vs = []
    while stack:
        u = stack.pop()
        vs.append(u)
        for e in u.link_edges:
            w = e.other_vert(u)
            if w.index not in seen:
                seen.add(w.index)
                stack.append(w)
    fs = set()
    for u in vs:
        for f in u.link_faces:
            fs.add(f)
    vol = sum(f.calc_center_median().dot(f.normal) * f.calc_area() / 3.0 for f in fs)
    nm = [min(u.co[k] for u in vs) for k in range(3)]
    mx = [max(u.co[k] for u in vs) for k in range(3)]
    comps.append((len(vs), vol, nm, mx, len(fs)))
print("components", len(comps), "  inverted (vol<0):", sum(1 for c in comps if c[1] < 0))
for n, vol, mn, mx, nf in sorted(comps, key=lambda c: -c[0])[:10]:
    print("  n=%5d faces=%5d vol=%.7f %s x[%.3f,%.3f] y[%.3f,%.3f] z[%.3f,%.3f]" % (n, nf, vol, "INV" if vol < 0 else "ok ", mn[0], mx[0], mn[1], mx[1], mn[2], mx[2]))
bm.free()
