# SILENT OUTBREAK asset builder: the infected. Run headless from the project folder:
#   blender -b --factory-startup -P tools/outbreak/build_infected.py -- <out_dir> [preview_dir] [cache_dir]
# Original first-party work, built from code (sculpt.py); no external source material.
#
#   sculpt   distance fields -> dense meshes with colour, roughness and tint per vertex
#   reduce   each part down to its share of the triangles
#   bake     colour, normals, occlusion/roughness/tint of the dense mesh onto two atlases
#   rig      14 bones, all with identity rest rotation, so that a joint's angles in
#            scripts/outbreak/infected_anim.gd are its bone's angles
#
# UV2 and the vertex colour carry each vertex's place in the bind pose (Godot: UV2 = x, y;
# COLOR.r = (0.25 - z) / 0.5): the shader puts wounds there, and they stay on the skin.
import bpy, sys, os, math
import numpy as np
from mathutils import Vector, Matrix, Euler
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sculpt as S
S.WORKERS = 12

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else "assets/models"
PREVIEW = ARGS[1] if len(ARGS) > 1 else ""
CACHE = ARGS[2] if len(ARGS) > 2 else ""
TEXTURES = os.path.join(OUT, "..", "textures")      # next to the models: assets/textures/infected_<atlas>/
SIZE = 2048
F = np.float32

arm_joint = lambda v, s: S.arm_point(v, s)
JOINTS = {"pelvis": (None, (0, 0, 0.95)), "torso": ("pelvis", (0, 0, 1.04)), "head": ("torso", (0, -0.008, 1.50)),
          "jaw": ("head", tuple(float(x) for x in S.HC + np.asarray((0, 0.004, -0.020))))}
for sd, s in (("L", -1), ("R", 1)):
    JOINTS["shoulder_" + sd] = ("torso", (s * S.SHOULDER[0], S.SHOULDER[1], S.SHOULDER[2]))
    JOINTS["elbow_" + sd] = ("shoulder_" + sd, arm_joint((0.012, 0, -0.285), s))
    JOINTS["hip_" + sd] = ("pelvis", (s * 0.088, 0, 0.92))
    JOINTS["knee_" + sd] = ("hip_" + sd, (s * 0.096, 0.006, 0.50))
    JOINTS["ankle_" + sd] = ("knee_" + sd, (s * 0.100, -0.012, 0.09))
BONES = list(JOINTS)


# ---------------------------------------------------------------- the parts
def head_c(kind):
    def f(p):
        c, r, b = S.skin_color(p, kind)
        c, r, _ = S.add_blood(c, r, b, p)
        return c, r, np.zeros(len(p), F)
    return f


def two(fn):
    def f(p):
        c, r = fn(p)
        return c, r, np.zeros(len(p), F)
    return f


def teeth_c(lower):
    def f(p):
        g = S.ss(-0.0005, 0.0005, S.teeth_field(p, lower)[1])
        c = np.tile(np.asarray((0.34, 0.25, 0.12), F), (len(p), 1)) * (1 + 0.35 * S.fbm(p, 300, 3, 5))[:, None]
        c = S.lerp(c, (0.090, 0.018, 0.016), 1 - g)
        c = S.lerp(c, (0.045, 0.005, 0.004), 0.8 * S.ss(0.0, 0.5, S.fbm(p, 110, 3, 6)))
        return c, np.full(len(p), 0.27, F), np.zeros(len(p), F)
    return f


def tongue_c(p):
    return np.tile(np.asarray((0.11, 0.028, 0.030), F), (len(p), 1)), np.full(len(p), 0.3, F), np.zeros(len(p), F)


def hair_c(p):
    c = np.tile(np.asarray((0.16, 0.16, 0.16), F), (len(p), 1)) * (1 + 0.8 * S.fbm(p, (420, 420, 60), 2, 3))[:, None]
    b = 0.9 * S.ss(0.2, 0.5, S.fbm(p, 24, 3, 4))
    c, r, k = S.add_blood(c, np.full(len(p), 0.62, F), b, p)
    return c, r, 1 - k


def cover_c(p):
    c, r, m, t = S.coverall_color(p)
    return c, r, t


def eye_c(p):
    q = S.mirror(p) - S.HC - np.asarray(S.EYE, F)
    k = np.hypot(q[:, 0], q[:, 2]) / 0.0122
    front = q[:, 1] > 0
    c = np.tile(np.asarray((0.42, 0.33, 0.24), F), (len(p), 1)) * (1 + 0.3 * S.fbm(p, 260, 3, 2))[:, None]
    v = S.ridged(p, 330, 2, 5)
    c = S.lerp(c, (0.30, 0.035, 0.025), S.ss(0.60, 0.85, v) * S.ss(0.45, 0.8, k))
    c = S.lerp(c, (0.30, 0.34, 0.31), S.ss(0.50, 0.44, k) * front)            # clouded iris
    c = S.lerp(c, (0.13, 0.15, 0.14), S.gauss(k, 0.47, 0.035) * front)
    c = S.lerp(c, (0.13, 0.14, 0.13), 0.75 * S.ss(0.20, 0.13, k) * front)      # and a pupil that no longer reacts
    return c, np.full(len(p), 0.09, F), np.zeros(len(p), F)


H = S.HC
box3 = lambda a, b: (H + np.asarray(a), H + np.asarray(b))
# name: (atlas, object, triangles, [(field, colour, lo, hi, step)])
PARTS = {
    "cover": ("body", "body", 9200, [(S.coverall_field, cover_c, (-0.62, -0.2, 0.12), (0.62, 0.2, 1.56), 0.0033)]),
    "arms": ("body", "body", 4000, [(lambda p, s=s: S.arm_field(p, s), two(lambda p, s=s: S.arm_color(p, s)),
                                     (min(s * 0.36, s * 0.66), -0.10, 0.84), (max(s * 0.36, s * 0.66), 0.12, 1.24), 0.0021) for s in (-1, 1)]),
    "boots": ("body", "body", 1700, [(S.boot_field, two(S.boot_color), (-0.17, -0.09, -0.005), (0.17, 0.2, 0.24), 0.0023)]),
    "vest": ("body", "vest", 3000, [(S.vest_field, S.vest_color, (-0.25, -0.18, 1.0), (0.25, 0.2, 1.48), 0.0026)]),
    "helmet": ("body", "helmet", 1500, [(S.helmet_field, S.helmet_color, (-0.13, -0.16, 1.62), (0.13, 0.2, 1.79), 0.0017)]),
    "head0": ("head", "head0", 6000, [(lambda p: S.head_field(p, 0), head_c(0), (-0.17, -0.13, 1.335), (0.17, 0.145, 1.75), 0.0015)]),
    "head1": ("head", "head1", 6000, [(lambda p: S.head_field(p, 1), head_c(1), (-0.17, -0.13, 1.335), (0.17, 0.145, 1.75), 0.0015)]),
    "hair": ("head", "hair", 3000, [(lambda p: S.hair_field(p, 0), hair_c, (-0.12, -0.15, 1.52), (0.12, 0.12, 1.76), 0.0013)]),
    "mouth": ("head", "mouth", 1900, [(lambda p, l=l: S.teeth_field(p, l)[0], teeth_c(l), *box3((-0.04, 0.03, -0.09), (0.04, 0.1, -0.04)), 0.0006) for l in (0, 1)]
              + [(S.tongue_field, tongue_c, *box3((-0.03, 0.01, -0.095), (0.03, 0.09, -0.06)), 0.001)]),
    "eyes": ("head", "eyes", 0, []),
}


# ---------------------------------------------------------------- meshes
def mesh_object(name, v, faces, attrs=None):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v))
    me.vertices.foreach_set("co", v.astype(F).ravel())
    me.loops.add(faces.size)
    me.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
    me.polygons.add(len(faces))
    me.polygons.foreach_set("loop_start", np.arange(0, faces.size, faces.shape[1], dtype=np.int32))
    me.update(calc_edges=True)
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    for n, c in (attrs or {}).items():
        a = me.color_attributes.new(n, 'FLOAT_COLOR', 'POINT')
        a.data.foreach_set("color", np.concatenate([c, np.ones((len(c), 1))], 1).astype(F).ravel())
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def eyes_mesh():
    vs, fs, n = [], [], 0
    seg, rows = 20, 12
    for s in (-1, 1):
        c = S.HC + np.asarray((s * S.EYE[0], S.EYE[1], S.EYE[2]), F)
        for r in range(rows + 1):                  # poles front and back
            th = math.pi * r / rows
            for i in range(seg):
                a = math.tau * i / seg
                vs.append(c + 0.0122 * np.asarray((math.sin(th) * math.cos(a), math.cos(th), math.sin(th) * math.sin(a)), F))
        for r in range(rows):
            for i in range(seg):
                j = (i + 1) % seg
                fs.append((n + r * seg + i, n + r * seg + j, n + (r + 1) * seg + j, n + (r + 1) * seg + i))
        n += (rows + 1) * seg
    return np.asarray(vs, F), np.asarray(fs)


def dense(name):
    """The dense mesh of one part, from the cache if the sculpt has not changed."""
    import hashlib
    key = hashlib.md5(open(S.__file__, "rb").read() + open(os.path.abspath(__file__), "rb").read().split(b"# ---------------------------------------------------------------- meshes")[0]).hexdigest()[:10]
    path = os.path.join(CACHE, "%s_%s.npz" % (name, key)) if CACHE else ""
    if path and os.path.exists(path):
        d = np.load(path)
        return d["v"], d["f"], d["c"], d["x"]
    vs, fs, cs, xs, n = [], [], [], [], 0
    for field, color, lo, hi, h in PARTS[name][3]:
        v, f = S.surface(field, lo, hi, h)
        c, r, t = S.chunked(color, v)
        vs.append(v), fs.append(f + n), cs.append(c), xs.append(np.stack([r, t, np.zeros_like(r)], 1))
        n += len(v)
    out = [np.concatenate(k) for k in (vs, fs, cs, xs)]
    if path:
        os.makedirs(CACHE, exist_ok=True)
        np.savez(path, v=out[0], f=out[1], c=out[2], x=out[3])
    return out


def only(*objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[-1]


def make_low(name, high):
    if name == "hair":                               # from a coarser sampling: the clumps, not the strands
        field, _, lo, hi, _ = PARTS[name][3][0]
        o = mesh_object("low_" + name, *S.surface(field, lo, hi, 0.0030))
    else:
        o = bpy.data.objects.new("low_" + name, high.data.copy())
        bpy.context.scene.collection.objects.link(o)
    for a in list(o.data.color_attributes):
        o.data.color_attributes.remove(a)
    only(o)
    if PARTS[name][2]:
        # Loose crumbs first, then the reduction
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(o.data)
        seen, drop = set(), []
        for v in bm.verts:
            if v in seen:
                continue
            isle, todo = [], [v]
            seen.add(v)
            while todo:
                w = todo.pop()
                isle.append(w)
                for e in w.link_edges:
                    x = e.other_vert(w)
                    if x not in seen:
                        seen.add(x)
                        todo.append(x)
            if len(isle) < (60 if name == "hair" else 260):
                drop += isle
        bmesh.ops.delete(bm, geom=drop, context='VERTS')
        bm.to_mesh(o.data)
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        bm.free()
        md = o.modifiers.new("d", 'DECIMATE')
        md.ratio = PARTS[name][2] / tris
        md.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="d")
        o.data.validate()
    o.data.polygons.foreach_set("use_smooth", np.ones(len(o.data.polygons), bool))
    return o


# ---------------------------------------------------------------- baking
def bake(atlas, highs, lows):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    img = {}
    for k in ("Col", "Aux", "normal", "ao"):
        im = bpy.data.images.new("%s_%s" % (atlas, k), SIZE, SIZE, alpha=False, float_buffer=True)
        im.colorspace_settings.name = 'Non-Color'
        if k == "normal":
            im.generated_color = (0.5, 0.5, 1, 1)
        img[k] = im
    hm = bpy.data.materials.new("bake_high")
    hm.use_nodes = True
    nt = hm.node_tree
    nt.nodes.clear()
    at = nt.nodes.new("ShaderNodeVertexColor")
    em = nt.nodes.new("ShaderNodeEmission")
    df = nt.nodes.new("ShaderNodeBsdfDiffuse")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(at.outputs[0], em.inputs[0])
    lm = bpy.data.materials.new("bake_low")
    lm.use_nodes = True
    tex = lm.node_tree.nodes.new("ShaderNodeTexImage")
    lm.node_tree.nodes.active = tex
    for o in highs.values():
        o.data.materials.append(hm)
    for o in lows.values():
        o.data.materials.append(lm)
    for k in img:
        tex.image = img[k]
        nt.links.new((df if k in ("normal", "ao") else em).outputs[0], out.inputs[0])
        if k in ("Col", "Aux"):
            at.layer_name = k
        sc.cycles.samples = 24 if k == "ao" else 2
        for n, lo in lows.items():
            for m, o in highs.items():                     # one part at a time; it shades itself only
                o.hide_render = m != n
            for m, o in lows.items():
                o.hide_render = m != n
            only(highs[n], lo)
            small = n in ("eyes", "mouth")
            bpy.ops.object.bake(type={"normal": 'NORMAL', "ao": 'AO'}.get(k, 'EMIT'), use_selected_to_active=True,
                                cage_extrusion=0.0012 if small else 0.006, max_ray_distance=0.003 if small else 0.014, margin=10, use_clear=False)
        print("baked", atlas, k, flush=True)
    px = {k: np.array(im.pixels[:], F).reshape(SIZE, SIZE, 4) for k, im in img.items()}
    c = np.clip(px["Col"][..., :3], 0, 1)
    c = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)
    orm = np.stack([np.clip(px["ao"][..., 0], 0, 1) ** 0.85, np.clip(px["Aux"][..., 0], 0.05, 1), np.clip(px["Aux"][..., 1], 0, 1)], -1)
    paths = {}
    for k, a in (("albedo", c), ("arm", orm), ("normal", px["normal"][..., :3])):
        im = bpy.data.images.new("out", SIZE, SIZE, alpha=False)
        im.colorspace_settings.name = 'Non-Color'
        im.pixels.foreach_set(np.concatenate([a, np.ones((SIZE, SIZE, 1))], -1).astype(F).ravel())
        im.filepath_raw = os.path.abspath(os.path.join(TEXTURES, "infected_" + atlas, k + ".jpg"))
        os.makedirs(os.path.dirname(im.filepath_raw), exist_ok=True)
        im.file_format = 'JPEG'
        im.save(quality=93)
        paths[k] = im.filepath_raw
        bpy.data.images.remove(im)
    return paths


def unwrap(lows):
    for o in lows:
        o.data.uv_layers.new(name="UVMap")
    only(*lows)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.0025, area_weight=0.6, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.0025, rotate=True)
    bpy.ops.object.mode_set(mode='OBJECT')


# ---------------------------------------------------------------- rig
def weights(p, part):
    """Bone weights from where a point is in the bind pose."""
    w = {b: np.zeros(len(p), F) for b in BONES}
    x, y, z = p.T
    if part in ("helmet", "hair", "eyes", "head0", "head1", "mouth"):
        q = p - S.HC
        up = np.ones(len(p), F) if part not in ("head0", "head1") else S.ss(1.445, 1.535, z + 0.6 * np.maximum(0, y - 0.03))
        jaw = np.zeros(len(p), F)
        if part in ("head0", "head1"):
            line = -0.020 + (S.MOUTH_Z + 0.020) * np.clip((q[:, 1] - 0.004) / 0.076, 0, 1.1)
            jaw = S.ss(0.006, -0.007, q[:, 2] - line) * S.ss(0.004, 0.034, q[:, 1]) * up
        elif part == "mouth":
            jaw = (q[:, 2] < S.MOUTH_Z - 0.0002).astype(F)
        w["jaw"], w["head"], w["torso"] = jaw, up * (1 - jaw), 1 - up
        return w
    if part == "arms":
        w["elbow_R"], w["elbow_L"] = (x > 0).astype(F), (x < 0).astype(F)
        return w
    left = np.ones(len(p), F)
    for sd, s in (("L", -1), ("R", 1)):
        a = S.arm_space(p, s)
        arm = S.ss(0.050, -0.090, a[:, 2]) * S.ss(0.120, 0.076, np.hypot(a[:, 0], a[:, 1])) * (x * s > 0.06)
        el = S.ss(-0.232, -0.338, a[:, 2])
        w["elbow_" + sd], w["shoulder_" + sd] = arm * el, arm * (1 - el)
        left = left - arm
    leg = S.ss(0.965, 0.825, z)
    right = S.ss(-0.022, 0.022, x)
    for sd, k in (("L", 1 - right), ("R", right)):
        an, kn = S.ss(0.165, 0.105, z), S.ss(0.565, 0.435, z)
        w["ankle_" + sd] = left * leg * k * an
        w["knee_" + sd] = left * leg * k * (1 - an) * kn
        w["hip_" + sd] = left * leg * k * (1 - an) * (1 - kn)
    up = S.ss(0.985, 1.125, z)
    w["torso"] = left * (1 - leg) * up
    w["pelvis"] = left * (1 - leg) * (1 - up)
    return w


def rig(lows):
    ad = bpy.data.armatures.new("Rig")
    arm = bpy.data.objects.new("Rig", ad)
    bpy.context.scene.collection.objects.link(arm)
    only(arm)
    bpy.ops.object.mode_set(mode='EDIT')
    for n, (par, at) in JOINTS.items():
        b = ad.edit_bones.new(n)
        b.head, b.tail, b.roll = at, Vector(at) + Vector((0, 0.05, 0)), 0
        if par:
            b.parent = ad.edit_bones[par]
    bpy.ops.object.mode_set(mode='OBJECT')
    for b in ad.bones:
        assert (b.matrix_local.to_3x3() - Matrix.Identity(3)).median_scale < 1e-4 or b.matrix_local.to_quaternion().angle < 1e-3, b.name
    for n, o in lows.items():
        me = o.data
        p = np.empty(len(me.vertices) * 3, F)
        me.vertices.foreach_get("co", p)
        p = p.reshape(-1, 3)
        w = weights(p, n)
        m = np.stack([w[b] for b in BONES], 1)
        if n in ("cover", "vest", "head0", "head1"):
            e = np.empty(len(me.edges) * 2, np.int32)
            me.edges.foreach_get("vertices", e)
            e = e.reshape(-1, 2)
            for _ in range(3):
                acc, cnt = m.copy(), np.ones(len(p))
                np.add.at(acc, e[:, 0], m[e[:, 1]]), np.add.at(acc, e[:, 1], m[e[:, 0]])
                np.add.at(cnt, e[:, 0], 1), np.add.at(cnt, e[:, 1], 1)
                m = acc / cnt[:, None]
        cut = np.sort(m, 1)[:, -4][:, None]
        m = np.where(m >= np.maximum(cut, 0.004), m, 0)
        m /= m.sum(1, keepdims=True)
        for k, b in enumerate(BONES):
            if m[:, k].max() <= 0:
                continue
            g = o.vertex_groups.new(name=b)
            for i in np.nonzero(m[:, k])[0]:
                g.add([int(i)], float(m[i, k]), 'REPLACE')
        # Where each vertex is in the bind pose
        uv = me.uv_layers.new(name="Bind")
        li = np.empty(len(me.loops), np.int32)
        me.loops.foreach_get("vertex_index", li)
        uv.data.foreach_set("uv", np.stack([p[li, 0], 1 - p[li, 2]], 1).astype(F).ravel())
        ca = me.color_attributes.new("Bind", 'FLOAT_COLOR', 'POINT')
        c = np.ones((len(p), 4), F)
        c[:, 0] = (p[:, 1] + 0.25) / 0.5
        c[:, 1:3] = 0
        ca.data.foreach_set("color", c.ravel())
        me.color_attributes.active_color = ca
        me.uv_layers.active = me.uv_layers["UVMap"]
    return arm


def material(name, tex):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    if tex:                                          # preview only; the game has its own shader
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        uv = nt.nodes.new("ShaderNodeUVMap")
        uv.uv_map = "UVMap"
        t = {}
        for k in tex:
            t[k] = nt.nodes.new("ShaderNodeTexImage")
            t[k].image = bpy.data.images.load(tex[k], check_existing=True)
            t[k].image.colorspace_settings.name = 'sRGB' if k == "albedo" else 'Non-Color'
            nt.links.new(uv.outputs[0], t[k].inputs[0])
        sp = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(t["arm"].outputs[0], sp.inputs[0])
        nt.links.new(sp.outputs[1], b.inputs["Roughness"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = "UVMap"
        nt.links.new(t["normal"].outputs[0], nm.inputs[1])
        nt.links.new(nm.outputs[0], b.inputs["Normal"])
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type, mx.blend_type, mx.name = 'RGBA', 'MULTIPLY', "tint"
        nt.links.new(sp.outputs[2], mx.inputs[0])
        nt.links.new(t["albedo"].outputs[0], mx.inputs[6])
        nt.links.new(mx.outputs[2], b.inputs["Base Color"])
    return m


def set_tint(m, c):
    m.node_tree.nodes["tint"].inputs[7].default_value = (*c, 1)


# ---------------------------------------------------------------- preview
def pose(arm, p):
    """Angles as infected_anim.gd gives them: Godot axes, arms hanging at zero."""
    down = {"L": Matrix.Rotation(-S.ARM_OUT, 3, 'Y'), "R": Matrix.Rotation(S.ARM_OUT, 3, 'Y')}
    C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    for b in arm.pose.bones:
        x, y, z = p.get(b.name, (0, 0, 0))
        g = Matrix.Rotation(y, 3, 'Y') @ Matrix.Rotation(x, 3, 'X') @ Matrix.Rotation(z, 3, 'Z')
        r = C @ g @ C.inverted()
        sd = b.name[-1]
        if b.name.startswith("shoulder"):
            r = r @ down[sd]
        elif b.name.startswith("elbow"):
            r = down[sd].inverted() @ r @ down[sd]
        b.rotation_mode = 'QUATERNION'
        b.rotation_quaternion = r.to_quaternion()


def render(path, at, frm, res=(800, 1000), lens=60):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("cam") or bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    if cam.name not in sc.collection.objects:
        sc.collection.objects.link(cam)
        for n, p, e, col in (("key", (1.6, 2.6, 3.0), 90, (1, 0.93, 0.82)), ("rim", (-1.8, -2.0, 2.6), 90, (0.6, 0.75, 1)), ("fill", (-2.4, 2.2, 1.2), 22, (0.8, 0.85, 1))):
            l = bpy.data.objects.new(n, bpy.data.lights.new(n, 'AREA'))
            l.data.energy, l.data.color, l.data.size = e, col, 0.9
            l.location = p
            l.rotation_euler = (Vector((0, 0, 1.2)) - Vector(p)).to_track_quat('-Z', 'Y').to_euler()
            sc.collection.objects.link(l)
        sc.world = bpy.data.worlds.new("w")
        sc.world.use_nodes = True
        sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.02, 0.024, 0.028, 1)
    cam.data.lens, cam.data.clip_start = lens, 0.01
    cam.location = frm
    cam.rotation_euler = (Vector(at) - Vector(frm)).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.cycles.samples = 32
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- main
bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(OUT, exist_ok=True)
highs, lows, tex = {}, {}, {}
for n in PARTS:
    if n == "eyes":
        v, f = eyes_mesh()
        c, r, t = eye_c(v)
        x = np.stack([r, t, np.zeros_like(r)], 1)
        # The bake source of the eyes is the same ball with four times the vertices per side
        lows[n] = mesh_object("low_eyes", v, f)
        import bmesh
        hi = mesh_object("high_eyes", v, f)
        only(hi)
        md = hi.modifiers.new("s", 'SUBSURF')
        md.levels = 3
        bpy.ops.object.modifier_apply(modifier="s")
        hv = np.empty(len(hi.data.vertices) * 3, F)
        hi.data.vertices.foreach_get("co", hv)
        hv = hv.reshape(-1, 3)
        ctr = S.HC + np.asarray(S.EYE, F) * np.stack([np.sign(hv[:, 0]), np.ones(len(hv)), np.ones(len(hv))], 1).astype(F)
        hv = ctr + (hv - ctr) / np.linalg.norm(hv - ctr, axis=1, keepdims=True) * 0.0122
        hi.data.vertices.foreach_set("co", hv.astype(F).ravel())
        c, r, t = eye_c(hv.astype(F))
        for k, a in (("Col", c), ("Aux", np.stack([r, t, t], 1))):
            ca = hi.data.color_attributes.new(k, 'FLOAT_COLOR', 'POINT')
            ca.data.foreach_set("color", np.concatenate([a, np.ones((len(a), 1))], 1).astype(F).ravel())
        highs[n] = hi
        continue
    v, f, c, x = dense(n)
    highs[n] = mesh_object("high_" + n, v, f, {"Col": c, "Aux": x})
    lows[n] = make_low(n, highs[n])
    print("part", n, len(v), "->", len(lows[n].data.polygons), "tris", flush=True)
for atlas in ("body", "head"):
    part = [n for n in PARTS if PARTS[n][0] == atlas]
    unwrap([lows[n] for n in part])
    tex[atlas] = bake(atlas, {n: highs[n] for n in part}, {n: lows[n] for n in part})
for o in highs.values():
    bpy.data.objects.remove(o)
arm = rig(lows)
mats = {n: material("infected_" + n, tex[a]) for n, a in (("body", "body"), ("vest", "body"), ("helmet", "body"), ("head", "head"), ("hair", "head"), ("eye", "head"))}
final = {}
for name in dict.fromkeys(PARTS[n][1] for n in PARTS):
    group = [lows[n] for n in PARTS if PARTS[n][1] == name]
    only(*group)
    if len(group) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    o.data.materials.clear()
    o.data.materials.append(mats[{"head0": "head", "head1": "head", "mouth": "head", "eyes": "eye"}.get(name, name)])
    o.data.polygons.foreach_set("material_index", np.zeros(len(o.data.polygons), np.int32))
    o.parent = arm
    md = o.modifiers.new("Armature", 'ARMATURE')
    md.object = arm
    o.hide_render = False
    final[name] = o
    print("object", name, len(o.data.vertices), "verts", len(o.data.polygons), "tris", flush=True)
if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)
    set_tint(mats["body"], (0.62, 0.74, 1.0)), set_tint(mats["vest"], (1.7, 0.66, 0.12)), set_tint(mats["helmet"], (1.35, 1.0, 0.18)), set_tint(mats["hair"], (0.28, 0.2, 0.15))
    for n in ("vest", "helmet", "head1"):
        final[n].hide_render = True
    pose(arm, {"torso": (-0.12, 0, 0.05), "head": (0.05, 0.15, 0.12), "shoulder_L": (0.2, 0, -0.08), "shoulder_R": (0.1, 0, 0.08), "elbow_L": (0.3, 0, 0), "elbow_R": (0.25, 0, 0), "knee_L": (-0.14, 0, 0)})
    render(os.path.join(PREVIEW, "stand.png"), (0, 0, 0.88), (1.1, 3.4, 1.3))
    render(os.path.join(PREVIEW, "face.png"), (0, 0.05, 1.60), (0.2, 0.95, 1.64), (700, 800), 80)
    for n, h in (("vest", 0), ("helmet", 0), ("head1", 0), ("head0", 1), ("hair", 1)):
        final[n].hide_render = bool(h)
    pose(arm, {"torso": (-0.34, 0.1, 0.06), "head": (0.30, -0.1, 0.2), "jaw": (-0.30, 0, 0), "shoulder_L": (1.25, 0, -0.1), "shoulder_R": (1.0, 0, 0.12), "elbow_L": (0.35, 0, 0), "elbow_R": (0.6, 0, 0),
               "hip_L": (0.55, 0, 0), "knee_L": (-0.35, 0, 0), "hip_R": (-0.35, 0, 0), "knee_R": (-0.7, 0, 0), "ankle_R": (-0.3, 0, 0)})
    render(os.path.join(PREVIEW, "chase.png"), (0, 0.15, 0.95), (2.2, 2.7, 1.35), (900, 1000))
    render(os.path.join(PREVIEW, "face1.png"), (0, 0.25, 1.53), (-0.55, 1.15, 1.55), (700, 800), 80)
    pose(arm, {})
for m in mats.values():                              # the glb carries names, not textures
    m.use_nodes = False
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        if nd.type not in ('BSDF_PRINCIPLED', 'OUTPUT_MATERIAL'):
            nt.nodes.remove(nd)
only(*final.values(), arm)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(OUT, "infected.glb")), export_format='GLB', use_selection=True, export_yup=True, export_animations=False,
                          export_skins=True, export_tangents=True, export_vertex_color='ACTIVE', export_all_influences=False, export_apply=False, export_def_bones=False)
print("exported", flush=True)
