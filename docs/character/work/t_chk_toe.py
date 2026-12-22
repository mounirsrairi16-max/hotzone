"""List faces near the outsole toe/heel tips (to find the dark rectangle)."""
import bpy, bmesh

ob = bpy.data.objects["HZ_Boots"]
bm = bmesh.new()
bm.from_mesh(ob.data)
bm.normal_update()
for label, ylo, yhi in (("TOE", -0.254, -0.246), ("HEEL", 0.086, 0.090)):
    print("==", label)
    fs = [f for f in bm.faces if ylo <= f.calc_center_median().y <= yhi and f.calc_center_median().z < 0.05]
    for f in sorted(fs, key=lambda f: (round(f.calc_center_median().z, 3), round(f.calc_center_median().x, 3))):
        c = f.calc_center_median()
        print("  c=(%.4f, %.4f, %.4f) n=(%.2f, %.2f, %.2f) area=%.6f verts=%d mat=%d" %
              (c.x, c.y, c.z, f.normal.x, f.normal.y, f.normal.z, f.calc_area(), len(f.verts), f.material_index))
bm.free()
print("MATS", [s.material.name if s.material else None for s in ob.material_slots])
