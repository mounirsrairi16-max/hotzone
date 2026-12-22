"""Crop a PNG region and upscale (nearest) for inspection.  blender -b --python crop.py -- in.png x0 y0 x1 y1 (top-left pixel coords) out.png"""
import bpy, sys
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
src, x0, y0, x1, y1, dst = a[0], int(a[1]), int(a[2]), int(a[3]), int(a[4]), a[5]
im = bpy.data.images.load(src)
w, h = im.size
px = np.empty(w * h * 4, dtype=np.float32)
im.pixels.foreach_get(px)
px = px.reshape(h, w, 4)[::-1]           # top-left origin
crop = px[y0:y1, x0:x1]
k = 4
crop = np.repeat(np.repeat(crop, k, axis=0), k, axis=1)
ch, cw = crop.shape[:2]
out = bpy.data.images.new("crop", cw, ch, alpha=True)
out.pixels.foreach_set(crop[::-1].ravel())
out.filepath_raw = dst
out.file_format = 'PNG'
out.save()
print("CROPPED", dst, cw, ch)
