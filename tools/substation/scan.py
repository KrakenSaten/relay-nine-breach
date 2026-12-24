# Reads the rooms of Substation 9-B from their scene files and says where everything stands:
# the walls as boxes, and the bounding box of every other mesh and collider, in level space
# (Godot axes). Needs Blender (for the sizes of the models). Used by build_dressing.py.
import bpy, os, re
import numpy as np

LEVEL = "scenes/levels/substation_9b/"
# what the walls themselves are made of, and floors: not obstacles
SHELL = re.compile(r"Box_(wall|floor|pump_floor|core_floor|office_floor|ceiling|flat_141617ff)")
_models = {}


def _corners(lo, hi):
    return np.array([(x, y, z, 1) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])], float)


def _xf(s):
    v = [float(q) for q in s.split(",")]
    return np.array([[v[0], v[1], v[2], v[9]], [v[3], v[4], v[5], v[10]], [v[6], v[7], v[8], v[11]], [0, 0, 0, 1]])


def _import(path):
    """name of the mesh data -> (lo, hi) in its own space; and the whole file as (lo, hi)."""
    if path in _models:
        return _models[path]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))
    bpy.context.view_layer.update()
    kit = re.sub(r"\W", "_", os.path.splitext(os.path.basename(path))[0])
    parts, every = {}, []
    for o in [q for q in bpy.data.objects if q not in before]:
        if o.type == "MESH":
            c = np.array(o.bound_box)
            g = np.stack([c[:, 0], c[:, 2], -c[:, 1]], 1)
            parts[re.sub(r"\W", "_", kit + "_" + o.data.name)] = (g.min(0), g.max(0))
            w = np.array([(o.matrix_world @ q.co)[:] for q in o.data.vertices])
            if len(w):
                every.append(np.stack([w[:, 0], w[:, 2], -w[:, 1]], 1))
    for o in [q for q in bpy.data.objects if q not in before]:
        bpy.data.objects.remove(o)
    e = np.concatenate(every) if every else np.zeros((1, 3))
    _models[path] = (parts, (e.min(0), e.max(0)))
    return _models[path]


def _mesh_res(res):
    """res://assets/models/meshes/<kit>/<kit>_<mesh>.res -> (lo, hi)"""
    kit, name = os.path.basename(os.path.dirname(res)), os.path.basename(res)[:-4]
    path = next(p for p in ("assets/models/%s.glb" % kit, "assets/models/ph/%s.glb" % kit) if os.path.exists(p))
    parts = _import(path)[0]
    return parts.get(name) or next((parts[k] for k in parts if k.startswith(name)), None)


def scan(path, M=np.eye(4), out=None, room=None, owner=""):
    out = {"walls": [], "things": [], "rooms": {}, "lights": []} if out is None else out
    path = path[6:] if path.startswith("res://") else path
    text = open(path, encoding="utf-8").read()
    ext = {i: p for p, i in re.findall(r'path="([^"]*)"[^\n]* id="(.*?)"', text)}
    size = {}
    for kind, i, body in re.findall(r'\[sub_resource type="(\w+)" id="(.*?)"\]\n(.*?)(?=\n\n)', text, re.S):
        q = re.search(r"size = Vector3\((.*?)\)", body)
        r, h = re.search(r"(?:bottom_)?radius = ([\d.]+)", body), re.search(r"height = ([\d.]+)", body)
        if q:
            size[i] = np.array([float(v) for v in q[1].split(",")])
        elif kind in ("CylinderMesh", "CylinderShape3D") and r:
            size[i] = np.array([2 * float(r[1]), float(h[1]) if h else 2.0, 2 * float(r[1])])
    if "rooms/" in path:
        room = os.path.basename(path)[:-5]
        b = [float(v) for v in re.search(r"bounds = AABB\((.*?)\)", text)[1].split(",")]
        out["rooms"][room] = (np.array(b[:3]), np.array(b[:3]) + b[3:])
    where = {}
    for block in re.split(r"\n\n(?=\[node )", text)[1:]:
        head = block.split("\n")[0]
        name, par = re.search(r'name="(.*?)"', head)[1], re.search(r'parent="(.*?)"', head)
        par = par[1] if par else None
        P = M if par in (None, ".") else where.get(par)
        if P is None:
            continue
        x = re.search(r"\ntransform = Transform3D\((.*?)\)", block)
        X = P @ _xf(x[1]) if x else P
        where["." if par is None else name if par == "." else par + "/" + name] = X
        ins, kind = re.search(r'instance=ExtResource\("(.*?)"\)', head), re.search(r' type="(.*?)"', head)
        kind = kind[1] if kind else None

        def put(lo, hi):
            c = (_corners(lo, hi) @ X.T)[:, :3]
            rec = (room, owner or name, c.min(0), c.max(0))
            m = re.match(r"Box_wall(_\d+)?$", name)
            m2 = re.match(r"Box_wall_(lower|block)(_\d+)?$", name)
            if m or (m2 and m2[1] == "block"):
                out["walls"].append(rec)
            elif m2:
                out.setdefault("dado", []).append(rec)
            elif not SHELL.match(name):
                out["things"].append(rec)
            elif "ceiling" in name:
                out.setdefault("ceiling", []).append(rec)

        if "\nvisible = false" in block:
            continue
        if ins:
            p = ext[ins[1]]
            if "/dress_" in p:
                continue
            if p.endswith(".glb"):
                put(*_import(p[6:])[1])
            else:
                scan(p, X, out, room, "" if "rooms/" in p else name)
        elif kind == "MeshInstance3D":
            m = re.search(r'\nmesh = (\w+)\("(.*?)"\)', block)
            if m and m[1] == "ExtResource":
                b = _mesh_res(ext[m[2]])
                if b:
                    put(*b)
            elif m and m[2] in size:
                put(-size[m[2]] / 2, size[m[2]] / 2)
        elif kind == "CollisionShape3D":
            m = re.search(r'shape = SubResource\("(.*?)"\)', block)
            solid = (par or "").startswith("Static/") or "rooms/" not in path      # not the zones
            if m and m[1] in size and solid and not SHELL.match((par or "").split("/")[-1]):
                put(-size[m[1]] / 2, size[m[1]] / 2)
        elif kind == "Label3D":
            q = re.search(r'text = "(.*?)"', block, re.S)
            if q:
                s, f = float((re.search(r"pixel_size = (\S+)", block) or [0, .005])[1]), float((re.search(r"font_size = (\S+)", block) or [0, 32])[1])
                lines = q[1].split("\n")
                w = max(map(len, lines)) * f * s * .62
                put(np.array([-w / 2, -len(lines) * f * s * .65, -.03]), np.array([w / 2, len(lines) * f * s * .65, .03]))
        elif kind in ("OmniLight3D", "SpotLight3D"):
            out["lights"].append((room, X[:3, 3]))
        elif kind == "Marker3D" and "id = " in block:
            q = re.search(r'\nid = "(.*?)"', block)
            if q and (q[1] in ("code_note",) or q[1].startswith("night/suppressor")):
                put(np.array([-.35, -.35, -.35]), np.array([.35, .35, .35]))
    return out
