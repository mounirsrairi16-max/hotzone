"""Render preview views of a saved character .blend.
Usage: blender -b <blend> --python render_stage.py -- <prefix> <views comma> [samples] [res WxH] [lens_scale]
"""
import bpy, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hz_preview

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
prefix = argv[0]
views = argv[1].split(",")
samples = int(argv[2]) if len(argv) > 2 else 40
res = tuple(int(x) for x in argv[3].split("x")) if len(argv) > 3 else None
lens_scale = float(argv[4]) if len(argv) > 4 else 1.0
hz_preview.setup_scene()
hz_preview.render_views(prefix, views, samples=samples, res=res, lens_scale=lens_scale)
