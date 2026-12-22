"""HOTZONE Blender helpers: PBR materials from Poly Haven textures, bmesh
primitives with box-projected UVs, bevels, joins and GLB export.
Authoring axes (Blender): +Y = Godot -Z (forward / "north"), +X = Godot +X,
+Z = Godot +Y (up). glTF export converts to Y-up for Godot.
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix, Euler

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "projects", "hotzone"))
TEX_DIR = os.path.join(ROOT, "assets", "textures")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for blk in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.armatures, bpy.data.actions):
        for it in list(blk):
            blk.remove(it)


# ---------------------------------------------------------------- materials
def _img(path, colorspace):
    key = os.path.basename(os.path.dirname(path)) + "_" + os.path.basename(path)
    im = bpy.data.images.get(key)
    if im is None:
        im = bpy.data.images.load(path)
        im.colorspace_settings.name = colorspace
    return im


def mat_pbr(name, tex, tile=2.0, tint=(1, 1, 1), rough_mul=1.0, normal_strength=1.0, metallic_mul=1.0):
    """Material from assets/textures/<tex>/{diff,nor,arm}.jpg (Poly Haven, CC0)."""
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes.get("Principled BSDF")
    d = os.path.join(TEX_DIR, tex)
    base = nodes.new("ShaderNodeTexImage")
    base.image = _img(os.path.join(d, "diff.jpg"), "sRGB")
    base.location = (-700, 300)
    if tuple(tint) != (1, 1, 1):
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs[0].default_value = 1.0
        links.new(base.outputs["Color"], mix.inputs[6])
        mix.inputs[7].default_value = (tint[0], tint[1], tint[2], 1.0)
        links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    else:
        links.new(base.outputs["Color"], bsdf.inputs["Base Color"])
    nor = nodes.new("ShaderNodeTexImage")
    nor.image = _img(os.path.join(d, "nor.jpg"), "Non-Color")
    nor.location = (-700, -300)
    nm = nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = normal_strength
    nm.location = (-350, -300)
    links.new(nor.outputs["Color"], nm.inputs["Color"])
    links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    arm = nodes.new("ShaderNodeTexImage")
    arm.image = _img(os.path.join(d, "arm.jpg"), "Non-Color")
    arm.location = (-700, 0)
    sep = nodes.new("ShaderNodeSeparateColor")
    sep.location = (-350, 0)
    links.new(arm.outputs["Color"], sep.inputs[0])
    if rough_mul != 1.0:
        mul = nodes.new("ShaderNodeMath")
        mul.operation = 'MULTIPLY'
        mul.use_clamp = True
        mul.inputs[1].default_value = rough_mul
        mul.location = (-150, -80)
        links.new(sep.outputs[1], mul.inputs[0])
        links.new(mul.outputs[0], bsdf.inputs["Roughness"])
    else:
        links.new(sep.outputs[1], bsdf.inputs["Roughness"])
    if metallic_mul != 1.0:
        mul2 = nodes.new("ShaderNodeMath")
        mul2.operation = 'MULTIPLY'
        mul2.use_clamp = True
        mul2.inputs[1].default_value = metallic_mul
        mul2.location = (-150, -220)
        links.new(sep.outputs[2], mul2.inputs[0])
        links.new(mul2.outputs[0], bsdf.inputs["Metallic"])
    else:
        links.new(sep.outputs[2], bsdf.inputs["Metallic"])
    m["tile"] = float(tile)
    m.diffuse_color = (0.8, 0.8, 0.8, 1.0)
    return m


def mat_flat(name, color, metallic=0.0, roughness=0.6, emission=None, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.0
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        m.blend_method = 'BLEND'
    m["tile"] = 1.0
    m.diffuse_color = (color[0], color[1], color[2], alpha)
    return m


# ---------------------------------------------------------------- geometry
def _finish(bm, name, mat, tile, smooth=False, uv=True, coll=False):
    if uv:
        uvl = bm.loops.layers.uv.verify()
        for f in bm.faces:
            f.normal_update()
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for l in f.loops:
                c = l.vert.co
                if ax == 0:
                    u, v = c.y, c.z
                elif ax == 1:
                    u, v = c.x, c.z
                else:
                    u, v = c.x, c.y
                l[uvl].uv = (u / tile, v / tile)
    for f in bm.faces:
        f.smooth = smooth if not isinstance(smooth, str) else (len(f.verts) <= 4 if smooth == "side" else True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if mat is not None:
        me.materials.append(mat)
    if coll:
        ob["hz_collide"] = True
    return ob


def _bevel(bm, off, seg=1, edges=None):
    if off <= 0:
        return
    bmesh.ops.bevel(bm, geom=edges if edges is not None else list(bm.edges), offset=off,
                    offset_type='OFFSET', segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)


def box(name, center, size, mat, bevel=0.0, seg=1, rot=None, smooth=False, coll=False, uv=True):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    _bevel(bm, bevel, seg)
    if rot is not None:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Euler(rot).to_matrix())
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(center))
    return _finish(bm, name, mat, float(mat.get("tile", 1.0)) if mat else 1.0, smooth, uv, coll)


def cyl(name, center, radius, depth, mat, axis='Z', verts=16, radius2=None, bevel=0.0, rot=None,
        smooth=True, coll=False, cap=True):
    """Cylinder/cone along `axis` ('X','Y','Z') centred at `center`."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=verts,
                          radius1=radius, radius2=radius2 if radius2 is not None else radius, depth=depth)
    if bevel > 0:
        caps = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6]
        _bevel(bm, bevel, 1, caps)
    if axis == 'X':
        r0 = Euler((0, math.radians(90), 0)).to_matrix()
    elif axis == 'Y':
        r0 = Euler((math.radians(90), 0, 0)).to_matrix()
    else:
        r0 = Matrix.Identity(3)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=r0)
    if rot is not None:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Euler(rot).to_matrix())
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(center))
    return _finish(bm, name, mat, float(mat.get("tile", 1.0)) if mat else 1.0, "side" if smooth else False, True, coll)


def sphere(name, center, radius, mat, subdiv=2, scale=(1, 1, 1), smooth=True, coll=False, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    for v in bm.verts:
        v.co.x *= scale[0]
        v.co.y *= scale[1]
        v.co.z *= scale[2]
    if rot is not None:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Euler(rot).to_matrix())
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(center))
    return _finish(bm, name, mat, float(mat.get("tile", 1.0)) if mat else 1.0, smooth, True, coll)


def prism(name, profile, extrude, origin, mat, axis='X', smooth=False, coll=False, bevel=0.0):
    """Extrude a 2D polygon. profile = [(a, b), ...] counter-clockwise.
    axis='X': profile is (Y, Z), extruded along X by `extrude` (centred).
    axis='Y': profile is (X, Z), extruded along Y. axis='Z': profile is (X, Y)."""
    bm = bmesh.new()
    h = extrude * 0.5
    def P(a, b, t):
        if axis == 'X':
            return Vector((t, a, b))
        if axis == 'Y':
            return Vector((a, t, b))
        return Vector((a, b, t))
    front = [bm.verts.new(P(a, b, h)) for a, b in profile]
    back = [bm.verts.new(P(a, b, -h)) for a, b in profile]
    bm.verts.ensure_lookup_table()
    n = len(profile)
    try:
        bm.faces.new(front)
    except Exception:
        pass
    try:
        bm.faces.new(list(reversed(back)))
    except Exception:
        pass
    for i in range(n):
        j = (i + 1) % n
        try:
            bm.faces.new([front[i], back[i], back[j], front[j]])
        except Exception:
            pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0:
        _bevel(bm, bevel, 1)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(origin))
    return _finish(bm, name, mat, float(mat.get("tile", 1.0)) if mat else 1.0, smooth, True, coll)


def plane_poly(name, pts, mat, thickness=0.0, smooth=False, coll=False, uv=True):
    """Flat polygon from 3D points (for road markings, decals, cloth panels)."""
    bm = bmesh.new()
    vs = [bm.verts.new(Vector(p)) for p in pts]
    try:
        f = bm.faces.new(vs)
    except Exception:
        pass
    bm.normal_update()
    if thickness > 0:
        r = bmesh.ops.extrude_face_region(bm, geom=list(bm.faces))
        vs2 = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, verts=vs2, vec=Vector((0, 0, -thickness)))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _finish(bm, name, mat, float(mat.get("tile", 1.0)) if mat else 1.0, smooth, uv, coll)


# ---------------------------------------------------------------- scene ops
def join(objs, name, props=()):
    objs = [o for o in objs if o is not None]
    if not objs:
        return None
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def empty(name, loc, rot_z=0.0, size=0.5):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = size
    e.location = Vector(loc)
    e.rotation_euler = (0.0, 0.0, rot_z)
    bpy.context.scene.collection.objects.link(e)
    return e


def export_glb(path, animations=False, apply_mods=True):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    kw = dict(filepath=path, export_format='GLB', use_selection=False, export_apply=apply_mods,
              export_yup=True, export_texcoords=True, export_normals=True, export_tangents=False,
              export_materials='EXPORT', export_image_format='JPEG', export_jpeg_quality=88,
              export_cameras=False, export_lights=False, export_extras=True,
              export_animations=animations)
    bpy.ops.export_scene.gltf(**kw)
    print("EXPORTED", path, os.path.getsize(path))
