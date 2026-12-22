"""Measure the foot + ankle of HZ_Soldier from stage1_base.blend (used to shape the boots)."""
import bpy, math

base = bpy.data.objects["HZ_Soldier"]
dg = bpy.context.evaluated_depsgraph_get()
ev = base.evaluated_get(dg)
me = bpy.data.meshes.new_from_object(ev)
BODY = [v.co.copy() for v in me.vertices]
print("BODY verts", len(BODY))

for sgn in (1, -1):
    foot = [p for p in BODY if p.x * sgn > 0 and p.z < 0.13 and abs(p.x) > 0.05]
    xs = [p.x for p in foot]; ys = [p.y for p in foot]; zs = [p.z for p in foot]
    print("\n=== FOOT side %+d verts %d  x[%.4f, %.4f] y[%.4f, %.4f] z[%.4f, %.4f]" % (sgn, len(foot), min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)))
    y0, y1 = min(ys), max(ys)
    n = 20
    for i in range(n):
        a = y0 + (y1 - y0) * i / n
        b = y0 + (y1 - y0) * (i + 1) / n
        sl = [p for p in foot if a <= p.y < b and p.z < 0.105]
        if not sl:
            print("  y[%.3f,%.3f] empty" % (a, b)); continue
        sxs = [p.x for p in sl]; szs = [p.z for p in sl]
        # top height at the centre line and max
        print("  y[%.3f,%.3f] n=%3d x[%.4f,%.4f] w=%.4f cx=%.4f zmax=%.4f zmin=%.4f" %
              (a, b, len(sl), min(sxs), max(sxs), max(sxs) - min(sxs), 0.5 * (min(sxs) + max(sxs)), max(szs), min(szs)))

    print("  ankle slices:")
    for z in (0.08, 0.10, 0.12, 0.14, 0.16, 0.20, 0.24, 0.28, 0.29, 0.31):
        sl = [p for p in BODY if p.x * sgn > 0 and abs(p.z - z) < 0.01 and 0.10 < abs(p.x) < 0.30]
        if not sl:
            print("    z=%.2f empty" % z); continue
        sxs = [p.x for p in sl]; sys_ = [p.y for p in sl]
        print("    z=%.2f n=%3d x[%.4f,%.4f] y[%.4f,%.4f] cx=%.4f cy=%.4f rx=%.4f ry=%.4f" %
              (z, len(sl), min(sxs), max(sxs), min(sys_), max(sys_), 0.5 * (min(sxs) + max(sxs)), 0.5 * (min(sys_) + max(sys_)),
               0.5 * (max(sxs) - min(sxs)), 0.5 * (max(sys_) - min(sys_))))

    # foot axis: principal direction in XY of the sole ring (z < 0.03)
    low = [p for p in foot if p.z < 0.03]
    cx = sum(p.x for p in low) / len(low); cy = sum(p.y for p in low) / len(low)
    sxx = sum((p.x - cx) ** 2 for p in low); syy = sum((p.y - cy) ** 2 for p in low); sxy = sum((p.x - cx) * (p.y - cy) for p in low)
    ang = 0.5 * math.atan2(2 * sxy, sxx - syy)
    print("  low-sole n=%d cx=%.4f cy=%.4f axis angle=%.1f deg" % (len(low), cx, cy, math.degrees(ang)))
bpy.data.meshes.remove(me)
