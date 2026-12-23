# SILENT OUTBREAK asset builder: the knife. Run headless:
#   blender -b --factory-startup -P tools/outbreak/build_models.py -- <out_dir> [preview_dir]
# Original first-party meshes, built from code; no external source material.
# Blender coords: X right, Y forward (becomes Godot -Z), Z up. Units: metres.
# The infected has a builder of its own: build_infected.py.
import bpy, math, sys, os
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else "assets/models"
PREVIEW = ARGS[1] if len(ARGS) > 1 else ""

COLORS = {  # linear base colour, metallic, roughness
    "steel": ((0.5, 0.5, 0.51), 1.0, 0.3),
    "gunmetal": ((0.05, 0.05, 0.055), 1.0, 0.4),
    "rubber": ((0.018, 0.018, 0.018), 0.0, 0.85),
}


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    base, metal, rough = COLORS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    b.inputs["Base Color"].default_value = (*base, 1)
    return m


def empty(name, parent, at, world):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    e.parent = parent
    e.location = Vector(at) - (Vector(world[parent.name]) if parent else Vector())
    world[name] = at
    return e


def obj(name, parent, verts, faces, material, color=None, smooth=True, sub=0, face_mat=None, extra=()):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    me.materials.append(mat(material))
    for x in extra:
        me.materials.append(mat(x))
    if face_mat:
        for p in me.polygons:
            p.material_index = face_mat(p.center)
    if sub:
        md = o.modifiers.new("s", "SUBSURF")
        md.levels = sub
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.modifier_apply(modifier="s")
        o.select_set(False)
        me = o.data
    # Outward normals whichever way the rings were wound.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    for i, v in enumerate(me.vertices):
        c = color(v.co) if color else (1, 1, 1)
        ca.data[i].color = (*c, 1.0)
    me.color_attributes.active_color = ca
    return o


def knife():
    """Built in the space of pistol.glb: the handle takes the place of the pistol's
    grip, so the right hand holds it with the same socket and the same finger pose."""
    W = {}
    root = empty("Knife", None, (0, 0, 0), W)
    # Godot (x, y, z) = Blender (x, z, -y). Handle axis: the pistol's grip rake.
    rake = math.radians(18.4)
    u = Vector((0, math.sin(rake), math.cos(rake)))       # up along the handle
    e = Vector((0, math.cos(rake), -math.sin(rake)))      # toward the edge
    c = Vector((0, 0.004, -0.066))
    X = Vector((1, 0, 0))

    def section(rows, segs=16, sq=2.6):
        vs, fs = [], []
        for t, off, rx, re in rows:
            for i in range(segs):
                a = math.tau * i / segs
                co, si = math.cos(a), math.sin(a)
                k = (abs(co) ** sq + abs(si) ** sq) ** (-1 / sq)
                vs.append(c + u * t + e * (off + re * si * k) + X * rx * co * k)
        n = len(rows)
        for r in range(n - 1):
            for i in range(segs):
                j = (i + 1) % segs
                fs.append((r * segs + i, r * segs + j, (r + 1) * segs + j, (r + 1) * segs + i))
        fs.append(tuple(range(segs)))
        fs.append(tuple((n - 1) * segs + i for i in range(segs)))
        return vs, fs
    rows = [(-0.062, 0, 0.009, 0.013), (-0.058, 0, 0.0125, 0.0175)]
    for i in range(22):
        t = -0.052 + i * 0.105 / 21
        groove = 0.0011 if i % 2 else 0.0
        swell = 0.0016 * math.cos(t * 34)
        rows.append((t, 0, 0.0122 + swell * 0.5 - groove, 0.0168 + swell - groove))
    rows.append((0.056, 0, 0.0125, 0.0175))
    v, f = section(rows)
    obj("handle", root, v, f, "rubber")
    v, f = section([(0.056, 0, 0.0125, 0.024), (0.058, 0, 0.0135, 0.027), (0.063, 0, 0.0135, 0.027), (0.065, 0, 0.012, 0.024)])
    obj("guard", root, v, f, "gunmetal")
    v, f = section([(-0.072, 0, 0.008, 0.011), (-0.07, 0, 0.0105, 0.0145), (-0.062, 0, 0.0105, 0.0145)])
    obj("pommel", root, v, f, "gunmetal")
    # Blade: spine, flat, ground edge; clip point.
    prof = [(0.063, -0.013, 0.0135), (0.075, -0.013, 0.015), (0.12, -0.013, 0.0155), (0.165, -0.0125, 0.015), (0.192, -0.0085, 0.0125), (0.213, -0.0025, 0.008), (0.229, 0.003, 0.0035)]
    vs, fs = [], []
    for t, sp, ed in prof:
        th = 0.0021 * (1.0 if t < 0.19 else max(0.12, (0.229 - t) / 0.04))
        g = sp + (ed - sp) * 0.52
        for x, o in ((-th, sp), (th, sp), (th, g), (0.00012, ed), (-0.00012, ed), (-th, g)):
            vs.append(c + u * t + e * o + X * x)
    for r in range(len(prof) - 1):
        for i in range(6):
            j = (i + 1) % 6
            fs.append((r * 6 + i, r * 6 + j, (r + 1) * 6 + j, (r + 1) * 6 + i))
    fs.append((0, 1, 2, 3, 4, 5))
    fs.append(tuple((len(prof) - 1) * 6 + i for i in range(6)))
    obj("blade", root, vs, fs, "steel", smooth=False)
    # The pistol's right-hand socket (Godot: t 0.03,-0.085,0.06), copied from pistol.glb
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT if os.path.exists(os.path.join(OUT, "pistol.glb")) else "assets/models", "pistol.glb"))
    new = [o for o in bpy.data.objects if o not in before]
    src = next(o for o in new if o.name.startswith("sock_hand_R"))
    mw = src.matrix_world.copy()
    for o in new:
        bpy.data.objects.remove(o)
    s = bpy.data.objects.new("sock_hand_R", None)
    bpy.context.collection.objects.link(s)
    s.parent = root
    s.matrix_basis = mw
    return root


def tree(o):
    out = [o]
    for ch in o.children:
        out += tree(ch)
    return out


def export(root, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in tree(root):
        o.select_set(True)
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True, export_animations=False, export_extras=False)
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    if "export_vertex_color" in props:
        kw["export_vertex_color"] = 'ACTIVE'
    bpy.ops.export_scene.gltf(**kw)


def render(path, at, frm, res=(900, 1000), lens=60):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("cam") or bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    if cam.name not in sc.collection.objects:
        sc.collection.objects.link(cam)
        for n, p, e, col in (("key", (2.2, 3.0, 3.2), 260, (1, 0.93, 0.82)), ("rim", (-2.4, -2.6, 2.8), 240, (0.6, 0.75, 1)), ("fill", (-3, 2.5, 1.2), 50, (0.8, 0.85, 1))):
            l = bpy.data.objects.new(n, bpy.data.lights.new(n, 'AREA'))
            l.data.energy, l.data.color, l.data.size = e, col, 1.2
            l.location = p
            l.rotation_euler = (Vector((0, 0, 1)) - Vector(p)).to_track_quat('-Z', 'Y').to_euler()
            sc.collection.objects.link(l)
        sc.world = bpy.data.worlds.new("w")
        sc.world.use_nodes = True
        sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.035, 0.04, 1)
    cam.data.lens = lens
    cam.location = frm
    cam.rotation_euler = (Vector(at) - Vector(frm)).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(OUT, exist_ok=True)
kn = knife()
export(kn, os.path.join(OUT, "knife.glb"))
if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)
    render(os.path.join(PREVIEW, "knife.png"), (0, 0.03, 0.01), (0.55, 0.25, 0.12), (800, 800), 70)
