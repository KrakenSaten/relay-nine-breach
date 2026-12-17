class_name InfectedBody
extends Node3D
## SILENT OUTBREAK: one infected worker. A procedurally built, skinned human
## (one Skeleton3D, one skinned ArrayMesh per variant, cached statically) with
## fully procedural animation in the style of scripts/ai/bot_anim.gd:
## closed-form springs (SpringMath), analytic two-bone IK, distance-driven
## gait with planted feet, keyframed ground transitions, gravity-driven
## collapse.
##
## Orientation: the unit faces -Z (Godot look_at convention). Internally the
## rig is built facing +Z and the rig node is turned 180 degrees under this
## node, so every mode faces -Z. Root y is the floor.
##
## The AI owns this node's transform and calls drive() every frame.

signal strike                              # batter: a fist/forearm/shoulder hits the door
signal lunge_hit                           # lunge: the moment of full reach
signal footstep(side: int, intensity: float)   # 0 left, 1 right; intensity 0..1

## Multiplier on the batter strike rhythm (0.35 slow, tired .. 1.4 frantic).
var batter_rate := 1.0

var hitboxes: Array[Area3D] = []

# ------------------------------------------------------------------ skeleton
enum {
	B_ROOT, B_HIPS, B_SPINE, B_CHEST, B_NECK, B_HEAD, B_JAW, B_BREATH,
	B_CLAV_L, B_UARM_L, B_FARM_L, B_HAND_L,
	B_CLAV_R, B_UARM_R, B_FARM_R, B_HAND_R,
	B_THIGH_L, B_SHIN_L, B_FOOT_L,
	B_THIGH_R, B_SHIN_R, B_FOOT_R,
	B_COUNT,
}
const BONE_NAMES: Array[String] = [
	"root", "hips", "spine", "chest", "neck", "head", "jaw", "breath",
	"clav_l", "uarm_l", "farm_l", "hand_l",
	"clav_r", "uarm_r", "farm_r", "hand_r",
	"thigh_l", "shin_l", "foot_l",
	"thigh_r", "shin_r", "foot_r",
]
const BONE_PARENT: Array[int] = [-1, 0, 1, 2, 3, 4, 5, 3, 3, 8, 9, 10, 3, 12, 13, 14, 1, 16, 17, 1, 19, 20]
const REF_H := 1.78          # bind height; the rig is scaled uniformly to the variant height
const ANKLE_H := 0.08
const HIPS_H := 0.97
const IMP_OMEGA := 11.0
const IMP_ZETA := 0.38

const GROUND_MODES := ["dormant_lie", "dormant_sit", "corpse_lie", "corpse_sit"]
const LOCO_MODES := ["idle", "shamble", "pursue", "investigate", "search"]

# ------------------------------------------------------------------ static caches
static var _cache := {}            # variant key -> {mesh, skin, joints}
static var _body_mat: ShaderMaterial
static var _tape_mat: ShaderMaterial
static var _gear_mat: StandardMaterial3D
static var _eye_mat: StandardMaterial3D
static var _grain: ImageTexture
static var _grain_n: ImageTexture
static var _grain_grey: ImageTexture

const BODY_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain_n : hint_normal, filter_linear_mipmap, repeat_enable;
instance uniform vec4 cloth1 : source_color = vec4(0.07, 0.08, 0.12, 1.0);
instance uniform vec4 cloth2 : source_color = vec4(0.05, 0.06, 0.09, 1.0);
instance uniform vec4 skin : source_color = vec4(0.55, 0.53, 0.50, 1.0);
instance uniform vec4 hair : source_color = vec4(0.05, 0.045, 0.04, 1.0);
instance uniform vec4 look_seed = vec4(0.0, 0.0, 0.5, 0.5);   // xy noise offset, z grime, w stain

void fragment() {
	vec4 c = COLOR;                 // r cloth1, g cloth2, b stain, a wear (1 clean .. 0 dark)
	float hw = UV2.x;               // hair
	float sk = clamp(1.0 - c.r - c.g - hw, 0.0, 1.0);
	vec2 uv = UV + look_seed.xy;
	vec4 g1 = texture(grain, uv * 1.0);
	vec4 g2 = texture(grain, uv * 0.23 + vec2(0.31, 0.77));
	vec4 g3 = texture(grain, uv * 3.1 + vec2(0.5, 0.1));
	// skin: grey-pale, blotchy, faint bluish veining, darker in creases
	vec3 s = skin.rgb * (0.78 + 0.34 * g2.g);
	s = mix(s, vec3(0.30, 0.29, 0.35) * skin.rgb * 1.6, smoothstep(0.55, 0.85, g2.b) * 0.45);
	s = mix(s, s * vec3(0.78, 0.82, 0.92), smoothstep(0.48, 0.52, g3.a) * 0.25);
	// cloth: woven grain plus large-scale wash-out and grime
	float weave = 0.86 + 0.22 * g1.r;
	float wash = 0.85 + 0.3 * g2.r;
	vec3 c1 = cloth1.rgb * weave * wash;
	vec3 c2 = cloth2.rgb * weave * mix(1.0, wash, 0.6);
	vec3 hr = hair.rgb * (0.7 + 0.6 * g3.r);
	vec3 col = s * sk + c1 * c.r + c2 * c.g + hr * hw;
	// grime and wear (vertex alpha) with noise breakup
	float grime = look_seed.z * smoothstep(0.35, 0.8, g2.a) * (c.r + c.g);
	col *= mix(1.0, 0.55, grime);
	col *= mix(0.12, 1.0, c.a);
	// stains: dried, dark brown-red, blotchy edges (evidential, not gore)
	float st = c.b * look_seed.w * 2.0;
	st = clamp(st * (0.55 + 0.9 * g2.g) - 0.18 * g3.b, 0.0, 1.0);
	st += look_seed.w * 0.5 * smoothstep(0.8, 0.9, g2.b) * (c.r + c.g) * smoothstep(0.35, 0.6, g2.a);
	st = clamp(st, 0.0, 1.0);
	col = mix(col, vec3(0.085, 0.035, 0.028), st * 0.88);
	ALBEDO = col;
	float rough = sk * 0.58 + (c.r + c.g) * 0.93 + hw * 0.75;
	rough = mix(rough, 0.42, st * 0.5);
	ROUGHNESS = clamp(rough - 0.08 * g1.g, 0.25, 1.0);
	SPECULAR = 0.35 + 0.15 * sk;
	NORMAL_MAP = texture(grain_n, uv * mix(1.0, 3.1, sk)).xyz;
	NORMAL_MAP_DEPTH = mix(0.55, 0.25, sk);
	BACKLIGHT = vec3(0.10, 0.05, 0.04) * sk;
}
"""

const TAPE_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 flash_pos = vec3(0.0);
uniform vec3 flash_dir = vec3(0.0, 0.0, -1.0);
uniform float flash_on = 0.0;
uniform float flash_cos = 0.84;      // cone (cos of half angle)
uniform float gain = 9.0;
uniform float retro_power = 22.0;

void fragment() {
	vec4 g = texture(grain, UV * 2.0);
	float dirt = 0.7 + 0.3 * g.r;
	ALBEDO = vec3(0.50, 0.52, 0.52) * dirt;
	ROUGHNESS = 0.45;
	METALLIC = 0.2;
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_l = flash_pos - wp;
	float d = max(length(to_l), 0.05);
	vec3 L = to_l / d;
	vec3 V = normalize(CAMERA_POSITION_WORLD - wp);
	// Retroreflection: light returns toward its source. Strong when the
	// viewer sits next to the light (flashlight held at the camera).
	float retro = pow(max(dot(L, V), 0.0), retro_power);
	float facing = smoothstep(0.0, 0.35, dot(wn, L));
	float cone = smoothstep(flash_cos - 0.05, flash_cos + 0.03, dot(-L, normalize(flash_dir)));
	float e = flash_on * retro * facing * cone * gain * dirt / (1.0 + 0.06 * d * d);
	EMISSION = vec3(0.93, 0.96, 1.0) * (e + 0.015);
}
"""


## Updates the shared retroreflective-tape material (all bodies). Call once
## per frame from the player/flashlight with the light's world position and
## forward direction. With on = false the tape is plain grey fabric.
static func set_flashlight(pos: Vector3, dir: Vector3, on: bool) -> void:
	var m := _tape_material()
	m.set_shader_parameter("flash_pos", pos)
	m.set_shader_parameter("flash_dir", dir.normalized() if dir.length() > 0.001 else Vector3.FORWARD)
	m.set_shader_parameter("flash_on", 1.0 if on else 0.0)


static func _grain_textures() -> void:
	if _grain != null:
		return
	# Tileable value-noise channels: r fine weave, g mid blotch, b large blotch, a threshold-ish.
	var n := 128
	var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
	var h := PackedFloat32Array()
	h.resize(n * n)
	var lat := []
	var cells := [32, 8, 4, 16]
	var rng := RandomNumberGenerator.new()
	rng.seed = 91357
	for ch in 4:
		var c: int = cells[ch]
		var arr := PackedFloat32Array()
		arr.resize(c * c)
		for i in c * c:
			arr[i] = rng.randf()
		lat.append(arr)
	for y in n:
		for x in n:
			var v4 := [0.0, 0.0, 0.0, 0.0]
			for ch in 4:
				var c: int = cells[ch]
				var arr: PackedFloat32Array = lat[ch]
				var fx := float(x) / n * c
				var fy := float(y) / n * c
				var x0 := int(floorf(fx)) % c
				var y0 := int(floorf(fy)) % c
				var x1 := (x0 + 1) % c
				var y1 := (y0 + 1) % c
				var tx := fx - floorf(fx)
				var ty := fy - floorf(fy)
				tx = tx * tx * (3.0 - 2.0 * tx)
				ty = ty * ty * (3.0 - 2.0 * ty)
				var a := lerpf(arr[y0 * c + x0], arr[y0 * c + x1], tx)
				var b := lerpf(arr[y1 * c + x0], arr[y1 * c + x1], tx)
				v4[ch] = lerpf(a, b, ty)
			# weave: add a fine diagonal twill pattern to the red channel
			var tw := 0.5 + 0.5 * sin(float(x + y) * TAU / 4.0)
			var r: float = v4[0] * 0.75 + tw * 0.25
			img.set_pixel(x, y, Color(r, v4[1] * 0.7 + v4[0] * 0.3, v4[2] * 0.75 + v4[1] * 0.25, v4[3]))
			h[y * n + x] = r * 0.6 + float(v4[1]) * 0.4
	img.generate_mipmaps()
	_grain = ImageTexture.create_from_image(img)
	var nimg := Image.create(n, n, true, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := h[y * n + (x + 1) % n] - h[y * n + (x - 1 + n) % n]
			var dy := h[((y + 1) % n) * n + x] - h[((y - 1 + n) % n) * n + x]
			var nv := Vector3(-dx * 2.5, -dy * 2.5, 1.0).normalized()
			nimg.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	nimg.generate_mipmaps()
	_grain_n = ImageTexture.create_from_image(nimg)
	var gimg := Image.create(n, n, true, Image.FORMAT_L8)
	for y in n:
		for x in n:
			var gv := 0.82 + 0.18 * h[y * n + x]
			gimg.set_pixel(x, y, Color(gv, gv, gv))
	gimg.generate_mipmaps()
	_grain_grey = ImageTexture.create_from_image(gimg)


static func _body_material() -> ShaderMaterial:
	if _body_mat == null:
		_grain_textures()
		var sh := Shader.new()
		sh.code = BODY_SHADER
		_body_mat = ShaderMaterial.new()
		_body_mat.shader = sh
		_body_mat.set_shader_parameter("grain", _grain)
		_body_mat.set_shader_parameter("grain_n", _grain_n)
	return _body_mat


static func _tape_material() -> ShaderMaterial:
	if _tape_mat == null:
		_grain_textures()
		var sh := Shader.new()
		sh.code = TAPE_SHADER
		_tape_mat = ShaderMaterial.new()
		_tape_mat.shader = sh
		_tape_mat.set_shader_parameter("grain", _grain)
	return _tape_mat


static func _gear_material() -> StandardMaterial3D:
	if _gear_mat == null:
		_grain_textures()
		_gear_mat = StandardMaterial3D.new()
		_gear_mat.vertex_color_use_as_albedo = true
		_gear_mat.vertex_color_is_srgb = true
		_gear_mat.roughness = 0.55
		_gear_mat.albedo_texture = _grain_grey
		_gear_mat.uv1_scale = Vector3(0.5, 0.5, 1.0)
	return _gear_mat


static func _eye_material() -> StandardMaterial3D:
	if _eye_mat == null:
		_eye_mat = StandardMaterial3D.new()
		_eye_mat.vertex_color_use_as_albedo = true
		_eye_mat.vertex_color_is_srgb = true
		_eye_mat.roughness = 0.08
		_eye_mat.metallic_specular = 0.9
		_eye_mat.clearcoat_enabled = true
		_eye_mat.clearcoat = 0.6
	return _eye_mat


## Bind-pose joint positions (metres, REF_H tall, facing +Z, left = +X).
static func _joints(female: bool, build: float) -> PackedVector3Array:
	var j := PackedVector3Array()
	j.resize(B_COUNT)
	var sw := (0.183 if not female else 0.165) * (0.96 + 0.08 * build)
	var hw := 0.092 if not female else 0.098
	j[B_ROOT] = Vector3.ZERO
	j[B_HIPS] = Vector3(0, HIPS_H, 0)
	j[B_SPINE] = Vector3(0, 1.10, -0.01)
	j[B_CHEST] = Vector3(0, 1.27, -0.01)
	j[B_NECK] = Vector3(0, 1.475, -0.02)
	j[B_HEAD] = Vector3(0, 1.60, 0.0)
	j[B_JAW] = Vector3(0, 1.625, 0.015)
	j[B_BREATH] = Vector3(0, 1.22, 0.08)
	for s in 2:
		var sx := 1.0 if s == 0 else -1.0
		var o := 0 if s == 0 else 4
		j[B_CLAV_L + o] = Vector3(0.025 * sx, 1.42, 0.0)
		j[B_UARM_L + o] = Vector3(sw * sx, 1.435, -0.015)
		j[B_FARM_L + o] = Vector3(sw * sx, 1.14, -0.015)
		j[B_HAND_L + o] = Vector3(sw * sx, 0.885, -0.015)
		var lo := 0 if s == 0 else 3
		j[B_THIGH_L + lo] = Vector3(hw * sx, 0.90, 0.0)
		j[B_SHIN_L + lo] = Vector3(hw * sx, 0.485, 0.0)
		j[B_FOOT_L + lo] = Vector3(hw * sx, ANKLE_H, 0.0)
	return j


# ================================================================== mesh build
class MeshBuild:
	var st: Array[SurfaceTool] = []
	var nv: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])

	func _init() -> void:
		for i in 4:
			var s := SurfaceTool.new()
			s.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.append(s)


const S_BODY := 0
const S_GEAR := 1
const S_TAPE := 2
const S_EYE := 3


## [bone, weight, bone, weight, ...] -> [PackedInt32Array(4), PackedFloat32Array(4)]
static func _wts(pairs: Array) -> Array:
	var acc := {}
	for i in range(0, pairs.size(), 2):
		var b: int = pairs[i]
		var w: float = pairs[i + 1]
		if w <= 0.0001:
			continue
		acc[b] = float(acc.get(b, 0.0)) + w
	var keys: Array = acc.keys()
	keys.sort_custom(func(a: int, b: int) -> bool: return float(acc[a]) > float(acc[b]))
	var bi := PackedInt32Array([0, 0, 0, 0])
	var bw := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var tot := 0.0
	for k in mini(4, keys.size()):
		bi[k] = keys[k]
		bw[k] = acc[keys[k]]
		tot += bw[k]
	if tot <= 0.0:
		bw[0] = 1.0
	else:
		for k in 4:
			bw[k] /= tot
	return [bi, bw]


static func _ss(e0: float, e1: float, x: float) -> float:
	return smoothstep(e0, e1, x) if e0 < e1 else 1.0 - smoothstep(e1, e0, x)


static func _gauss(x: float, w: float) -> float:
	return exp(-(x * x) / (w * w))


static func _wrap_pi(a: float) -> float:
	return wrapf(a, -PI, PI)


## Catmull-Rom resample of key rows (each a PackedFloat32Array of equal size).
static func _resample(keys: Array, sub: int) -> Array:
	var out: Array = []
	var n := keys.size()
	if sub <= 1 or n < 3:
		for k in keys:
			out.append(PackedFloat32Array(k))
		return out
	for i in n - 1:
		var k0 := PackedFloat32Array(keys[maxi(i - 1, 0)])
		var k1 := PackedFloat32Array(keys[i])
		var k2 := PackedFloat32Array(keys[i + 1])
		var k3 := PackedFloat32Array(keys[mini(i + 2, n - 1)])
		for s in sub:
			var t := float(s) / sub
			var r := PackedFloat32Array()
			r.resize(k1.size())
			for f in k1.size():
				var v := 0.5 * ((2.0 * k1[f]) + (-k0[f] + k2[f]) * t + (2.0 * k0[f] - 5.0 * k1[f] + 4.0 * k2[f] - k3[f]) * t * t + (-k0[f] + 3.0 * k1[f] - 3.0 * k2[f] + k3[f]) * t * t * t)
				# radii never overshoot below the smaller neighbour (no pinches)
				if f >= 1 and f <= 3:
					v = clampf(v, minf(k1[f], k2[f]) * 0.9, maxf(k1[f], k2[f]) * 1.08 + 0.002)
				r[f] = v
			out.append(r)
	out.append(PackedFloat32Array(keys[n - 1]))
	return out


## Linear lookup into (resampled) keys by key[0].
static func _key_at(keys: Array, d: float) -> PackedFloat32Array:
	var n := keys.size()
	var asc: bool = float(keys[n - 1][0]) >= float(keys[0][0])
	for i in n - 1:
		var a := PackedFloat32Array(keys[i])
		var b := PackedFloat32Array(keys[i + 1])
		var inside := (d >= a[0] and d <= b[0]) if asc else (d <= a[0] and d >= b[0])
		if inside:
			var t := 0.0 if absf(b[0] - a[0]) < 0.00001 else (d - a[0]) / (b[0] - a[0])
			var r := PackedFloat32Array()
			r.resize(a.size())
			for f in a.size():
				r[f] = lerpf(a[f], b[f], t)
			return r
	return PackedFloat32Array(keys[0] if (d < float(keys[0][0])) == asc else keys[n - 1])


## Emits a (rows x cw) vertex grid. Columns wrap when `wrap` (the last column
## duplicates the first for the UV seam). Normals come from the grid itself
## (smooth, seam-free); their sign is chosen so they point away from `ctr`.
static func _grid(mb: MeshBuild, surf: int, P: PackedVector3Array, rows: int, cw: int, wrap: bool,
		ctr: PackedVector3Array, cols_c: PackedColorArray, uv2: PackedVector2Array,
		bis: PackedInt32Array, bws: PackedFloat32Array, uv_m := 0.25) -> void:
	var uniq := cw - 1 if wrap else cw
	var N := PackedVector3Array()
	N.resize(rows * cw)
	var degen := PackedByteArray()
	degen.resize(rows * cw)
	var sgn := 0.0
	for r in rows:
		var rp := mini(r + 1, rows - 1)
		var rm := maxi(r - 1, 0)
		for k in cw:
			var kk := k % uniq if wrap else k
			var kp := (kk + 1) % uniq if wrap else mini(kk + 1, cw - 1)
			var km := (kk - 1 + uniq) % uniq if wrap else maxi(kk - 1, 0)
			var du := P[r * cw + kp] - P[r * cw + km]
			var dv := P[rp * cw + kk] - P[rm * cw + kk]
			var n := dv.cross(du)
			var i := r * cw + k
			if n.length_squared() < 1e-14 or du.length_squared() < 1e-12:
				degen[i] = 1
				var tng := (ctr[r] - ctr[rm]) if r > 0 else (ctr[0] - ctr[mini(1, rows - 1)])
				N[i] = tng.normalized() if tng.length_squared() > 1e-12 else Vector3.UP
			else:
				N[i] = n.normalized()
				sgn += N[i].dot(P[i] - ctr[r])
	var flip := sgn < 0.0
	for i in rows * cw:
		if degen[i] == 0 and flip:
			N[i] = -N[i]
	# UVs: u around in whole texture tiles, v along in metres / uv_m
	var per := 0.0
	for r in rows:
		var pr := 0.0
		for k in uniq - 1 if not wrap else uniq:
			pr += P[r * cw + (k + 1) % cw].distance_to(P[r * cw + k])
		per = maxf(per, pr)
	var tiles := maxf(1.0, roundf(per / uv_m)) if wrap else per / uv_m
	var vacc := 0.0
	var st := mb.st[surf]
	var base := mb.nv[surf]
	for r in rows:
		if r > 0:
			var dsum := 0.0
			var cnt := 0
			for k in range(0, cw, maxi(1, cw / 4)):
				dsum += P[r * cw + k].distance_to(P[(r - 1) * cw + k])
				cnt += 1
			vacc += dsum / maxf(1.0, cnt)
		for k in cw:
			var i := r * cw + k
			st.set_color(cols_c[i])
			st.set_uv(Vector2(float(k) / maxf(1.0, cw - 1) * tiles, vacc / uv_m))
			st.set_uv2(uv2[i])
			st.set_bones(PackedInt32Array([bis[i * 4], bis[i * 4 + 1], bis[i * 4 + 2], bis[i * 4 + 3]]))
			st.set_weights(PackedFloat32Array([bws[i * 4], bws[i * 4 + 1], bws[i * 4 + 2], bws[i * 4 + 3]]))
			st.set_normal(N[i])
			st.add_vertex(P[i])
	for r in rows - 1:
		for k in cw - 1:
			var a := r * cw + k
			var b := a + 1
			var c := a + cw
			var d := c + 1
			_tri(st, base, P, N, a, b, d)
			_tri(st, base, P, N, a, d, c)
	mb.nv[surf] = base + rows * cw


static func _tri(st: SurfaceTool, base: int, P: PackedVector3Array, N: PackedVector3Array, a: int, b: int, c: int) -> void:
	var fn := (P[b] - P[a]).cross(P[c] - P[a])
	if fn.length_squared() < 1e-16:
		return
	var nn := N[a] + N[b] + N[c]
	# Godot front faces wind clockwise: outward normal = (c-a) x (b-a)
	if fn.dot(nn) > 0.0:
		st.add_index(base + a)
		st.add_index(base + c)
		st.add_index(base + b)
	else:
		st.add_index(base + a)
		st.add_index(base + b)
		st.add_index(base + c)


## A lofted tube. keys rows: [d, rx, rzf, rzb, cx, cz]; d runs along ax_d,
## rx along ax_x, rzf/rzb along +/- ax_z. attr: Callable(p, d, th) -> [Color, Vector2 uv2, pairs Array].
## bump: optional Callable(d, th) -> radial offset in metres.
static func _tube(mb: MeshBuild, surf: int, origin: Vector3, ax_d: Vector3, ax_x: Vector3, ax_z: Vector3,
		keys: Array, cols: int, n_exp: float, attr: Callable, bump := Callable(), xform := Transform3D.IDENTITY) -> void:
	var rows := keys.size()
	var cw := cols + 1
	var P := PackedVector3Array()
	P.resize(rows * cw)
	var C := PackedVector3Array()
	C.resize(rows)
	var CC := PackedColorArray()
	CC.resize(rows * cw)
	var U2 := PackedVector2Array()
	U2.resize(rows * cw)
	var BI := PackedInt32Array()
	BI.resize(rows * cw * 4)
	var BW := PackedFloat32Array()
	BW.resize(rows * cw * 4)
	var ex := 2.0 / n_exp
	for r in rows:
		var K := PackedFloat32Array(keys[r])
		var d := K[0]
		C[r] = xform * (origin + ax_d * d + ax_x * K[4] + ax_z * K[5])
		for k in cw:
			var th := float(k % cols) / cols * TAU
			var c := cos(th)
			var s := sin(th)
			var x := K[1] * signf(c) * pow(absf(c), ex)
			var z := (K[2] if s >= 0.0 else K[3]) * signf(s) * pow(absf(s), ex)
			if bump.is_valid():
				var rv := Vector2(x, z)
				if rv.length_squared() > 1e-10:
					rv += rv.normalized() * float(bump.call(d, th))
					x = rv.x
					z = rv.y
			var lp := origin + ax_d * d + ax_x * (K[4] + x) + ax_z * (K[5] + z)
			var p := xform * lp
			var i := r * cw + k
			P[i] = p
			var at: Array = attr.call(lp, d, th)
			CC[i] = at[0]
			U2[i] = at[1]
			var w: Array = _wts(at[2])
			var wb: PackedInt32Array = w[0]
			var ww: PackedFloat32Array = w[1]
			for q in 4:
				BI[i * 4 + q] = wb[q]
				BW[i * 4 + q] = ww[q]
	_grid(mb, surf, P, rows, cw, true, C, CC, U2, BI, BW)


## Sweeps an elliptical/boxy section along a path. ref orients the section's A axis.
static func _sweep(mb: MeshBuild, surf: int, path: PackedVector3Array, ra: float, rb: float, ref: Vector3,
		cols: int, n_exp: float, col: Color, pairs: Array, xform := Transform3D.IDENTITY, caps := true) -> void:
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var np := path.size()
	var cap_len := minf(ra, rb) * 0.6
	if caps:
		pts.append(path[0] - (path[1] - path[0]).normalized() * cap_len)
		rad.append(0.0)
	for p in path:
		pts.append(p)
		rad.append(1.0)
	if caps:
		pts.append(path[np - 1] + (path[np - 1] - path[np - 2]).normalized() * cap_len)
		rad.append(0.0)
	var rows := pts.size()
	var cw := cols + 1
	var P := PackedVector3Array()
	P.resize(rows * cw)
	var C := PackedVector3Array()
	C.resize(rows)
	var CC := PackedColorArray()
	var U2 := PackedVector2Array()
	var BI := PackedInt32Array()
	var BW := PackedFloat32Array()
	var w: Array = _wts(pairs)
	var ex := 2.0 / n_exp
	for r in rows:
		var a := pts[maxi(r - 1, 0)]
		var b := pts[mini(r + 1, rows - 1)]
		var t := (b - a).normalized()
		var A := (ref - t * ref.dot(t)).normalized()
		var B := t.cross(A)
		C[r] = xform * pts[r]
		for k in cw:
			var th := float(k % cols) / cols * TAU
			var c := cos(th)
			var s := sin(th)
			var x := ra * signf(c) * pow(absf(c), ex) * rad[r]
			var z := rb * signf(s) * pow(absf(s), ex) * rad[r]
			P[r * cw + k] = xform * (pts[r] + A * x + B * z)
			CC.append(col)
			U2.append(Vector2.ZERO)
			BI.append_array(w[0])
			BW.append_array(w[1])
	_grid(mb, surf, P, rows, cw, true, C, CC, U2, BI, BW)


# ------------------------------------------------------------------ body parts
static func _torso_keys(v: Dictionary) -> Array:
	var b: float = v.build
	var fem: bool = v.female
	var raw := [
		[0.80, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.806, 0.07, 0.05, 0.06, 0.0, 0.0],
		[0.83, 0.135, 0.085, 0.10, 0.0, 0.0],
		[0.87, 0.165, 0.098, 0.125, 0.0, 0.0],
		[0.93, 0.172, 0.103, 0.13, 0.0, 0.0],
		[1.00, 0.163, 0.103, 0.112, 0.0, 0.0],
		[1.07, 0.150, 0.104, 0.095, 0.0, 0.0],
		[1.15, 0.153, 0.108, 0.096, 0.0, -0.005],
		[1.23, 0.165, 0.118, 0.102, 0.0, -0.01],
		[1.30, 0.176, 0.124, 0.106, 0.0, -0.01],
		[1.36, 0.181, 0.118, 0.106, 0.0, -0.012],
		[1.40, 0.184, 0.104, 0.10, 0.0, -0.015],
		[1.435, 0.174, 0.088, 0.092, 0.0, -0.017],
		[1.46, 0.148, 0.076, 0.084, 0.0, -0.019],
		[1.48, 0.112, 0.067, 0.074, 0.0, -0.02],
		[1.497, 0.08, 0.061, 0.066, 0.0, -0.02],
		[1.51, 0.066, 0.058, 0.060, 0.0, -0.02],
		[1.52, 0.0, 0.0, 0.0, 0.0, -0.02],
	]
	var out: Array = []
	for row in raw:
		var r := PackedFloat32Array(row)
		var y := r[0]
		var wx := 0.93 + 0.14 * b
		var wz := 0.92 + 0.16 * b
		var belly := _gauss(y - 1.06, 0.09) * 0.03 * b
		if fem:
			# narrower shoulders and waist, wider hips, chest
			wx *= lerpf(1.06, 0.9, smoothstep(0.95, 1.3, y))
			r[2] += _gauss(y - 1.28, 0.05) * 0.022
			wx *= 1.0 - 0.06 * _gauss(y - 1.12, 0.06)
		r[1] *= wx
		r[2] = r[2] * wz + belly
		r[3] *= wz
		out.append(r)
	return _resample(out, 2)


static func _w_torso(p: Vector3) -> Array:
	var y := p.y
	var ax := absf(p.x)
	var sx := 0 if p.x >= 0.0 else 4
	var lx := 0 if p.x >= 0.0 else 3
	var w_sp := _ss(1.02, 1.12, y) * (1.0 - _ss(1.20, 1.29, y))
	var w_ch := _ss(1.20, 1.29, y)
	var w_hp := 1.0 - _ss(1.02, 1.12, y)
	var w_nk := _ss(1.47, 1.52, y) * 0.45
	w_ch *= 1.0 - w_nk
	var pairs: Array = [B_HIPS, w_hp, B_SPINE, w_sp, B_CHEST, w_ch, B_NECK, w_nk]
	var wt := _ss(0.95, 0.82, y) * _ss(0.03, 0.12, ax) * 0.55
	if wt > 0.0:
		pairs.append_array([B_THIGH_L + lx, wt])
	var wc := _ss(1.30, 1.42, y) * _ss(0.10, 0.17, ax) * 0.6
	var wa := _ss(1.33, 1.40, y) * _ss(0.15, 0.185, ax) * (1.0 - _ss(1.44, 1.48, y)) * 0.45
	if wc > 0.0:
		pairs.append_array([B_CLAV_L + sx, wc])
	if wa > 0.0:
		pairs.append_array([B_UARM_L + sx, wa])
	var wb := _ss(0.035, 0.08, p.z) * _gauss(y - 1.22, 0.11) * 0.5
	if wb > 0.0:
		pairs.append_array([B_BREATH, wb])
	return pairs


## Cloth weights for a part: returns Vector2(cloth1, cloth2).
static func _cloth_w(outfit: String, part: String, y: float) -> Vector2:
	match outfit:
		"labcoat":
			if part == "leg":
				return Vector2(1, 0)
			return Vector2(0, 1)
		"tech":
			if part == "leg":
				return Vector2(1, 0)
			if part == "arm":
				return Vector2(0, 1) if y > 1.24 else Vector2.ZERO
			return Vector2(0, 1)
	return Vector2(1, 0)


static func _part_torso(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	var keys := _torso_keys(v)
	var outfit: String = v.outfit
	var attr := func(p: Vector3, d: float, th: float) -> Array:
		var cw := _cloth_w(outfit, "torso", p.y)
		var phi := _wrap_pi(th - PI * 0.5)
		var wear := 1.0
		var stain := 0.0
		if outfit == "coverall" or outfit == "hivis":
			wear -= 0.45 * _gauss(phi, 0.025) * _ss(0.95, 1.0, p.y) * (1.0 - _ss(1.46, 1.5, p.y))   # zip
			for sx in [-1.0, 1.0]:
				var px: float = p.x * sx
				var inr := _ss(0.05, 0.06, px) * (1.0 - _ss(0.13, 0.14, px)) * _ss(1.26, 1.27, p.y) * (1.0 - _ss(1.37, 1.38, p.y))
				var edge := inr * (1.0 - _ss(0.06, 0.07, px) * (1.0 - _ss(0.12, 0.13, px)) * _ss(1.27, 1.28, p.y) * (1.0 - _ss(1.36, 1.37, p.y)))
				wear -= 0.35 * edge * _ss(0.02, 0.06, p.z)
			wear -= 0.25 * _gauss(p.y - 1.0, 0.012)                                          # waist seam
			stain = 0.55 * _gauss(p.x - 0.04, 0.06) * _gauss(p.y - 1.33, 0.07) * _ss(0.0, 0.08, p.z)
			stain += 0.4 * _gauss(p.x + 0.03, 0.03) * _gauss(p.y - 1.2, 0.12) * _ss(0.0, 0.08, p.z)
		elif outfit == "tech":
			wear -= 0.7 * _gauss(p.y - 1.0, 0.014)                                           # belt
			cw = Vector2(1, 0) if p.y < 0.995 else cw
			stain = 0.45 * _gauss(p.x - 0.02, 0.07) * _gauss(p.y - 1.36, 0.08) * _ss(0.0, 0.08, p.z)
		wear -= 0.25 * _gauss(p.y - 0.82, 0.04)                                              # crotch shadow
		wear -= 0.2 * _ss(0.13, 0.18, absf(p.x)) * _gauss(p.y - 1.33, 0.04)                  # armpit
		return [Color(cw.x, cw.y, clampf(stain, 0, 1), clampf(wear, 0, 1)), Vector2.ZERO, _w_torso(p)]
	_tube(mb, S_BODY, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, Vector3.BACK, keys, 30, 2.3, attr)


static func _part_neck(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	var fem: bool = v.female
	var raw := [
		[1.44, 0.0, 0.0, 0.0, 0.0, -0.02],
		[1.445, 0.045, 0.045, 0.05, 0.0, -0.02],
		[1.47, 0.056, 0.054, 0.06, 0.0, -0.02],
		[1.53, 0.053, 0.054, 0.056, 0.0, -0.015],
		[1.58, 0.051, 0.05, 0.054, 0.0, -0.008],
		[1.62, 0.048, 0.045, 0.05, 0.0, 0.0],
		[1.63, 0.0, 0.0, 0.0, 0.0, 0.0],
	]
	var sc := 0.9 if fem else 1.0
	var keys: Array = []
	for row in raw:
		var r := PackedFloat32Array(row)
		r[1] *= sc
		r[2] *= sc
		r[3] *= sc
		keys.append(r)
	var outfit: String = v.outfit
	var attr := func(p: Vector3, d: float, th: float) -> Array:
		var collar := 1.0 - _ss(1.495, 1.51, p.y)
		var cw := Vector2(0, 1) if outfit == "labcoat" else Vector2(1, 0)
		if outfit == "tech":
			cw = Vector2(0, 1)
		cw *= collar
		var phi := _wrap_pi(th - PI * 0.5)
		var stain := 0.35 * _gauss(phi, 0.4) * _gauss(p.y - 1.54, 0.03)
		var w_ch := 1.0 - _ss(1.47, 1.52, p.y)
		var w_hd := _ss(1.57, 1.61, p.y)
		return [Color(cw.x, cw.y, stain, 1.0 - 0.15 * _gauss(phi, 1.0) * _gauss(p.y - 1.56, 0.02)), Vector2.ZERO,
			[B_CHEST, w_ch, B_NECK, maxf(0.0, 1.0 - w_ch - w_hd), B_HEAD, w_hd]]
	var bump := func(d: float, th: float) -> float:
		if fem:
			return 0.0
		var phi := _wrap_pi(th - PI * 0.5)
		return 0.007 * _gauss(phi, 0.3) * _gauss(d - 1.535, 0.012)    # larynx
	_tube(mb, S_BODY, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, Vector3.BACK, _resample(keys, 2), 18, 2.0, attr, bump)


static func _head_bump(d: float, th: float, fem: bool) -> float:
	var y := d
	var phi := _wrap_pi(th - PI * 0.5)
	var ap := absf(phi)
	var b := 0.0
	# nose: ridge from the brow to the tip, then the base
	var nose_h := 0.0
	if y < 1.678 and y > 1.598:
		if y > 1.628:
			nose_h = lerpf(0.026, 0.006, (y - 1.628) / 0.05)
		else:
			nose_h = lerpf(0.0, 0.026, smoothstep(1.600, 1.628, y))
	var nose_w := lerpf(0.17, 0.10, clampf((y - 1.62) / 0.05, 0.0, 1.0))
	b += nose_h * 1.2 * _gauss(phi, nose_w) * (0.85 if fem else 1.0)
	# nostril wings
	b += 0.006 * _gauss(ap - 0.2, 0.08) * _gauss(y - 1.612, 0.008)
	# eye sockets and brow ridge
	b -= 0.017 * _gauss(ap - 0.40, 0.19) * _gauss(y - 1.663, 0.014)
	b += (0.006 if fem else 0.010) * _gauss(ap - 0.36, 0.34) * _gauss(y - 1.684, 0.010)
	# cheekbones and hollow cheeks
	b += 0.006 * _gauss(ap - 0.80, 0.25) * _gauss(y - 1.645, 0.014)
	b -= 0.006 * _gauss(ap - 0.75, 0.3) * _gauss(y - 1.605, 0.016)
	# lips and mouth line, chin
	b += 0.0045 * _gauss(phi, 0.32) * _gauss(y - 1.596, 0.007)
	b -= 0.003 * _gauss(phi, 0.3) * _gauss(y - 1.589, 0.003)
	b += (0.004 if fem else 0.008) * _gauss(phi, 0.33) * _gauss(y - 1.566, 0.011)
	# jaw angle
	b += (0.002 if fem else 0.006) * _gauss(ap - 1.25, 0.25) * _gauss(y - 1.585, 0.014)
	# ears
	b += 0.016 * _gauss(ap - PI * 0.5 - 0.12, 0.13) * _gauss(y - 1.652, 0.024)
	return b


static func _part_head(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	var fem: bool = v.female
	var raw := [
		[1.538, 0.0, 0.0, 0.0, 0.0, 0.03],
		[1.548, 0.035, 0.062, 0.02, 0.0, 0.03],
		[1.562, 0.050, 0.081, 0.035, 0.0, 0.025],
		[1.580, 0.060, 0.089, 0.050, 0.0, 0.02],
		[1.600, 0.066, 0.093, 0.065, 0.0, 0.015],
		[1.620, 0.071, 0.095, 0.085, 0.0, 0.01],
		[1.640, 0.075, 0.095, 0.097, 0.0, 0.01],
		[1.660, 0.078, 0.094, 0.103, 0.0, 0.01],
		[1.680, 0.079, 0.096, 0.105, 0.0, 0.01],
		[1.700, 0.078, 0.094, 0.104, 0.0, 0.008],
		[1.720, 0.075, 0.088, 0.100, 0.0, 0.005],
		[1.740, 0.068, 0.078, 0.090, 0.0, 0.0],
		[1.760, 0.055, 0.062, 0.072, 0.0, 0.0],
		[1.775, 0.038, 0.042, 0.050, 0.0, 0.0],
		[1.786, 0.015, 0.016, 0.020, 0.0, 0.0],
		[1.789, 0.0, 0.0, 0.0, 0.0, 0.0],
	]
	var keys: Array = []
	for row in raw:
		var r := PackedFloat32Array(row)
		if fem:
			r[1] *= 0.95
			r[2] *= 0.95
			r[3] *= 0.96
		keys.append(r)
	var hat: String = v.hat
	var hair_on := true
	var attr := func(p: Vector3, d: float, th: float) -> Array:
		var y := p.y
		var phi := _wrap_pi(th - PI * 0.5)
		var ap := absf(phi)
		# hairline: high at the forehead, lower at the temples, nape at the back
		var line := 1.718
		if ap > 0.55:
			line = lerpf(1.718, 1.675, smoothstep(0.55, 1.25, ap))
		if ap > 1.25:
			line = lerpf(1.675, 1.69, smoothstep(1.25, 1.75, ap))     # above the ear
		if ap > 1.85:
			line = lerpf(1.69, 1.585 if not fem else 1.55, smoothstep(1.85, 2.5, ap))
		var hw := _ss(line - 0.006, line + 0.006, y) if hair_on else 0.0
		# eyebrows
		hw = maxf(hw, 0.9 * _gauss(y - 1.684, 0.004) * _ss(0.12, 0.2, ap) * (1.0 - _ss(0.55, 0.68, ap)))
		hw *= 1.0 - _gauss(ap - PI * 0.5 - 0.12, 0.15) * _gauss(y - 1.652, 0.026)   # keep ears bare
		var wear := 1.0
		wear -= 0.75 * _gauss(ap - 0.40, 0.17) * _gauss(y - 1.663, 0.012)  # sunken, bruised eyes
		wear -= 0.35 * _gauss(ap - 0.16, 0.06) * _gauss(y - 1.607, 0.006)  # nostrils
		wear -= 0.25 * _gauss(ap - 0.42, 0.1) * _gauss(y - 1.6, 0.02)     # nasolabial
		wear -= 0.2 * _gauss(ap - 0.42, 0.25) * _gauss(y - 1.648, 0.01)   # under-eye
		wear -= 0.25 * _gauss(phi, 0.25) * _gauss(y - 1.589, 0.004)       # mouth line
		wear -= 0.55 * _gauss(phi, 0.3) * _gauss(y - 1.590, 0.004)        # mouth
		var stain := 0.95 * _gauss(phi, 0.45) * _gauss(y - 1.592, 0.016)
		stain += 0.75 * _gauss(phi - 0.1, 0.22) * _gauss(y - 1.565, 0.022)
		stain += 0.3 * _gauss(ap - 0.5, 0.2) * _gauss(y - 1.612, 0.01)
		var w_j := _ss(1.612, 1.588, y) * _ss(-0.35, 0.1, sin(th))
		var w_n := _ss(1.585, 1.55, y) * (1.0 - _ss(-0.5, 0.0, sin(th))) * 0.5
		var w_h := maxf(0.0, 1.0 - w_j - w_n)
		return [Color(0, 0, clampf(stain, 0, 1), clampf(wear, 0, 1)), Vector2(hw, 0), [B_HEAD, w_h, B_JAW, w_j, B_NECK, w_n]]
	var bump := func(d: float, th: float) -> float:
		var b := _head_bump(d, th, fem)
		var ap := absf(_wrap_pi(th - PI * 0.5))
		if hat == "none":
			b += 0.005 * _ss(1.70, 1.73, d) + 0.004 * _ss(1.9, 2.4, ap) * _ss(1.6, 1.66, d)
		return b
	var hkeys := _resample(keys, 2)
	_tube(mb, S_BODY, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, Vector3.BACK, hkeys, 32, 2.0, attr, bump)
	# eyes: small glossy milky spheres sunk in the sockets
	var ek := _key_at(hkeys, 1.663)
	for sx in [-1.0, 1.0]:
		var th := PI * 0.5 - float(sx) * 0.40
		var r0 := Vector2(ek[1] * cos(th), ek[2] * sin(th))
		var sb := _head_bump(1.663, th, fem)
		var surf := r0 + r0.normalized() * sb
		var c := Vector3(surf.x, 1.663, surf.y + ek[5] - 0.0115)
		var er := 0.0128
		var rows: Array = []
		for i in 9:
			var a := lerpf(-PI * 0.5, PI * 0.5, float(i) / 8.0)
			rows.append(PackedFloat32Array([er * sin(a), er * cos(a), er * cos(a), er * cos(a), 0.0, 0.0]))
		var eattr := func(p: Vector3, d: float, th2: float) -> Array:
			var k := clampf(d / er, -1.0, 1.0)
			var col := Color(0.6, 0.57, 0.5).lerp(Color(0.66, 0.68, 0.7), _ss(0.7, 0.9, k))
			col = col.darkened(0.25 * _ss(0.2, -0.6, k))
			return [col, Vector2.ZERO, [B_HEAD, 1.0]]
		_tube(mb, S_EYE, c, Vector3.BACK, Vector3.RIGHT, Vector3.UP, rows, 12, 2.0, eattr)
	if fem and hat == "none":
		# tied-back hair: a low bun
		var bun := [
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
			[0.008, 0.024, 0.024, 0.024, 0.0, 0.0],
			[0.03, 0.036, 0.034, 0.034, 0.0, 0.0],
			[0.055, 0.028, 0.028, 0.028, 0.0, 0.0],
			[0.066, 0.0, 0.0, 0.0, 0.0, 0.0],
		]
		var battr := func(p: Vector3, d: float, th: float) -> Array:
			return [Color(0, 0, 0, 0.9), Vector2(1, 0), [B_HEAD, 1.0]]
		_tube(mb, S_BODY, Vector3(0, 1.655, -0.085), Vector3(0, -0.25, -0.97).normalized(), Vector3.RIGHT, Vector3.UP, _resample(bun, 2), 14, 2.0, battr)


static func _arm_keys(v: Dictionary, cloth_upper: bool, cloth_lower: bool) -> Array:
	var raw := [
		[1.478, 0.0, 0.0, 0.0],
		[1.472, 0.03, 0.032, 0.032],
		[1.46, 0.047, 0.05, 0.05],
		[1.435, 0.057, 0.06, 0.06],
		[1.39, 0.056, 0.057, 0.057],
		[1.33, 0.050, 0.053, 0.052],
		[1.25, 0.046, 0.048, 0.048],
		[1.18, 0.042, 0.043, 0.043],
		[1.14, 0.040, 0.041, 0.043],
		[1.10, 0.042, 0.046, 0.042],
		[1.04, 0.040, 0.044, 0.040],
		[0.98, 0.033, 0.037, 0.034],
		[0.93, 0.025, 0.032, 0.030],
	]
	var b: float = v.build
	var fem: bool = v.female
	var out: Array = []
	for row in raw:
		var y: float = row[0]
		var cl := cloth_upper if y > 1.24 else cloth_lower
		var bulk := 0.009 if cl else 0.0
		var m := (0.92 + 0.14 * b) * (0.88 if fem else 1.0)
		var rx: float = row[1] * m + (bulk if row[1] > 0.0 else 0.0)
		var rz1: float = row[2] * m + (bulk if row[2] > 0.0 else 0.0)
		var rz2: float = row[3] * m + (bulk if row[3] > 0.0 else 0.0)
		if cloth_upper and not cloth_lower and absf(y - 1.25) < 0.01:
			rx += 0.004
			rz1 += 0.004
			rz2 += 0.004
		out.append(PackedFloat32Array([1.50 - y, rx, rz1, rz2, 0.0, 0.0]))
	if cloth_lower:
		out.append(PackedFloat32Array([1.50 - 0.912, 0.032, 0.038, 0.036, 0.0, 0.0]))
		out.append(PackedFloat32Array([1.50 - 0.896, 0.033, 0.039, 0.037, 0.0, 0.0]))
		out.append(PackedFloat32Array([1.50 - 0.891, 0.024, 0.03, 0.028, 0.0, 0.0]))
		out.append(PackedFloat32Array([1.50 - 0.889, 0.0, 0.0, 0.0, 0.0, 0.0]))
	else:
		out.append(PackedFloat32Array([1.50 - 0.905, 0.022, 0.029, 0.028, 0.0, 0.0]))
		out.append(PackedFloat32Array([1.50 - 0.896, 0.0, 0.0, 0.0, 0.0, 0.0]))
	if cloth_upper and not cloth_lower:
		# short sleeve hem: insert a step at y 1.24
		var res: Array = []
		for r in out:
			res.append(r)
		return _resample(res, 2)
	return _resample(out, 2)


static func _part_arms(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	var outfit: String = v.outfit
	var cu := _cloth_w(outfit, "arm", 1.3) != Vector2.ZERO
	var cl := _cloth_w(outfit, "arm", 1.0) != Vector2.ZERO
	var keys := _arm_keys(v, cu, cl)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		var sh := j[B_UARM_L + o]
		var attr := func(p: Vector3, d: float, th: float) -> Array:
			var y := p.y
			var cw := _cloth_w(outfit, "arm", y)
			if cw != Vector2.ZERO and not cl and y < 1.255:
				cw = Vector2.ZERO
			var w_c := _ss(1.43, 1.50, y) * 0.55
			var w_f := _ss(1.17, 1.11, y)
			var w_h := _ss(0.93, 0.89, y) * 0.35
			var w_u := maxf(0.0, 1.0 - w_c - w_f)
			w_f = maxf(0.0, w_f - w_h)
			var wear := 1.0 - 0.25 * _gauss(y - 1.14, 0.03) * _ss(-0.2, -0.8, sin(th))   # elbow crease
			wear -= 0.3 * _gauss(y - 0.905, 0.012) * (1.0 if cl else 0.0)                # cuff
			var stain := 0.0
			if cw == Vector2.ZERO:
				stain = 0.45 * _ss(1.0, 0.92, y)
			else:
				stain = 0.35 * _gauss(y - 0.93, 0.04) + 0.2 * _gauss(y - 1.05, 0.05) * _ss(0.0, 0.8, sin(th))
			return [Color(cw.x, cw.y, clampf(stain, 0, 1), clampf(wear, 0, 1)), Vector2.ZERO,
				[B_CLAV_L + o, w_c, B_UARM_L + o, w_u, B_FARM_L + o, w_f, B_HAND_L + o, w_h]]
		_tube(mb, S_BODY, Vector3(sh.x, 1.50, sh.z), Vector3.DOWN, Vector3.RIGHT * sx, Vector3.BACK, keys, 16, 2.0, attr)
		_part_hand(mb, j, v, s)


static func _part_hand(mb: MeshBuild, j: PackedVector3Array, v: Dictionary, s: int) -> void:
	var o := 0 if s == 0 else 4
	var sx := 1.0 if s == 0 else -1.0
	var w := j[B_HAND_L + o]
	var fem: bool = v.female
	var m := 0.92 if fem else 1.0
	var curl := [0.0, 0.0, 0.0, 0.0, 0.0, 0.004, 0.012, 0.022, 0.032, 0.036]
	var raw := [
		[0.0, 0.0, 0.0, 0.0],
		[0.004, 0.015, 0.02, 0.02],
		[0.02, 0.019, 0.026, 0.026],
		[0.045, 0.021, 0.036, 0.034],
		[0.075, 0.020, 0.043, 0.040],
		[0.105, 0.018, 0.045, 0.041],
		[0.12, 0.016, 0.043, 0.038],
		[0.15, 0.014, 0.039, 0.034],
		[0.175, 0.012, 0.034, 0.030],
		[0.195, 0.009, 0.026, 0.024],
		[0.205, 0.0, 0.0, 0.0],
	]
	var keys: Array = []
	for i in raw.size():
		var r: Array = raw[i]
		var c: float = curl[mini(i, curl.size() - 1)]
		keys.append(PackedFloat32Array([float(r[0]) * m, float(r[1]) * m, float(r[2]) * m, float(r[3]) * m, -c * m, 0.003 * c / 0.036]))
	var top_y := w.y + 0.02
	var attr := func(p: Vector3, d: float, th: float) -> Array:
		var stain := 0.35 + 0.5 * _ss(0.09, 0.15, d) + 0.25 * _ss(0.3, -0.6, cos(th))
		var wh := _ss(0.0, 0.03, d)
		return [Color(0, 0, clampf(stain, 0, 1), 1.0 - 0.3 * _ss(0.17, 0.2, d)), Vector2.ZERO, [B_FARM_L + o, 1.0 - wh, B_HAND_L + o, wh]]
	var bump := func(d: float, th: float) -> float:
		return -0.0028 * _ss(0.108, 0.125, d) * absf(cos(th)) * (0.5 + 0.5 * cos(sin(th) * 4.0 * PI))
	# hand axis X points outward (thickness), so palm faces the body
	_tube(mb, S_BODY, Vector3(w.x, top_y, w.z), Vector3.DOWN, Vector3.RIGHT * sx, Vector3.BACK, _resample(keys, 2), 14, 2.2, attr, bump)
	# thumb
	var tk := [
		[0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.004, 0.011, 0.012, 0.012, 0.0, 0.0],
		[0.03, 0.012, 0.013, 0.013, 0.0, 0.0],
		[0.06, 0.010, 0.010, 0.010, 0.0, 0.0],
		[0.074, 0.007, 0.007, 0.007, 0.0, 0.0],
		[0.078, 0.0, 0.0, 0.0, 0.0, 0.0],
	]
	var tdir := Vector3(-sx * 0.3, -0.72, 0.6).normalized()
	var tx := tdir.cross(Vector3.UP).normalized()
	var tz := tx.cross(tdir).normalized()
	var tattr := func(p: Vector3, d: float, th: float) -> Array:
		return [Color(0, 0, 0.75, 1.0), Vector2.ZERO, [B_HAND_L + o, 1.0]]
	var scaled: Array = []
	for r in tk:
		var q := PackedFloat32Array(r)
		for f in 4:
			q[f] *= m
		scaled.append(q)
	_tube(mb, S_BODY, Vector3(w.x - sx * 0.006, w.y - 0.03 * m, w.z + 0.024 * m), tdir, tx, tz, _resample(scaled, 2), 10, 2.0, tattr)


static func _leg_keys(v: Dictionary) -> Array:
	var raw := [
		[0.99, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.98, 0.05, 0.05, 0.05, 0.0, 0.0],
		[0.95, 0.085, 0.085, 0.09, 0.006, 0.0],
		[0.90, 0.092, 0.09, 0.095, 0.008, 0.0],
		[0.82, 0.085, 0.083, 0.088, 0.006, 0.0],
		[0.70, 0.074, 0.072, 0.075, 0.003, 0.0],
		[0.58, 0.062, 0.060, 0.060, 0.0, 0.0],
		[0.50, 0.056, 0.060, 0.052, 0.0, 0.0],
		[0.44, 0.054, 0.052, 0.060, 0.0, 0.0],
		[0.37, 0.055, 0.045, 0.068, 0.0, -0.005],
		[0.28, 0.047, 0.040, 0.055, 0.0, 0.0],
		[0.21, 0.046, 0.046, 0.048, 0.0, 0.0],
		[0.175, 0.052, 0.058, 0.054, 0.0, 0.0],
		[0.16, 0.045, 0.05, 0.048, 0.0, 0.0],
		[0.155, 0.0, 0.0, 0.0, 0.0, 0.0],
	]
	var b: float = v.build
	var fem: bool = v.female
	var out: Array = []
	for row in raw:
		var r := PackedFloat32Array(row)
		var m := (0.93 + 0.13 * b) * (1.04 if fem and r[0] > 0.75 else 1.0)
		for f in [1, 2, 3]:
			if r[f] > 0.0:
				r[f] = r[f] * m + 0.01
		r[0] = 0.99 - r[0]
		out.append(r)
	return _resample(out, 2)


static func _part_legs(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	var keys := _leg_keys(v)
	var outfit: String = v.outfit
	for s in 2:
		var lo := 0 if s == 0 else 3
		var sx := 1.0 if s == 0 else -1.0
		var hp := j[B_THIGH_L + lo]
		var attr := func(p: Vector3, d: float, th: float) -> Array:
			var y := p.y
			var cw := _cloth_w(outfit, "leg", y)
			var w_hp := _ss(0.90, 0.98, y) * 0.5
			var w_sh := _ss(0.53, 0.45, y)
			var w_ft := _ss(0.2, 0.16, y) * 0.3
			var w_th := maxf(0.0, 1.0 - w_hp - w_sh)
			w_sh = maxf(0.0, w_sh - w_ft)
			var front := _ss(0.0, 0.7, sin(th))
			var wear := 1.0 - 0.35 * _gauss(y - 0.49, 0.06) * front - 0.25 * _gauss(y - 0.18, 0.03)
			var stain := 0.35 * _gauss(y - 0.5, 0.05) * front + 0.2 * _gauss(y - 0.2, 0.06)
			return [Color(cw.x, cw.y, clampf(stain, 0, 1), clampf(wear, 0, 1)), Vector2.ZERO,
				[B_HIPS, w_hp, B_THIGH_L + lo, w_th, B_SHIN_L + lo, w_sh, B_FOOT_L + lo, w_ft]]
		_tube(mb, S_BODY, Vector3(hp.x, 0.99, hp.z), Vector3.DOWN, Vector3.RIGHT * sx, Vector3.BACK, keys, 18, 2.0, attr)
		_part_boot(mb, j, v, s)


static func _part_boot(mb: MeshBuild, j: PackedVector3Array, v: Dictionary, s: int) -> void:
	var lo := 0 if s == 0 else 3
	var a := j[B_FOOT_L + lo]
	var shaft := [
		[0.035, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.04, 0.04, 0.045, 0.045, 0.0, 0.0],
		[0.07, 0.05, 0.058, 0.055, 0.0, 0.0],
		[0.13, 0.051, 0.056, 0.052, 0.0, 0.0],
		[0.21, 0.05, 0.053, 0.05, 0.0, 0.0],
		[0.235, 0.052, 0.055, 0.052, 0.0, 0.0],
		[0.242, 0.0, 0.0, 0.0, 0.0, 0.0],
	]
	var sattr := func(p: Vector3, d: float, th: float) -> Array:
		var g := 0.05 + 0.03 * _gauss(p.y - 0.22, 0.012)
		var col := Color(g, g * 0.88, g * 0.75)
		var w_s := _ss(0.12, 0.2, p.y) * 0.8
		return [col, Vector2.ZERO, [B_FOOT_L + lo, 1.0 - w_s, B_SHIN_L + lo, w_s]]
	_tube(mb, S_GEAR, Vector3(a.x, 0.0, a.z - 0.01), Vector3.UP, Vector3.RIGHT, Vector3.BACK, _resample(shaft, 2), 14, 2.2, sattr)
	var foot := [
		[-0.088, 0.0, 0.0, 0.0, 0.0, 0.05],
		[-0.082, 0.03, 0.03, 0.035, 0.0, 0.042],
		[-0.068, 0.044, 0.05, 0.045, 0.0, 0.045],
		[-0.03, 0.05, 0.06, 0.045, 0.0, 0.045],
		[0.02, 0.052, 0.055, 0.040, 0.0, 0.040],
		[0.07, 0.055, 0.040, 0.035, 0.0, 0.035],
		[0.12, 0.054, 0.030, 0.030, 0.0, 0.030],
		[0.165, 0.050, 0.029, 0.028, 0.0, 0.028],
		[0.195, 0.040, 0.027, 0.026, 0.0, 0.026],
		[0.212, 0.020, 0.018, 0.020, 0.0, 0.022],
		[0.217, 0.0, 0.0, 0.0, 0.0, 0.022],
	]
	var fattr := func(p: Vector3, d: float, th: float) -> Array:
		var g := 0.055
		var col := Color(g, g * 0.9, g * 0.8)
		if p.y < 0.022:
			col = Color(0.025, 0.025, 0.025)       # sole
		var scuff := _ss(0.13, 0.2, p.z) * _ss(0.02, 0.04, p.y)
		col = col.lerp(Color(0.16, 0.14, 0.12), scuff * 0.7)
		return [col, Vector2.ZERO, [B_FOOT_L + lo, 1.0]]
	_tube(mb, S_GEAR, Vector3(a.x, 0.0, 0.0), Vector3.BACK, Vector3.RIGHT, Vector3.UP, _resample(foot, 2), 16, 3.0, fattr)


static func _inflate(keys: Array, y0: float, y1: float, add: float, rows: Array) -> Array:
	# rows: explicit y list (ascending); returns key rows inflated by `add`
	var out: Array = []
	for y in rows:
		var k := _key_at(keys, float(y))
		var r := PackedFloat32Array(k)
		r[1] += add
		r[2] += add
		r[3] += add
		out.append(r)
	return out


static func _part_vest(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	var tk := _torso_keys(v)
	var ys: Array = []
	var y := 1.0
	while y < 1.475:
		ys.append(y)
		y += 0.025
	ys.append(1.482)
	var outer := _inflate(tk, 1.0, 1.48, 0.013, ys)
	var keys: Array = []
	# bottom hem: inner lip then the outer surface, top lip turning inward
	var k0 := PackedFloat32Array(outer[0])
	var lip := PackedFloat32Array(k0)
	lip[0] = 1.006
	lip[1] -= 0.011
	lip[2] -= 0.011
	lip[3] -= 0.011
	keys.append(lip)
	for k in outer:
		keys.append(k)
	var kt := PackedFloat32Array(outer[outer.size() - 1])
	var top := PackedFloat32Array(kt)
	top[0] += 0.004
	top[1] -= 0.012
	top[2] -= 0.012
	top[3] -= 0.012
	keys.append(top)
	var attr := func(p: Vector3, d: float, th: float) -> Array:
		var phi := _wrap_pi(th - PI * 0.5)
		var wear := 1.0 - 0.4 * _gauss(phi, 0.03) - 0.25 * _ss(1.02, 1.0, p.y)
		var stain := 0.5 * _gauss(p.x - 0.04, 0.05) * _gauss(p.y - 1.33, 0.06) * _ss(0.0, 0.08, p.z)
		var pq := Vector3(p.x, p.y, p.z)
		return [Color(0, 1, stain, wear), Vector2.ZERO, _w_torso(pq)]
	_tube(mb, S_BODY, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, Vector3.BACK, keys, 30, 2.3, attr)
	# retroreflective tape: two hoops and four braces over the shoulders
	var tape_attr := func(p: Vector3, d: float, th: float) -> Array:
		return [Color(1, 1, 1, 1), Vector2.ZERO, _w_torso(p)]
	for band in [[1.07, 1.103], [1.165, 1.198]]:
		var b0: float = band[0]
		var b1: float = band[1]
		var bk := _inflate(tk, b0, b1, 0.017, [b0, b0 + 0.002, b1 - 0.002, b1])
		var r0 := PackedFloat32Array(bk[0])
		r0[1] -= 0.004
		r0[2] -= 0.004
		r0[3] -= 0.004
		var r3 := PackedFloat32Array(bk[3])
		r3[1] -= 0.004
		r3[2] -= 0.004
		r3[3] -= 0.004
		_tube(mb, S_TAPE, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, Vector3.BACK, [r0, bk[1], bk[2], r3], 30, 2.3, tape_attr)
	for sx in [-1.0, 1.0]:
		for fz in [-1.0, 1.0]:
			_tape_brace(mb, tk, float(sx) * 0.085, float(fz))


static func _tape_brace(mb: MeshBuild, tk: Array, xc: float, fz: float) -> void:
	var cols := 4
	var hw := 0.02
	var P := PackedVector3Array()
	var C := PackedVector3Array()
	var rows := 0
	var y := 1.198
	var n := 2.3
	while y < 1.50:
		var k := _key_at(tk, y)
		var rx := k[1] + 0.017
		var rz := (k[2] if fz > 0.0 else k[3]) + 0.017
		if absf(xc) + hw > rx * 0.985:
			break
		for c in cols + 1:
			var x := xc + lerpf(-hw, hw, float(c) / cols)
			var u := clampf(absf(x) / rx, 0.0, 0.999)
			var z := rz * pow(1.0 - pow(u, n), 1.0 / n) * fz + k[5]
			P.append(Vector3(x, y, z))
		C.append(Vector3(0, y, k[5]))
		rows += 1
		y += 0.02
	if rows < 2:
		return
	var cw := cols + 1
	var CC := PackedColorArray()
	var U2 := PackedVector2Array()
	var BI := PackedInt32Array()
	var BW := PackedFloat32Array()
	for i in rows * cw:
		CC.append(Color(1, 1, 1, 1))
		U2.append(Vector2.ZERO)
		var w: Array = _wts(_w_torso(P[i]))
		BI.append_array(w[0])
		BW.append_array(w[1])
	_grid(mb, S_TAPE, P, rows, cw, false, C, CC, U2, BI, BW)


static func _part_limb_tape(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	# hi-vis trousers: a tape hoop on each shin; sleeves: a hoop on each forearm
	var lk := _leg_keys(v)
	for s in 2:
		var lo := 0 if s == 0 else 3
		var sx := 1.0 if s == 0 else -1.0
		var hp := j[B_THIGH_L + lo]
		var rows: Array = []
		for yy in [0.30, 0.302, 0.334, 0.336]:
			var k := _key_at(lk, 0.99 - float(yy))
			var r := PackedFloat32Array(k)
			var add := 0.004 if (yy == 0.302 or yy == 0.334) else 0.0
			r[1] += add
			r[2] += add
			r[3] += add
			rows.append(r)
		var la := func(p: Vector3, d: float, th: float) -> Array:
			return [Color(1, 1, 1, 1), Vector2.ZERO, [B_SHIN_L + lo, 1.0]]
		_tube(mb, S_TAPE, Vector3(hp.x, 0.99, hp.z), Vector3.DOWN, Vector3.RIGHT * sx, Vector3.BACK, rows, 18, 2.0, la)


static func _part_coat(mb: MeshBuild, j: PackedVector3Array, v: Dictionary) -> void:
	var tk := _torso_keys(v)
	var keys: Array = []
	var hips := _key_at(tk, 0.93)
	# skirt rows (bottom up), flaring slightly
	for yy in [0.53, 0.54, 0.62, 0.72, 0.82, 0.90]:
		var y: float = yy
		var f := clampf((0.93 - y) / 0.4, 0.0, 1.0)
		var r := PackedFloat32Array(hips)
		r[0] = y
		r[1] = hips[1] + 0.02 + 0.03 * f
		r[2] = hips[2] + 0.03 + 0.04 * f
		r[3] = hips[3] + 0.02 + 0.03 * f
		if y == 0.53:
			r[0] = 0.545
			r[1] -= 0.01
			r[2] -= 0.01
			r[3] -= 0.01
		keys.append(r)
	var ys: Array = []
	var y2 := 0.96
	while y2 < 1.49:
		ys.append(y2)
		y2 += 0.03
	ys.append(1.495)
	for k in _inflate(tk, 0.96, 1.5, 0.016, ys):
		keys.append(k)
	# collar
	var top := PackedFloat32Array(keys[keys.size() - 1])
	var c1 := PackedFloat32Array(top)
	c1[0] = 1.53
	c1[1] = 0.072
	c1[2] = 0.07
	c1[3] = 0.075
	var c2 := PackedFloat32Array(c1)
	c2[0] = 1.534
	c2[1] -= 0.012
	c2[2] -= 0.012
	c2[3] -= 0.012
	keys.append(c1)
	keys.append(c2)
	var attr := func(p: Vector3, d: float, th: float) -> Array:
		var phi := _wrap_pi(th - PI * 0.5)
		var ap := absf(phi)
		var y := p.y
		var cw := Vector2(0, 1)
		# V opening shows the dark shirt
		if y > 1.25 and y < 1.52 and ap < (y - 1.25) * 1.5:
			cw = Vector2(1, 0)
		var wear := 1.0 - 0.45 * _gauss(phi, 0.02) * _ss(1.3, 1.25, y)
		for sx in [-1.0, 1.0]:
			wear -= 0.3 * _gauss(p.x * float(sx) - 0.1, 0.045) * _gauss(y - 0.86, 0.004) * _ss(0.0, 0.08, p.z)
		var stain := 0.6 * _gauss(p.x - 0.05, 0.07) * _gauss(y - 1.3, 0.09) * _ss(0.0, 0.08, p.z)
		stain += 0.45 * _gauss(p.x + 0.06, 0.05) * _gauss(y - 0.8, 0.12) * _ss(0.0, 0.08, p.z)
		var pairs: Array
		if y > 0.95:
			pairs = _w_torso(p)
		else:
			var f := _ss(0.95, 0.6, y)
			var side := clampf(p.x / 0.15, -1.0, 1.0)
			var wl := f * 0.75 * (0.5 + 0.5 * side)
			var wr := f * 0.75 * (0.5 - 0.5 * side)
			pairs = [B_HIPS, 1.0 - wl - wr, B_THIGH_L, wl, B_THIGH_R, wr]
		return [Color(cw.x, cw.y, clampf(stain, 0, 1), clampf(wear, 0, 1)), Vector2.ZERO, pairs]
	_tube(mb, S_BODY, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, Vector3.BACK, keys, 32, 2.3, attr)


static func _part_hat(mb: MeshBuild, v: Dictionary) -> void:
	var white: bool = v.hat == "hardhat_white"
	var base := Color(0.82, 0.82, 0.78) if white else Color(0.86, 0.6, 0.04)
	var keys := [
		[0.014, 0.091, 0.106, 0.108, 0.0, 0.0],
		[0.000, 0.104, 0.158, 0.118, 0.0, 0.0],
		[0.006, 0.106, 0.160, 0.120, 0.0, 0.0],
		[0.011, 0.100, 0.124, 0.112, 0.0, 0.0],
		[0.03, 0.098, 0.118, 0.113, 0.0, 0.0],
		[0.06, 0.092, 0.110, 0.106, 0.0, 0.0],
		[0.09, 0.078, 0.092, 0.090, 0.0, 0.0],
		[0.11, 0.058, 0.068, 0.067, 0.0, 0.0],
		[0.125, 0.030, 0.035, 0.035, 0.0, 0.0],
		[0.131, 0.0, 0.0, 0.0, 0.0, 0.0],
	]
	var attr := func(p: Vector3, d: float, th: float) -> Array:
		var c := base
		if d > 0.012 and d < 0.02:
			c = c.darkened(0.15)
		var phi := _wrap_pi(th - PI * 0.5)
		c = c.darkened(0.25 * _gauss(phi - 2.4, 0.5) * _ss(0.02, 0.08, d))     # scuffed, grimy back
		if keys.size() > 0 and d > 0.013 and absf(p.y - 1.704) < 0.0005:
			c = Color(0.1, 0.1, 0.1)
		return [c, Vector2.ZERO, [B_HEAD, 1.0]]
	var bump := func(d: float, th: float) -> float:
		var phi := _wrap_pi(th - PI * 0.5)
		return 0.006 * (_gauss(phi, 0.1) + _gauss(absf(phi) - PI, 0.1)) * _ss(0.02, 0.05, d) * (1.0 - _ss(0.11, 0.128, d))
	var pk: Array = []
	for k in keys:
		pk.append(PackedFloat32Array(k))
	_tube(mb, S_GEAR, Vector3(0, 1.69, 0.012), Vector3.UP, Vector3.RIGHT, Vector3.BACK, pk, 32, 2.0, attr, bump)


static func _part_ear_defenders(mb: MeshBuild, v: Dictionary) -> void:
	var hat: bool = v.hat != "none"
	var cup_col := Color(0.12, 0.12, 0.12)
	var band_col := Color(0.75, 0.6, 0.05)
	for sx in [-1.0, 1.0]:
		var keys := [
			[0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
			[0.002, 0.040, 0.034, 0.034, 0.0, 0.0],
			[0.018, 0.044, 0.038, 0.038, 0.0, 0.0],
			[0.032, 0.041, 0.035, 0.035, 0.0, 0.0],
			[0.038, 0.022, 0.02, 0.02, 0.0, 0.0],
			[0.04, 0.0, 0.0, 0.0, 0.0, 0.0],
		]
		var pk: Array = []
		for k in keys:
			pk.append(PackedFloat32Array(k))
		var attr := func(p: Vector3, d: float, th: float) -> Array:
			var c := cup_col if d > 0.006 else Color(0.03, 0.03, 0.03)
			if d > 0.012 and d < 0.03 and absf(sin(th)) < 0.25:
				c = band_col.darkened(0.2)
			return [c, Vector2.ZERO, [B_HEAD, 1.0]]
		_tube(mb, S_GEAR, Vector3(float(sx) * 0.08, 1.652, -0.004), Vector3(float(sx), 0, 0), Vector3.UP, Vector3.BACK, _resample(pk, 2), 16, 2.0, attr)
	var path := PackedVector3Array()
	var rx := 0.112 if hat else 0.1
	var ry := 0.178 if hat else 0.152
	for i in 15:
		var a := lerpf(-1.42, 1.42, float(i) / 14.0)
		path.append(Vector3(sin(a) * rx, 1.66 + cos(a) * ry, -0.01))
	_sweep(mb, S_GEAR, path, 0.013, 0.005, Vector3.BACK, 8, 4.0, band_col, [B_HEAD, 1.0])


static func _part_visor(mb: MeshBuild, v: Dictionary) -> void:
	var hinge := Vector3(0, 1.705, 0.0)
	var xf := Transform3D(Basis(Vector3.RIGHT, -1.0), hinge) * Transform3D(Basis.IDENTITY, -hinge)
	var path := PackedVector3Array()
	for i in 15:
		var a := lerpf(-1.4, 1.4, float(i) / 14.0)
		path.append(Vector3(sin(a) * 0.118, 1.645, cos(a) * 0.132 + 0.012))
	_sweep(mb, S_GEAR, path, 0.105, 0.0045, Vector3.UP, 10, 6.0, Color(0.035, 0.04, 0.035), [B_HEAD, 1.0], xf)
	# lens window (dark glass), slightly proud of the shell
	var lens := PackedVector3Array()
	for i in 7:
		var a := lerpf(-0.42, 0.42, float(i) / 6.0)
		lens.append(Vector3(sin(a) * 0.123, 1.655, cos(a) * 0.137 + 0.012))
	_sweep(mb, S_GEAR, lens, 0.03, 0.003, Vector3.UP, 8, 6.0, Color(0.01, 0.025, 0.02), [B_HEAD, 1.0], xf)
	# head harness and pivots (no harness band under a hard hat)
	if v.hat == "none":
		var hk := [
			[1.700, 0.080, 0.094, 0.104, 0.0, 0.01],
			[1.704, 0.087, 0.101, 0.111, 0.0, 0.01],
			[1.722, 0.084, 0.097, 0.107, 0.0, 0.006],
			[1.726, 0.075, 0.088, 0.100, 0.0, 0.005],
		]
		var pk: Array = []
		for k in hk:
			pk.append(PackedFloat32Array(k))
		var attr := func(p: Vector3, d: float, th: float) -> Array:
			return [Color(0.06, 0.06, 0.06), Vector2.ZERO, [B_HEAD, 1.0]]
		_tube(mb, S_GEAR, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, Vector3.BACK, pk, 28, 2.0, attr)
	for sx in [-1.0, 1.0]:
		var pv := PackedVector3Array([Vector3(float(sx) * 0.084, 1.705, 0.0), Vector3(float(sx) * 0.096, 1.705, 0.0)])
		_sweep(mb, S_GEAR, pv, 0.016, 0.016, Vector3.UP, 10, 2.0, Color(0.05, 0.05, 0.05), [B_HEAD, 1.0])


static func _part_badge(mb: MeshBuild, v: Dictionary) -> void:
	var tk := _torso_keys(v)
	var k := _key_at(tk, 1.28)
	var front: float = k[2] + k[5] + (0.017 if v.outfit == "labcoat" else 0.004)
	var path := PackedVector3Array([Vector3(0.085, 1.28, front - 0.002), Vector3(0.085, 1.28, front + 0.003)])
	_sweep(mb, S_GEAR, path, 0.028, 0.042, Vector3.RIGHT, 4, 8.0, Color(0.7, 0.7, 0.66), [B_CHEST, 0.6, B_BREATH, 0.4])
	# lanyard strap
	var strap := PackedVector3Array()
	for i in 6:
		var t := float(i) / 5.0
		var yy := lerpf(1.31, 1.47, t)
		var kk := _key_at(tk, yy)
		strap.append(Vector3(lerpf(0.085, 0.05, t), yy, kk[2] + kk[5] + (0.019 if v.outfit == "labcoat" else 0.006)))
	_sweep(mb, S_GEAR, strap, 0.007, 0.0015, Vector3.RIGHT, 4, 6.0, Color(0.05, 0.12, 0.35), [B_CHEST, 1.0])


## Builds (or fetches) the cached mesh/skin for a normalized variant.
static func _get_variant(v: Dictionary) -> Dictionary:
	var key := "%s|%s|%s|%s|%s|%.1f" % [v.outfit, v.hat, v.ear, v.visor, v.female, v.build]
	if _cache.has(key):
		return _cache[key]
	var j := _joints(v.female, v.build)
	var mb := MeshBuild.new()
	_part_torso(mb, j, v)
	_part_neck(mb, j, v)
	_part_head(mb, j, v)
	_part_arms(mb, j, v)
	_part_legs(mb, j, v)
	if v.outfit == "hivis":
		_part_vest(mb, j, v)
		_part_limb_tape(mb, j, v)
	elif v.outfit == "labcoat":
		_part_coat(mb, j, v)
		_part_badge(mb, v)
	elif v.outfit == "tech":
		_part_badge(mb, v)
	if v.hat != "none":
		_part_hat(mb, v)
	if v.ear:
		_part_ear_defenders(mb, v)
	if v.visor:
		_part_visor(mb, v)
	var mesh := ArrayMesh.new()
	var mats: Array[Material] = [_body_material(), _gear_material(), _tape_material(), _eye_material()]
	for s in 4:
		if mb.nv[s] == 0:
			continue
		var st := mb.st[s]
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[s])
	var skin := Skin.new()
	for b in B_COUNT:
		skin.add_bind(b, Transform3D(Basis.IDENTITY, -j[b]))
	var e := {"mesh": mesh, "skin": skin, "joints": j}
	_cache[key] = e
	return e


# ================================================================== instance
var _rig: Node3D
var _skel: Skeleton3D
var _mi: MeshInstance3D
var _j := PackedVector3Array()        # bind joints (skeleton space)
var _rest := PackedVector3Array()     # local rest offsets
var _scale := 1.0
var _l_thigh := 0.415
var _l_shin := 0.405
var _l_uarm := 0.295
var _l_farm := 0.255

# pose buffers: target (t), output (o), snapshot (s)
var _tq: Array[Quaternion] = []
var _tg: Array[Transform3D] = []
var _oq: Array[Quaternion] = []
var _og: Array[Transform3D] = []
var _sq: Array[Quaternion] = []
var _t_root_p := Vector3.ZERO
var _t_hips_p := Vector3.ZERO
var _o_root_p := Vector3.ZERO
var _o_hips_p := Vector3.ZERO
var _s_root_p := Vector3.ZERO
var _s_hips_p := Vector3.ZERO
var _breath_off := 0.0

# keyframes (rise, takedown)
const KF_MAX := 7
var _kf_q: Array = []                 # Array of Array[Quaternion]
var _kf_rp := PackedVector3Array()
var _kf_hp := PackedVector3Array()
var _kf_t := PackedFloat32Array()
var _kf_n := 0

# mode state
var _mode := ""
var _req := ""
var _mode_t := 0.0
var _blend := 1.0
var _blend_dur := 0.3
var _prev_loco := "idle"
var _ground := "stand"                # stand | lie | sit | kneel
var _static := false
var _static_acc := 0.0
var _first := true
var _t := 0.0
var _lod := 0
var _frame := 0
var _frame_off := 0
var _acc_dt := 0.0
var _vel := Vector3.ZERO
var _vel_s := Vector3.ZERO
var _prev_yaw := 0.0
var _yaw_rate := 0.0
var _phase := 0.0
var _amp := 0.0
var _step_flag := [false, false]
var _sty := PackedFloat32Array()
var _arm_sp := PackedVector4Array()   # (x, v) left in xy, right in zw
var _rise_end := 0.0
var _rise_done := false

# persona (seeded)
var _rng := RandomNumberGenerator.new()
var _nf := PackedFloat32Array()
var _np := PackedFloat32Array()
var _limp := 0.0
var _limp_side := 0
var _sh_drop := 0.0
var _tilt := 0.0
var _slump := 0.0
var _jaw_slack := 0.08
var _breath_hz := 0.22
var _lie_kind := 0
var _lie_dir := Vector3(0, 0, -1)
var _sit_var := 0.0
var _kneel_one := false
var _stance := Vector2(0.03, -0.04)   # foot z offsets (L, R)
var _arm_bias := 0.0

# idle head drift and events
var _hd := Vector4.ZERO               # (yaw, yaw_v, pitch, pitch_v)
var _hd_target := Vector2.ZERO
var _hd_omega := 2.0
var _hd_timer := 2.0
var _ev_timer := 6.0

# look
var _look_pt := Vector3.ZERO
var _look_w := 0.0
var _lk := Vector4.ZERO               # yaw x,v ; pitch x,v
var _lk_body := Vector2.ZERO

# impulses: per bone angle and angular velocity
var _imp_a := PackedVector3Array()
var _imp_v := PackedVector3Array()
var _imp_on := false
var _last_imp_dir := Vector3.ZERO
var _last_imp_t := -100.0

# mode-specific
var _feed_t := 0.0
var _feed_len := 1.6
var _feed_side := 1.0
var _bat_t := 0.0
var _bat_len := 1.2
var _bat_kind := 0
var _bat_hit := false
var _lunge_hit := false
var _grab_jerk := Vector4.ZERO
var _grab_timer := 0.5
var _dead_t := 0.0
var _fall_ang := 0.0
var _fall_vel := 0.0
var _fall_axis := Vector3.RIGHT
var _fall_dir := Vector3(0, 0, -1)
var _bounces := 0
var _dead_ground := false
var _tw_t := -1.0
var _tw_bone := B_HAND_L
var _tw_axis := Vector3.RIGHT
var _tw_timer := 8.0
var _corpse := false

# hitboxes
var _hb_bone := PackedInt32Array()
var _hb_off := PackedVector3Array()
var _hb_on := true

# ground probes: bone, local offset (x,y,z), radius in w
var _probe_b := PackedInt32Array()
var _probe_p := PackedVector3Array()
var _probe_r := PackedFloat32Array()


# ================================================================== public API
func setup(variant: Dictionary, seed: int) -> void:
	for c in get_children():
		c.queue_free()
	hitboxes.clear()
	_rng.seed = hash(seed) ^ 0x5eed
	var v := _normalize_variant(variant)
	var e := _get_variant(v)
	_j = e.joints
	_rest.resize(B_COUNT)
	for b in B_COUNT:
		_rest[b] = _j[b] - (_j[BONE_PARENT[b]] if BONE_PARENT[b] >= 0 else Vector3.ZERO)
	_l_thigh = _j[B_THIGH_L].y - _j[B_SHIN_L].y
	_l_shin = _j[B_SHIN_L].y - _j[B_FOOT_L].y
	_l_uarm = _j[B_UARM_L].y - _j[B_FARM_L].y
	_l_farm = _j[B_FARM_L].y - _j[B_HAND_L].y
	_scale = float(v.height) / REF_H
	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * _scale), Vector3.ZERO)
	add_child(_rig)
	_skel = Skeleton3D.new()
	_skel.name = "Skeleton"
	_rig.add_child(_skel)
	for b in B_COUNT:
		_skel.add_bone(BONE_NAMES[b])
	for b in B_COUNT:
		if BONE_PARENT[b] >= 0:
			_skel.set_bone_parent(b, BONE_PARENT[b])
		_skel.set_bone_rest(b, Transform3D(Basis.IDENTITY, _rest[b]))
		_skel.set_bone_pose_position(b, _rest[b])
		_skel.set_bone_pose_rotation(b, Quaternion.IDENTITY)
	_mi = MeshInstance3D.new()
	_mi.name = "Body"
	_mi.mesh = e.mesh
	_mi.skin = e.skin
	_skel.add_child(_mi)
	_mi.skeleton = NodePath("..")
	_mi.custom_aabb = AABB(Vector3(-2.1, -0.3, -2.1), Vector3(4.2, 2.4, 4.2))
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_apply_look_params(v)
	_init_persona(v)
	_init_buffers()
	_init_probes()
	_create_hitboxes()
	_first = true
	_mode = ""
	_req = ""
	_request("idle")
	_update(0.016)


func make_hitboxes(owner_unit: Object) -> void:
	if hitboxes.is_empty():
		_create_hitboxes()
	for a in hitboxes:
		a.set_meta("bot", owner_unit)


func set_hitboxes_enabled(on: bool) -> void:
	_hb_on = on
	for a in hitboxes:
		a.monitorable = on
		a.collision_layer = (1 << 3) if on else 0
		for c in a.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = not on
	if on:
		_update_hitboxes()


func drive(delta: float, velocity: Vector3, mode: String) -> void:
	if _skel == null or not (delta > 0.0) or not is_finite(delta):
		return
	_vel = velocity if SpringMath.is_finite_v3(velocity) else Vector3.ZERO
	_request(mode)
	_acc_dt += delta
	_frame += 1
	var every := 1 if _lod == 0 else (2 if _lod == 1 else 4)
	if (_frame + _frame_off) % every != 0:
		return
	var dt := minf(_acc_dt, 0.25)
	_acc_dt = 0.0
	_update(dt)


func look_at_point(world_pos: Vector3, weight: float) -> void:
	if not SpringMath.is_finite_v3(world_pos):
		return
	_look_pt = world_pos
	_look_w = clampf(weight, 0.0, 1.0)


func impulse(zone: String, dir: Vector3, strength: float) -> void:
	if _rig == null or not SpringMath.is_finite_v3(dir) or not is_finite(strength):
		return
	var ld := _rig_xform().basis.inverse() * dir
	ld.y = 0.0
	if ld.length() < 0.0001:
		ld = Vector3(0, 0, -1)
	ld = ld.normalized()
	_last_imp_dir = ld
	_last_imp_t = _t
	var s := clampf(strength, 0.2, 2.5)
	var av := Vector3(ld.z, _rng.randf_range(-0.4, 0.4), -ld.x)
	match zone:
		"head":
			_kick(B_NECK, av * 5.0 * s)
			_kick(B_HEAD, av * 9.0 * s + Vector3(0, _rng.randf_range(-3, 3), 0))
			_kick(B_JAW, Vector3(4.0 * s, 0, 0))
		"arm_l", "arm_r":
			var o := 0 if zone == "arm_l" else 4
			_kick(B_CLAV_L + o, Vector3(0, -ld.z * 2.0, -ld.x * 3.0) * s)
			_kick(B_UARM_L + o, Vector3(ld.z * 9.0, 0, -ld.x * 6.0) * s)
			_kick(B_CHEST, av * 1.5 * s)
		"leg_l", "leg_r":
			var lo := 0 if zone == "leg_l" else 3
			_kick(B_THIGH_L + lo, Vector3(-ld.z * 4.0 - 2.0, 0, -ld.x * 3.0) * s)
			_kick(B_SHIN_L + lo, Vector3(5.0, 0, 0) * s)
			_kick(B_HIPS, Vector3(0, 0, (3.0 if lo == 0 else -3.0)) * s)
		_:
			_kick(B_HIPS, av * 1.5 * s)
			_kick(B_SPINE, av * 4.0 * s)
			_kick(B_CHEST, av * 5.5 * s)
			_kick(B_NECK, av * 3.0 * s)
			_kick(B_HEAD, av * 2.5 * s)
	if _static:
		_static = false


func head_point() -> Vector3:
	if _rig == null:
		return global_position + Vector3.UP * 1.6
	return _rig_xform() * (_og[B_HEAD] * Vector3(0, 0.085, 0.03))


func chest_point() -> Vector3:
	if _rig == null:
		return global_position + Vector3.UP * 1.3
	return _rig_xform() * (_og[B_CHEST] * Vector3(0, 0.08, 0.04))


func set_lod(level: int) -> void:
	_lod = clampi(level, 0, 2)


func rise_done() -> bool:
	return _rise_done


## Effective mode (after internal transitions such as stagger -> previous locomotion).
func current_mode() -> String:
	return _mode


# ================================================================== setup helpers
func _normalize_variant(variant: Dictionary) -> Dictionary:
	var outfits := ["coverall", "hivis", "labcoat", "tech"]
	var v := {}
	v.outfit = String(variant.get("outfit", outfits[_rng.randi() % 4]))
	if not v.outfit in outfits:
		v.outfit = "coverall"
	v.hat = String(variant.get("hat", "none"))
	if not v.hat in ["none", "hardhat", "hardhat_white"]:
		v.hat = "none"
	v.ear = bool(variant.get("ear_defenders", false))
	v.visor = bool(variant.get("visor", false))
	v.female = bool(variant.get("female", false))
	v.build = roundf(clampf(float(variant.get("build", _rng.randf())), 0.0, 1.0) * 2.0) / 2.0
	var h_def := _rng.randf_range(1.58, 1.72) if v.female else _rng.randf_range(1.68, 1.88)
	v.height = clampf(float(variant.get("height", h_def)), 1.5, 2.0)
	v.tint = clampf(float(variant.get("tint", _rng.randf())), 0.0, 1.0)
	return v


func _apply_look_params(v: Dictionary) -> void:
	var tint: float = v.tint
	var c1 := Color(0.12, 0.15, 0.24)
	var c2 := Color(0.09, 0.11, 0.17)
	match String(v.outfit):
		"coverall":
			var pal := [Color(0.07, 0.09, 0.16), Color(0.13, 0.15, 0.07), Color(0.09, 0.095, 0.1)]
			c1 = pal[mini(2, int(tint * 3.0))]
			c2 = c1.darkened(0.25)
		"hivis":
			c1 = Color(0.07, 0.09, 0.16) if _rng.randf() < 0.6 else Color(0.10, 0.10, 0.10)
			c2 = Color(1.0, 0.42, 0.04) if tint < 0.5 else Color(0.82, 0.92, 0.14)
		"labcoat":
			c1 = Color(0.12, 0.12, 0.13)
			c2 = Color(0.58, 0.57, 0.53)
		"tech":
			c1 = Color(0.13, 0.13, 0.14)
			var pal2 := [Color(0.07, 0.18, 0.2), Color(0.22, 0.07, 0.08), Color(0.17, 0.18, 0.19)]
			c2 = pal2[mini(2, int(tint * 3.0))]
	var tone := _rng.randf()
	# Grey, bloodless, a little green-blue: the dead colour of the infected,
	# dark enough that the flashlight does not turn them into mannequins.
	var sk := Color(0.36, 0.35, 0.29).lerp(Color(0.24, 0.22, 0.19), tone * 0.85)
	var grey := (sk.r + sk.g + sk.b) / 3.0
	sk = sk.lerp(Color(grey * 0.95, grey * 1.02, grey * 0.88), 0.5)
	var hairs := [Color(0.07, 0.06, 0.05), Color(0.22, 0.17, 0.12), Color(0.42, 0.41, 0.40), Color(0.15, 0.12, 0.10)]
	var hc: Color = hairs[_rng.randi() % hairs.size()]
	_mi.set_instance_shader_parameter("cloth1", c1)
	_mi.set_instance_shader_parameter("cloth2", c2)
	_mi.set_instance_shader_parameter("skin", sk)
	_mi.set_instance_shader_parameter("hair", hc)
	_mi.set_instance_shader_parameter("look_seed", Vector4(_rng.randf() * 4.0, _rng.randf() * 4.0, _rng.randf_range(0.55, 0.95), _rng.randf_range(0.4, 0.7)))


func _init_persona(v: Dictionary) -> void:
	_nf.resize(10)
	_np.resize(10)
	for i in 10:
		_nf[i] = _rng.randf_range(0.6, 1.4)
		_np[i] = _rng.randf_range(0.0, TAU)
	_limp = _rng.randf_range(0.15, 0.85) if _rng.randf() < 0.7 else _rng.randf_range(0.0, 0.15)
	_limp_side = _rng.randi() % 2
	_sh_drop = _rng.randf_range(-0.12, 0.12)
	_tilt = _rng.randf_range(-0.22, 0.22)
	_slump = _rng.randf_range(0.0, 1.0)
	_jaw_slack = _rng.randf_range(0.03, 0.16)
	_breath_hz = _rng.randf_range(0.16, 0.26)
	_lie_kind = 0 if _rng.randf() < 0.55 else (1 if _rng.randf() < 0.5 else 2)
	var ang := _rng.randf_range(-0.25, 0.25)
	match _lie_kind:
		0:
			_lie_dir = Vector3(sin(ang), 0, -cos(ang))
		1:
			_lie_dir = Vector3(cos(ang), 0, sin(ang))
		_:
			_lie_dir = Vector3(-cos(ang), 0, sin(ang))
	_sit_var = _rng.randf_range(-1.0, 1.0)
	_kneel_one = _rng.randf() < 0.4
	_stance = Vector2(_rng.randf_range(-0.06, 0.08), _rng.randf_range(-0.08, 0.06))
	_arm_bias = _rng.randf_range(-1.0, 1.0)
	_frame_off = _rng.randi() % 4
	_t = _rng.randf_range(0.0, 100.0)
	_hd_target = Vector2(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.05, 0.18))
	_hd = Vector4(_hd_target.x, 0, _hd_target.y, 0)
	_hd_timer = _rng.randf_range(1.0, 5.0)
	_ev_timer = _rng.randf_range(3.0, 12.0)
	_tw_timer = _rng.randf_range(4.0, 15.0)
	_feed_side = 1.0 if _rng.randf() < 0.5 else -1.0


func _init_buffers() -> void:
	_tq.resize(B_COUNT)
	_tg.resize(B_COUNT)
	_oq.resize(B_COUNT)
	_og.resize(B_COUNT)
	_sq.resize(B_COUNT)
	_imp_a.resize(B_COUNT)
	_imp_v.resize(B_COUNT)
	for i in B_COUNT:
		_tq[i] = Quaternion.IDENTITY
		_oq[i] = Quaternion.IDENTITY
		_sq[i] = Quaternion.IDENTITY
		_tg[i] = Transform3D.IDENTITY
		_og[i] = Transform3D.IDENTITY
		_imp_a[i] = Vector3.ZERO
		_imp_v[i] = Vector3.ZERO
	_kf_q.clear()
	for k in KF_MAX:
		var a: Array[Quaternion] = []
		a.resize(B_COUNT)
		a.fill(Quaternion.IDENTITY)
		_kf_q.append(a)
	_kf_rp.resize(KF_MAX)
	_kf_hp.resize(KF_MAX)
	_kf_t.resize(KF_MAX)
	_sty = PackedFloat32Array(_style_for("idle"))
	_arm_sp.resize(1)
	_arm_sp[0] = Vector4.ZERO
	_fk(_oq, _og, _o_root_p, _o_hips_p)


func _init_probes() -> void:
	var pts := [
		[B_HIPS, Vector3(0, 0.92, -0.12), 0.02], [B_HIPS, Vector3(0.15, 0.93, 0), 0.02], [B_HIPS, Vector3(-0.15, 0.93, 0), 0.02], [B_HIPS, Vector3(0, 0.92, 0.1), 0.02],
		[B_SPINE, Vector3(0, 1.12, -0.095), 0.01], [B_SPINE, Vector3(0, 1.10, 0.11), 0.01], [B_SPINE, Vector3(0.15, 1.12, 0), 0.01], [B_SPINE, Vector3(-0.15, 1.12, 0), 0.01],
		[B_CHEST, Vector3(0.1, 1.36, -0.1), 0.01], [B_CHEST, Vector3(-0.1, 1.36, -0.1), 0.01], [B_CHEST, Vector3(0, 1.30, 0.125), 0.01],
		[B_CHEST, Vector3(0.21, 1.42, 0), 0.02], [B_CHEST, Vector3(-0.21, 1.42, 0), 0.02],
		[B_HEAD, Vector3(0, 1.68, -0.095), 0.0], [B_HEAD, Vector3(0, 1.785, 0.0), 0.0], [B_HEAD, Vector3(0, 1.64, 0.125), 0.0],
		[B_HEAD, Vector3(0.085, 1.67, 0.0), 0.0], [B_HEAD, Vector3(-0.085, 1.67, 0.0), 0.0], [B_HEAD, Vector3(0, 1.56, 0.08), 0.0],
		[B_UARM_L, Vector3(0, -0.15, 0), 0.05], [B_FARM_L, Vector3(0, 0.0, 0), 0.045], [B_FARM_L, Vector3(0, -0.2, 0), 0.04], [B_HAND_L, Vector3(0, -0.12, 0), 0.025],
		[B_UARM_R, Vector3(0, -0.15, 0), 0.05], [B_FARM_R, Vector3(0, 0.0, 0), 0.045], [B_FARM_R, Vector3(0, -0.2, 0), 0.04], [B_HAND_R, Vector3(0, -0.12, 0), 0.025],
		[B_THIGH_L, Vector3(0, -0.2, 0), 0.085], [B_SHIN_L, Vector3(0, 0.0, 0), 0.065], [B_SHIN_L, Vector3(0, -0.2, 0), 0.065],
		[B_THIGH_R, Vector3(0, -0.2, 0), 0.085], [B_SHIN_R, Vector3(0, 0.0, 0), 0.065], [B_SHIN_R, Vector3(0, -0.2, 0), 0.065],
		[B_FOOT_L, Vector3(0, -0.08, -0.07), 0.0], [B_FOOT_L, Vector3(0, -0.07, 0.2), 0.0], [B_FOOT_L, Vector3(0, 0.03, 0.08), 0.0], [B_FOOT_L, Vector3(0, 0.02, -0.08), 0.0],
		[B_FOOT_R, Vector3(0, -0.08, -0.07), 0.0], [B_FOOT_R, Vector3(0, -0.07, 0.2), 0.0], [B_FOOT_R, Vector3(0, 0.03, 0.08), 0.0], [B_FOOT_R, Vector3(0, 0.02, -0.08), 0.0],
	]
	_probe_b.clear()
	_probe_p.clear()
	_probe_r.clear()
	for p in pts:
		var b: int = p[0]
		var off: Vector3 = p[1]
		# absolute bind points (y > 0.5 for trunk/head entries) become bone-local
		if b in [B_HIPS, B_SPINE, B_CHEST, B_HEAD]:
			off = off - _j[b]
		_probe_b.append(b)
		_probe_p.append(off)
		_probe_r.append(float(p[2]))


func _create_hitboxes() -> void:
	if not hitboxes.is_empty():
		return
	var defs := [
		["head", B_HEAD, Vector3(0, 0.07, 0.02), Vector3(0.18, 0.25, 0.23)],
		["torso", B_CHEST, Vector3(0, 0.08, 0.0), Vector3(0.40, 0.36, 0.25)],
		["torso", B_HIPS, Vector3(0, -0.02, 0.0), Vector3(0.36, 0.26, 0.25)],
		["arm_l", B_UARM_L, Vector3(0, -0.14, 0), Vector3(0.11, 0.31, 0.11)],
		["arm_l", B_FARM_L, Vector3(0, -0.17, 0), Vector3(0.09, 0.36, 0.10)],
		["arm_r", B_UARM_R, Vector3(0, -0.14, 0), Vector3(0.11, 0.31, 0.11)],
		["arm_r", B_FARM_R, Vector3(0, -0.17, 0), Vector3(0.09, 0.36, 0.10)],
		["leg_l", B_THIGH_L, Vector3(0, -0.2, 0), Vector3(0.17, 0.43, 0.18)],
		["leg_l", B_SHIN_L, Vector3(0, -0.2, 0.01), Vector3(0.12, 0.44, 0.14)],
		["leg_r", B_THIGH_R, Vector3(0, -0.2, 0), Vector3(0.17, 0.43, 0.18)],
		["leg_r", B_SHIN_R, Vector3(0, -0.2, 0.01), Vector3(0.12, 0.44, 0.14)],
	]
	_hb_bone.clear()
	_hb_off.clear()
	for d in defs:
		var a := Area3D.new()
		a.name = "Hit_%s_%d" % [d[0], hitboxes.size()]
		a.collision_layer = 1 << 3
		a.collision_mask = 0
		a.monitoring = false
		a.monitorable = true
		a.set_meta("bot", self)
		a.set_meta("zone", d[0])
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = d[3]
		cs.shape = bx
		a.add_child(cs)
		_rig.add_child(a)
		hitboxes.append(a)
		_hb_bone.append(d[1])
		_hb_off.append(d[2])
	_update_hitboxes()


func _update_hitboxes() -> void:
	if not _hb_on:
		return
	for i in hitboxes.size():
		var g: Transform3D = _og[_hb_bone[i]]
		hitboxes[i].transform = Transform3D(g.basis, g * _hb_off[i])


# ================================================================== core update
static func _style_for(m: String) -> Array:
	# step_mul, lift, lean, bend, arm_raise, arm_swing, elbow, neck, head_pitch, drag, scan
	match m:
		"shamble":
			return [0.85, 0.06, 0.17, 0.045, 0.04, 0.12, 0.25, 0.40, 0.32, 0.75, 0.0]
		"investigate":
			return [1.0, 0.09, 0.11, 0.03, 0.0, 0.2, 0.2, 0.22, 0.12, 0.3, 0.0]
		"search":
			return [0.9, 0.08, 0.09, 0.035, 0.0, 0.15, 0.22, 0.2, 0.15, 0.4, 1.0]
		"pursue":
			return [1.1, 0.13, 0.40, 0.10, 0.30, 0.32, 0.62, 0.12, 0.0, 0.15, 0.0]
	return [0.8, 0.05, 0.10, 0.035, 0.0, 0.08, 0.22, 0.30, 0.38, 0.6, 0.0]


func _request(mode: String) -> void:
	if mode == _req:
		return
	_req = mode
	var m := mode
	if not (m in LOCO_MODES or m in GROUND_MODES or m in ["orient", "feed", "rise", "batter", "lunge", "grab", "stagger", "scream", "dead", "takedown_victim"]):
		m = "idle"
	if _mode == "dead" and m != "rise":
		return            # the dead stay down (a rise request is honoured)
	if m == "stagger":
		_prev_loco = _mode if _mode in LOCO_MODES else "idle"
	_enter(m)


func _enter(m: String) -> void:
	var was := _mode
	_snapshot()
	_mode = m
	_mode_t = 0.0
	_static = false
	_corpse = m.begins_with("corpse")
	_blend = 0.0
	_blend_dur = 0.35
	_rise_done = false
	if m in LOCO_MODES:
		_ground = "stand"
		_blend_dur = 0.22 if (was in LOCO_MODES or was == "orient" or was == "stagger") else 0.45
	match m:
		"orient":
			_blend_dur = 0.05
		"dormant_lie", "corpse_lie":
			_ground = "lie"
			_blend_dur = 0.7
			_pose_lie(_lie_kind, _lie_dir, 1.0)
		"dormant_sit", "corpse_sit":
			_ground = "sit"
			_blend_dur = 0.7
			_pose_sit(0)
		"feed":
			_ground = "kneel"
			_blend_dur = 0.7
			_feed_t = 0.0
			_feed_len = _rng.randf_range(1.3, 2.1)
		"rise":
			_start_rise()
		"dead":
			_start_dead()
		"takedown_victim":
			_start_takedown()
		"batter":
			_ground = "stand"
			_bat_t = 0.0
			_bat_len = _rng.randf_range(1.0, 1.5)
			_bat_kind = _rng.randi() % 4
			_bat_hit = false
			_blend_dur = 0.3
		"lunge":
			_ground = "stand"
			_lunge_hit = false
			_blend_dur = 0.15
		"grab":
			_ground = "stand"
			_blend_dur = 0.18
		"stagger":
			_blend_dur = 0.08
			var d := _last_imp_dir if _t - _last_imp_t < 0.6 else Vector3(0, 0, -1)
			_kick(B_CHEST, Vector3(d.z * 6.0, _rng.randf_range(-2, 2), -d.x * 5.0))
			_kick(B_HEAD, Vector3(d.z * 8.0, _rng.randf_range(-4, 4), -d.x * 6.0))
		"scream":
			_blend_dur = 0.25
	if _first:
		_blend = 1.0


func _snapshot() -> void:
	for i in B_COUNT:
		_sq[i] = _oq[i]
	_s_root_p = _o_root_p
	_s_hips_p = _o_hips_p


func _update(dt: float) -> void:
	_t += dt
	_mode_t += dt
	if _static:
		_update_static(dt)
		return
	_update_vel(dt)
	var keyed := false
	match _mode:
		"idle", "shamble", "pursue", "investigate", "search", "stagger":
			_pose_loco(dt)
		"orient":
			_pose_orient()
		"feed":
			_pose_feed(dt)
		"dormant_lie", "corpse_lie", "dormant_sit", "corpse_sit":
			pass                   # static target computed on entry
		"rise", "takedown_victim":
			_pose_keyframes()
			keyed = true
		"dead":
			_pose_dead(dt)
			keyed = true
		"batter":
			_pose_batter(dt)
		"lunge":
			_pose_lunge()
		"grab":
			_pose_grab(dt)
		"scream":
			_pose_scream()
	# blend from the snapshot of the previous mode
	if keyed or _blend >= 1.0:
		for i in B_COUNT:
			_oq[i] = _tq[i]
		_o_root_p = _t_root_p
		_o_hips_p = _t_hips_p
	else:
		_blend = minf(1.0, _blend + dt / maxf(_blend_dur, 0.01))
		var w := _blend * _blend * (3.0 - 2.0 * _blend)
		for i in B_COUNT:
			_oq[i] = _sq[i].slerp(_tq[i], w)
		_o_root_p = _s_root_p.lerp(_t_root_p, w)
		_o_hips_p = _s_hips_p.lerp(_t_hips_p, w)
	_apply_look(dt)
	_apply_impulses(dt)
	# breathing (chest surface); dormant bodies breathe faintly, corpses never
	if _corpse or _mode == "dead" or (_mode == "takedown_victim" and _mode_t > 1.0):
		_breath_off = 0.0
	elif _mode in GROUND_MODES:
		_breath_off = 0.0035 * sin(_t * TAU * _breath_hz)
	else:
		var ex := 1.6 if _mode in ["pursue", "lunge", "grab", "batter"] else 1.0
		_breath_off = 0.006 * sin(_t * TAU * _breath_hz * ex)
	_write_pose()
	_fk(_oq, _og, _o_root_p, _o_hips_p)
	_update_hitboxes()
	if _mode in GROUND_MODES and _blend >= 1.0 and not _imp_on:
		_static = true
		_static_acc = 0.0


func _update_static(dt: float) -> void:
	if _corpse:
		return
	_static_acc += dt
	if _static_acc >= 0.1:
		_static_acc = 0.0
		_skel.set_bone_pose_position(B_BREATH, _rest[B_BREATH] + Vector3(0, 0.0015, 0.0035) * sin(_t * TAU * _breath_hz))
	if _mode != "dormant_lie" and _mode != "dormant_sit":
		return
	_tw_timer -= dt
	if _tw_timer <= 0.0 and _tw_t < 0.0:
		_tw_timer = _rng.randf_range(6.0, 15.0)
		_tw_t = 0.0
		var pick := [B_HAND_L, B_HAND_R, B_FOOT_L, B_FOOT_R, B_HAND_L, B_HAND_R]
		_tw_bone = pick[_rng.randi() % pick.size()]
		_tw_axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-1, 1)).normalized()
	if _tw_t >= 0.0:
		_tw_t += dt
		var k := sin(minf(_tw_t / 0.06, 1.0) * PI * 0.5) * exp(-_tw_t * 7.0)
		k += 0.4 * exp(-pow((_tw_t - 0.32) / 0.05, 2.0))      # a second, smaller flick
		_skel.set_bone_pose_rotation(_tw_bone, _oq[_tw_bone] * Quaternion(_tw_axis, k * 0.32))
		if _tw_t > 0.9:
			_tw_t = -1.0
			_skel.set_bone_pose_rotation(_tw_bone, _oq[_tw_bone])


func _rig_xform() -> Transform3D:
	# the rig's world transform, or its local one while not in a tree
	return _rig.global_transform if _rig.is_inside_tree() else transform * _rig.transform


func _update_vel(dt: float) -> void:
	var lv := _rig_xform().basis.inverse() * _vel
	_vel_s = _vel_s.lerp(Vector3(lv.x, 0.0, lv.z), 1.0 - exp(-8.0 * dt))
	var fz := (global_transform.basis.z if is_inside_tree() else transform.basis.z)
	var yaw := atan2(fz.x, fz.z)
	_yaw_rate = lerpf(_yaw_rate, wrapf(yaw - _prev_yaw, -PI, PI) / maxf(dt, 0.0001), 1.0 - exp(-10.0 * dt))
	_prev_yaw = yaw


func _write_pose() -> void:
	for i in B_COUNT:
		_skel.set_bone_pose_rotation(i, _oq[i])
	_skel.set_bone_pose_position(B_ROOT, _o_root_p)
	_skel.set_bone_pose_position(B_HIPS, _rest[B_HIPS] + _o_hips_p)
	_skel.set_bone_pose_position(B_BREATH, _rest[B_BREATH] + Vector3(0, 0.4, 1.0) * _breath_off)


# ------------------------------------------------------------------ helpers
static func _e(x: float, y: float, z: float) -> Quaternion:
	return Quaternion.from_euler(Vector3(x, y, z))


## twist about the bone axis first, then pitch, then roll (outermost)
static func _rzxy(z: float, x: float, y: float) -> Quaternion:
	return Quaternion(Vector3(0, 0, 1), z) * Quaternion(Vector3(1, 0, 0), x) * Quaternion(Vector3(0, 1, 0), y)


func _n(k: int, t: float) -> float:
	return sin(t * _nf[k] + _np[k]) * 0.6 + sin(t * _nf[k] * 2.31 + _np[k] * 1.7) * 0.4


func _clear() -> void:
	for i in B_COUNT:
		_tq[i] = Quaternion.IDENTITY
	_t_root_p = Vector3.ZERO
	_t_hips_p = Vector3.ZERO


func _fk(q: Array[Quaternion], g: Array[Transform3D], root_p: Vector3, hips_p: Vector3) -> void:
	g[B_ROOT] = Transform3D(Basis(q[B_ROOT]), root_p)
	for i in range(1, B_COUNT):
		var pos := _rest[i]
		if i == B_HIPS:
			pos += hips_p
		g[i] = g[BONE_PARENT[i]] * Transform3D(Basis(q[i]), pos)


func _fk_from(i0: int, i1: int) -> void:
	for i in range(i0, i1 + 1):
		_tg[i] = _tg[BONE_PARENT[i]] * Transform3D(Basis(_tq[i]), _rest[i])


static func _aim_basis(from: Vector3, to: Vector3, hint: Vector3) -> Basis:
	var y := (from - to).normalized()
	var z := hint - y * hint.dot(y)
	if z.length_squared() < 1e-8:
		z = Vector3.BACK - y * y.z
		if z.length_squared() < 1e-8:
			z = Vector3.UP - y * y.y
	z = z.normalized()
	return Basis(y.cross(z), y, z)


## Analytic two-bone IK on the target buffers. zsign: +1 legs (knee toward
## pole), -1 arms (elbow tip toward pole).
func _ik2(b1: int, b2: int, b3: int, target: Vector3, pole: Vector3, zsign: float, l1: float, l2: float) -> void:
	var pg: Transform3D = _tg[BONE_PARENT[b1]]
	var a := pg * _rest[b1]
	var d := target - a
	var dl := d.length()
	var dir := d / dl if dl > 0.0001 else Vector3.DOWN
	var dd := clampf(dl, absf(l1 - l2) + 0.02, l1 + l2 - 0.001)
	var ca := (l1 * l1 - l2 * l2 + dd * dd) / (2.0 * dd)
	var h := sqrt(maxf(l1 * l1 - ca * ca, 0.0))
	var pp := pole - dir * pole.dot(dir)
	if pp.length_squared() < 1e-8:
		pp = Vector3.BACK - dir * dir.z
	pp = pp.normalized()
	var bk := a + dir * ca + pp * h
	var c := a + dir * dd
	var g1 := _aim_basis(a, bk, pp * zsign)
	_tq[b1] = (pg.basis.inverse() * g1).get_rotation_quaternion()
	_tg[b1] = Transform3D(g1, a)
	var g2 := _aim_basis(bk, c, pp * zsign)
	_tq[b2] = (g1.inverse() * g2).get_rotation_quaternion()
	_tg[b2] = Transform3D(g2, bk)
	_tg[b3] = Transform3D(_tg[b3].basis, c)


## Points b1 at p1 and b2 at p2 (lengths kept), for kneeling legs.
func _aim2(b1: int, b2: int, b3: int, p1: Vector3, p2: Vector3, hint1: Vector3, hint2: Vector3, l1: float, l2: float) -> void:
	var pg: Transform3D = _tg[BONE_PARENT[b1]]
	var a := pg * _rest[b1]
	var g1 := _aim_basis(a, p1, hint1)
	_tq[b1] = (pg.basis.inverse() * g1).get_rotation_quaternion()
	_tg[b1] = Transform3D(g1, a)
	var bk := a - g1.y * l1
	var g2 := _aim_basis(bk, p2, hint2)
	_tq[b2] = (g1.inverse() * g2).get_rotation_quaternion()
	_tg[b2] = Transform3D(g2, bk)
	_tg[b3] = Transform3D(_tg[b3].basis, bk - g2.y * l2)


func _set_end(b: int, gb: Basis) -> void:
	var pg: Transform3D = _tg[BONE_PARENT[b]]
	_tq[b] = (pg.basis.inverse() * gb).get_rotation_quaternion()
	_tg[b] = Transform3D(gb, pg * _rest[b])


func _leg_ik(i: int, target: Vector3, pitch: float, yaw: float) -> void:
	var lo := 0 if i == 0 else 3
	var sx := 1.0 if i == 0 else -1.0
	if _lod >= 2:
		# cheap planar solve (no 3D IK at the lowest detail level)
		var a := _tg[B_THIGH_L + lo].origin
		var f := target.z - a.z
		var dv := a.y - target.y
		var D := clampf(sqrt(f * f + dv * dv), 0.2, _l_thigh + _l_shin - 0.002)
		var alpha := atan2(f, dv)
		var kappa := PI - acos(clampf((_l_thigh * _l_thigh + _l_shin * _l_shin - D * D) / (2.0 * _l_thigh * _l_shin), -1.0, 1.0))
		var beta := acos(clampf((_l_thigh * _l_thigh + D * D - _l_shin * _l_shin) / (2.0 * _l_thigh * D), -1.0, 1.0))
		_tq[B_THIGH_L + lo] = _e(-(alpha + beta), 0.0, atan2(target.x - a.x, maxf(dv, 0.2)))
		_tq[B_SHIN_L + lo] = _e(kappa, 0.0, 0.0)
		_fk_from(B_THIGH_L + lo, B_SHIN_L + lo)
	else:
		_ik2(B_THIGH_L + lo, B_SHIN_L + lo, B_FOOT_L + lo, target, Vector3(0.12 * sx, 0.0, 1.0), 1.0, _l_thigh, _l_shin)
	_set_end(B_FOOT_L + lo, Basis.from_euler(Vector3(pitch, yaw, 0.0)))


func _arm_ik(s: int, target: Vector3, pole: Vector3, hand: Quaternion) -> void:
	if _lod >= 2:
		return
	var o := 0 if s == 0 else 4
	_ik2(B_UARM_L + o, B_FARM_L + o, B_HAND_L + o, target, pole, -1.0, _l_uarm, _l_farm)
	_tq[B_HAND_L + o] = hand
	_fk_from(B_HAND_L + o, B_HAND_L + o)


func _lowest(g: Array[Transform3D], arms := true) -> float:
	var m := 10.0
	for i in _probe_b.size():
		var b := _probe_b[i]
		if not arms and b >= B_CLAV_L and b <= B_HAND_R:
			continue
		var p: Vector3 = g[b] * _probe_p[i]
		m = minf(m, p.y - _probe_r[i])
	return m


func _ground_fix() -> void:
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_t_root_p.y -= _lowest(_tg)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)


func _kick(b: int, av: Vector3) -> void:
	if _imp_v.size() != B_COUNT:
		return
	_imp_v[b] += av
	_imp_on = true


func _apply_impulses(dt: float) -> void:
	if not _imp_on:
		return
	var k := SpringMath.underdamped_coeffs(IMP_OMEGA, IMP_ZETA, dt)
	var energy := 0.0
	for i in B_COUNT:
		var a := _imp_a[i]
		var v := _imp_v[i]
		if a == Vector3.ZERO and v == Vector3.ZERO:
			continue
		var na := a * k.x + v * k.y
		var nv := a * k.z + v * k.w
		if not SpringMath.is_finite_v3(na) or not SpringMath.is_finite_v3(nv):
			na = Vector3.ZERO
			nv = Vector3.ZERO
		_imp_a[i] = na
		_imp_v[i] = nv
		energy += na.length_squared() + nv.length_squared() * 0.01
		_oq[i] = _oq[i] * Quaternion.from_euler(na.limit_length(1.2))
	if energy < 1e-6:
		_imp_on = false
		for i in B_COUNT:
			_imp_a[i] = Vector3.ZERO
			_imp_v[i] = Vector3.ZERO


func _spring2(x: float, v: float, target: float, omega: float, dt: float) -> Vector2:
	return SpringMath.critical(x, v, target, omega, dt)


func _apply_look(dt: float) -> void:
	var allowed := _ground == "stand" and not _mode in ["dead", "takedown_victim", "rise"]
	var wy := 0.0
	var wp := 0.0
	if allowed and _look_w > 0.001:
		var lp := _rig_xform().affine_inverse() * _look_pt
		var hp := _og[B_NECK].origin + Vector3(0, 0.15, 0.05)
		var d := lp - hp
		var hz := Vector2(d.x, d.z).length()
		wy = clampf(atan2(d.x, d.z), -1.7, 1.7) * _look_w
		wp = clampf(-atan2(d.y, maxf(hz, 0.05)), -0.7, 0.65) * _look_w
	var om := 24.0 if _mode == "orient" else (3.5 if _mode == "search" else 6.0)
	var ry := _spring2(_lk.x, _lk.y, wy, om, dt)
	var rp := _spring2(_lk.z, _lk.w, wp, om, dt)
	_lk = Vector4(ry.x, ry.y, rp.x, rp.y)
	var body_t := 0.0
	if _mode == "orient":
		body_t = wy * 0.45 if _mode_t > 0.3 else 0.0
	else:
		body_t = wy * 0.2
	var rb := _spring2(_lk_body.x, _lk_body.y, body_t, 4.0 if _mode == "orient" else om, dt)
	_lk_body = rb
	if absf(_lk.x) + absf(_lk.z) + absf(_lk_body.x) < 0.0005:
		return
	var rest_y := _lk.x - _lk_body.x
	_oq[B_SPINE] = _oq[B_SPINE] * Quaternion(Vector3.UP, _lk_body.x * 0.4)
	_oq[B_CHEST] = _oq[B_CHEST] * Quaternion(Vector3.UP, _lk_body.x * 0.6)
	_oq[B_NECK] = _oq[B_NECK] * Quaternion(Vector3.UP, rest_y * 0.4) * Quaternion(Vector3.RIGHT, _lk.z * 0.4)
	_oq[B_HEAD] = _oq[B_HEAD] * Quaternion(Vector3.UP, rest_y * 0.6) * Quaternion(Vector3.RIGHT, _lk.z * 0.6)


# ================================================================== poses
func _breath_v() -> float:
	return sin(_t * TAU * _breath_hz * (1.0 + 0.8 * clampf(Vector2(_vel_s.x, _vel_s.z).length() / 3.0, 0.0, 1.0)))


func _head_drift(dt: float, idle_k: float) -> void:
	if _sty[10] > 0.5 and _look_w < 0.5:
		# search: scan left and right, holding at the ends
		var s := sin(_t * 0.62 + _np[3])
		_hd_target = Vector2(clampf(s * 1.8, -1.0, 1.0) * 0.85, 0.05)
		_hd_omega = 3.2
	elif idle_k > 0.5:
		_hd_timer -= dt
		if _hd_timer <= 0.0:
			_hd_timer = _rng.randf_range(3.0, 7.0)
			_hd_target = Vector2(clampf(_hd_target.x + _rng.randf_range(-0.18, 0.18), -0.5, 0.5), clampf(_hd_target.y + _rng.randf_range(-0.08, 0.08), -0.1, 0.22))
		_ev_timer -= dt
		if _ev_timer <= 0.0:
			# long stillness, then something small and sudden
			_ev_timer = _rng.randf_range(5.0, 14.0)
			var r := _rng.randf()
			if r < 0.5:
				_hd_target = Vector2(_rng.randf_range(-0.75, 0.75), _rng.randf_range(-0.1, 0.3))
				_hd_omega = 18.0
			elif r < 0.75:
				var o := 0 if _rng.randf() < 0.5 else 4
				_kick(B_CLAV_L + o, Vector3(0, _rng.randf_range(-2, 2), (5.0 if o == 0 else -5.0)))
				_kick(B_HEAD, Vector3(_rng.randf_range(-2, 2), _rng.randf_range(-3, 3), 0))
			else:
				_kick(B_CHEST, Vector3(_rng.randf_range(-3, 3), _rng.randf_range(-4, 4), _rng.randf_range(-2, 2)))
				_kick(B_NECK, Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3)))
	else:
		_hd_target = Vector2.ZERO
		_hd_omega = 3.0
	_hd_omega = move_toward(_hd_omega, 1.6, dt * 10.0)
	var ry := _spring2(_hd.x, _hd.y, _hd_target.x, _hd_omega, dt)
	var rp := _spring2(_hd.z, _hd.w, _hd_target.y, _hd_omega, dt)
	_hd = Vector4(ry.x, ry.y, rp.x, rp.y)


func _pose_loco(dt: float) -> void:
	var style_mode := _mode if _mode != "stagger" else _prev_loco
	var tgt := _style_for(style_mode)
	var kk := 1.0 - exp(-4.0 * dt)
	for i in _sty.size():
		_sty[i] = lerpf(_sty[i], float(tgt[i]), kk)
	var spd := Vector2(_vel_s.x, _vel_s.z).length()
	var hv := Vector2(_vel.x, _vel.z).length() / _scale
	var dist := hv * dt
	var turning := absf(_yaw_rate) > 0.8 and spd < 0.3
	_amp = move_toward(_amp, 1.0 if (spd > 0.1 or turning) else 0.0, dt * 2.5)
	var step := clampf((0.30 + 0.34 * spd) * _sty[0], 0.22, 0.95)
	if turning:
		_phase += absf(_yaw_rate) * dt * 1.4
	else:
		_phase += dist / (2.0 * step) * TAU
	_phase = fposmod(_phase, TAU)
	var dir2 := Vector2(_vel_s.x, _vel_s.z)
	var dir := dir2.normalized() if dir2.length() > 0.05 else Vector2(0, 1)
	var run := clampf((spd - 1.6) / 1.4, 0.0, 1.0)
	var duty := lerpf(0.56, 0.40, run)
	var sl := 2.0 * step * duty
	var st_end := TAU * duty
	var idle_k := 1.0 - _amp
	_head_drift(dt, idle_k if style_mode == "idle" else 0.0)
	var ws := _n(0, _t * 0.33)
	ws = signf(ws) * pow(absf(ws), 0.6) * 0.9 * idle_k
	var br := _breath_v()
	_clear()
	var bend := _sty[3] + 0.015 * idle_k
	var bob := -0.02 * _amp * cos(2.0 * _phase) * (1.0 + run)
	var limp_ph := _phase + (0.0 if _limp_side == 0 else PI)
	var dip := -0.04 * _limp * _amp * maxf(0.0, sin(limp_ph))
	var sway := sin(_phase) * 0.028 * _amp * (1.0 + _limp * 0.8)
	var lurch := 0.07 * _limp * _amp * sin(limp_ph) * (1.0 if _limp_side == 0 else -1.0)
	_t_hips_p = Vector3(sway + ws * 0.03, -bend + bob + dip, 0.0)
	_tq[B_HIPS] = _e(0.04 + _sty[2] * 0.25, -0.08 * cos(_phase) * _amp, 0.045 * sin(_phase) * _amp - ws * 0.045 + dip * 1.2)
	var lean := _sty[2]
	_tq[B_SPINE] = _e(lean * 0.4 + 0.05 * _slump + br * 0.012, 0.05 * cos(_phase) * _amp, ws * 0.03 - sway * 0.6)
	_tq[B_CHEST] = _e(lean * 0.4 + 0.1 + 0.07 * _slump - br * 0.02, 0.04 * cos(_phase) * _amp + 0.03 * _n(2, _t * 0.15) * idle_k, _sh_drop * 0.25 + lurch + ws * 0.02)
	_tq[B_NECK] = _e(_sty[7] + 0.08 * _slump, _hd.x * 0.4, 0.0)
	# head pitch: the style value is the face's world pitch; the neck cranes
	# forward and the head compensates for the parent chain (a craned, low head
	# whose face still reads, not a bowed skull)
	var chain := 0.04 + _sty[2] * 0.25 + lean * 0.8 + 0.12 * _slump + 0.1 + _sty[7] + 0.08 * _slump
	var hp := _sty[8] + _hd.z - chain + 0.035 * sin(2.0 * _phase - 0.7) * _amp
	_tq[B_HEAD] = _e(hp, _hd.x * 0.6, _tilt + 0.03 * sin(_phase) * _amp)
	_tq[B_JAW] = _e(_jaw_slack + run * 0.15 + 0.02 * br, 0.0, 0.0)
	# arms: passive pendulums lagging the stride
	var A := _sty[5] * _amp
	var asp := _arm_sp[0]
	var rl := _spring2(asp.x, asp.y, A * cos(_phase), 7.0, dt)
	var rr := _spring2(asp.z, asp.w, -A * cos(_phase), 7.0, dt)
	_arm_sp[0] = Vector4(rl.x, rl.y, rr.x, rr.y)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		var sw := rl.x if s == 0 else rr.x
		var bias := _arm_bias * sx * 0.06
		var fwd_sh := 0.10 + 0.06 * _slump
		_tq[B_CLAV_L + o] = _e(0.0, -sx * fwd_sh, -sx * 0.04 - _sh_drop)
		var idle_sw := 0.03 * _n(4 + s, _t * 0.4) * idle_k
		_tq[B_UARM_L + o] = _e(-_sty[4] + sw + 0.06 + bias + idle_sw, -sx * 0.25, sx * (0.09 + 0.05 * run))
		_tq[B_FARM_L + o] = _e(-_sty[6] - 0.12 * sin(2.0 * _phase + s) * run - absf(bias), sx * 0.35, 0.0)
		_tq[B_HAND_L + o] = _e(-0.12, 0.0, -sx * 0.25)
	if _mode == "stagger":
		_stagger_overlay()
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	# legs: distance-driven gait with planted stance feet
	for i in 2:
		var sx := 1.0 if i == 0 else -1.0
		var ph := fposmod(_phase + (0.0 if i == 0 else PI), TAU)
		var lame := i == _limp_side
		if lame:
			ph = fposmod(ph + 0.3 * _limp * sin(ph), TAU)
		var x := 0.0
		var lift := 0.0
		var pitch := 0.0
		var drag := _sty[9] * (1.0 if lame else 0.35)
		if ph < st_end:
			var u := ph / st_end
			x = lerpf(sl * 0.5, -sl * 0.5, u)
			pitch = 0.32 * smoothstep(0.65, 1.0, u) - 0.18 * (1.0 - smoothstep(0.0, 0.15, u)) * (1.0 - drag)
		else:
			var u := (ph - st_end) / (TAU - st_end)
			var ue := u * u * (3.0 - 2.0 * u)
			if lame:
				ue = pow(ue, 1.3)
			x = lerpf(-sl * 0.5, sl * 0.5, ue)
			lift = sin(u * PI) * _sty[1] * (1.0 - 0.8 * drag)
			pitch = lerpf(0.42, -0.12, u) * (1.0 - drag) + 0.3 * drag * sin(u * PI)
		if turning:
			x = 0.0
		x *= _amp
		lift *= _amp
		pitch *= _amp
		var ay := ANKLE_H + lift + (sin(pitch) * 0.13 if pitch > 0.0 else sin(-pitch) * 0.07)
		var zoff := (_stance.x if i == 0 else _stance.y) * idle_k
		var target := Vector3(sx * (0.105 + 0.02 * _sty[9]) + x * dir.x, ay, x * dir.y + zoff)
		_leg_ik(i, target, pitch, sx * 0.09)
		var contact := ph < 0.3
		if contact and not _step_flag[i] and _amp > 0.3:
			footstep.emit(i, clampf(0.35 + spd * 0.22, 0.0, 1.0))
		_step_flag[i] = contact
	if _mode == "stagger" and _mode_t >= 0.8:
		_enter(_prev_loco)


func _stagger_overlay() -> void:
	var u := _mode_t / 0.8
	var env := (1.0 - smoothstep(0.35, 1.0, u)) * smoothstep(0.0, 0.08, u)
	var d := _last_imp_dir if _t - _last_imp_t < 1.0 else Vector3(0, 0, -1)
	_tq[B_SPINE] = _tq[B_SPINE] * _e(d.z * 0.25 * env, 0.0, -d.x * 0.2 * env)
	_tq[B_CHEST] = _tq[B_CHEST] * _e(d.z * 0.3 * env, sin(_t * 9.0) * 0.15 * env, -d.x * 0.2 * env)
	_tq[B_HEAD] = _tq[B_HEAD] * _e(-0.25 * env, sin(_t * 11.0) * 0.2 * env, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_UARM_L + o] = _tq[B_UARM_L + o] * _e((-0.7 + sin(_t * 13.0 + s * 2.0) * 0.8) * env, 0.0, sx * (0.6 + 0.4 * sin(_t * 9.0 + s)) * env)
		_tq[B_FARM_L + o] = _tq[B_FARM_L + o] * _e(-0.6 * env, 0.0, 0.0)


func _pose_orient() -> void:
	# freeze: keep the pose the body was in; look springs (snap) do the rest
	for i in B_COUNT:
		_tq[i] = _sq[i]
	_t_root_p = _s_root_p
	_t_hips_p = _s_hips_p


# ------------------------------------------------------------------ ground poses
func _pose_lie(kind: int, dir: Vector3, center_k: float) -> void:
	_clear()
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var axis := Vector3.UP.cross(d).normalized()
	var q := Quaternion(axis, PI * 0.5)
	var v := _sit_var
	var sg := 1.0 if v >= 0.0 else -1.0
	match kind:
		0:   # on the back
			_tq[B_HIPS] = _e(0.0, 0.0, 0.05 * v)
			_tq[B_SPINE] = _e(-0.03, 0.0, 0.04 * v)
			_tq[B_CHEST] = _e(0.02, 0.05 * v, 0.0)
			_tq[B_NECK] = _e(-0.1, 0.3 * sg, 0.0)
			_tq[B_HEAD] = _e(-0.1, 0.75 * sg, 0.12 * sg)
			_tq[B_JAW] = _e(0.2, 0.0, 0.0)
			_tq[B_CLAV_L] = _e(0.0, 0.1, 0.12)
			_tq[B_CLAV_R] = _e(0.0, -0.1, -0.05)
			_tq[B_UARM_L] = _rzxy(0.55 + 0.3 * v, 0.18, 1.3)
			_tq[B_FARM_L] = _e(-0.45 - 0.3 * v, 0.0, 0.0)
			_tq[B_HAND_L] = _e(-0.35, 0.0, -0.3)
			_tq[B_UARM_R] = _rzxy(-0.22 + 0.12 * v, 0.14, -0.4)
			_tq[B_FARM_R] = _e(-0.25, 0.0, 0.0)
			_tq[B_HAND_R] = _e(-0.25, 0.0, 0.3)
			_tq[B_THIGH_L] = _rzxy(0.16, -0.04, 0.85)
			_tq[B_SHIN_L] = _e(0.1, 0.0, 0.0)
			_tq[B_FOOT_L] = _e(0.6, 0.2, 0.25)
			var kb := 0.5 + 0.5 * v
			_tq[B_THIGH_R] = _rzxy(-0.32, -0.4 * kb, -1.1)
			_tq[B_SHIN_R] = _e(0.15 + 0.7 * kb, 0.0, 0.0)
			_tq[B_FOOT_R] = _e(0.55, -0.2, -0.25)
		1:   # face down
			q = q * Quaternion(Vector3.UP, 0.0)
			_tq[B_NECK] = _e(-0.2, 0.45 * sg, 0.0)
			_tq[B_HEAD] = _e(-0.15, 0.9 * sg, 0.12 * sg)
			_tq[B_JAW] = _e(0.15, 0.0, 0.0)
			var up := 0 if sg > 0.0 else 4
			var dn := 4 - up
			var usx := 1.0 if up == 0 else -1.0
			_tq[B_UARM_L + up] = _rzxy(usx * 2.1, -0.1, usx * 1.4)
			_tq[B_FARM_L + up] = _e(-0.9, 0.0, 0.0)
			_tq[B_UARM_L + dn] = _rzxy(-usx * 0.15, 0.05, -usx * 1.2)
			_tq[B_FARM_L + dn] = _e(-0.15, 0.0, 0.0)
			_tq[B_HAND_L + dn] = _e(0.0, 0.0, 0.0)
			var fl := 0 if v > 0.0 else 3
			var fx := 3 - fl
			var fsx := 1.0 if fl == 0 else -1.0
			_tq[B_THIGH_L + fl] = _rzxy(fsx * 0.45, 0.0, fsx * 1.35)
			_tq[B_SHIN_L + fl] = _e(0.95, 0.0, 0.0)
			_tq[B_FOOT_L + fl] = _e(0.6, 0.0, 0.0)
			_tq[B_THIGH_L + fx] = _e(0.0, 0.0, -fsx * 0.08)
			_tq[B_SHIN_L + fx] = _e(0.12, 0.0, 0.0)
			_tq[B_FOOT_L + fx] = _e(1.25, 0.0, 0.0)
		_:   # on a side, rolled a little toward the front
			var left_down := d.x > 0.0
			q = q * Quaternion(Vector3.UP, 0.45 if left_down else -0.45)
			var lo_a := 0 if left_down else 4
			var hi_a := 4 - lo_a
			var lo_l := 0 if left_down else 3
			var hi_l := 3 - lo_l
			var ds := 1.0 if left_down else -1.0
			_tq[B_SPINE] = _e(0.15, 0.0, 0.0)
			_tq[B_CHEST] = _e(0.12, 0.0, 0.0)
			_tq[B_NECK] = _e(0.2, 0.0, -0.25 * ds)
			_tq[B_HEAD] = _e(0.15, 0.1 * ds, -0.2 * ds)
			_tq[B_JAW] = _e(0.15, 0.0, 0.0)
			_tq[B_UARM_L + lo_a] = _e(-1.25, 0.0, 0.0)
			_tq[B_FARM_L + lo_a] = _e(-0.7, 0.0, 0.0)
			_tq[B_UARM_L + hi_a] = _e(-0.55, 0.0, -ds * 0.1)
			_tq[B_FARM_L + hi_a] = _e(-0.55, 0.0, 0.0)
			_tq[B_HAND_L + hi_a] = _e(-0.3, 0.0, 0.0)
			_tq[B_THIGH_L + hi_l] = _e(-1.0 - 0.2 * v, 0.0, -ds * 0.1)
			_tq[B_SHIN_L + hi_l] = _e(1.2, 0.0, 0.0)
			_tq[B_THIGH_L + lo_l] = _e(-0.35, 0.0, 0.0)
			_tq[B_SHIN_L + lo_l] = _e(0.55, 0.0, 0.0)
			_tq[B_FOOT_L] = _e(0.5, 0.0, 0.0)
			_tq[B_FOOT_R] = _e(0.5, 0.0, 0.0)
	_tq[B_ROOT] = q
	_lie_cur = kind
	_t_root_p = -d * 0.97 * center_k
	_ground_fix()


## Slumped sitting against a wall behind the back (rig -Z, i.e. unit +Z).
## variant 0: slumped (dormant/corpse); 1: sitting up propped on an arm;
## 2: leaning forward onto both hands (about to get up).
func _pose_sit(variant: int) -> void:
	_clear()
	var v := _sit_var
	var sg := 1.0 if v >= 0.0 else -1.0
	_t_hips_p = Vector3(0.0, -0.83, 0.12)
	match variant:
		0:
			_tq[B_HIPS] = _e(-0.5, 0.05 * v, 0.04 * sg)
			_tq[B_SPINE] = _e(0.14, 0.0, 0.04 * sg)
			_tq[B_CHEST] = _e(0.24, 0.06 * v, 0.07 * sg)
			_tq[B_NECK] = _e(0.6, 0.12 * sg, 0.1 * sg)
			_tq[B_HEAD] = _e(0.45, 0.2 * sg, 0.32 * sg)
			_tq[B_JAW] = _e(0.18, 0.0, 0.0)
		1:
			_tq[B_HIPS] = _e(-0.15, 0.0, 0.0)
			_tq[B_SPINE] = _e(0.25, 0.0, 0.0)
			_tq[B_CHEST] = _e(0.25, 0.0, 0.0)
			_tq[B_NECK] = _e(0.6, 0.0, 0.0)
			_tq[B_HEAD] = _e(0.4, 0.0, 0.15 * sg)
		_:
			_tq[B_HIPS] = _e(0.25, 0.0, 0.0)
			_tq[B_SPINE] = _e(0.45, 0.0, 0.0)
			_tq[B_CHEST] = _e(0.35, 0.0, 0.0)
			_tq[B_NECK] = _e(0.5, 0.0, 0.0)
			_tq[B_HEAD] = _e(0.5, 0.0, 0.1 * sg)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, -sx * 0.12, -sx * 0.08 - _sh_drop)
		_tq[B_UARM_L + o] = _e(-0.2 - 0.15 * sx * v, -sx * 0.4, sx * 0.14)
		_tq[B_FARM_L + o] = _e(-0.45 + 0.2 * sx * v, sx * 0.4, 0.0)
		_tq[B_HAND_L + o] = _e(-0.2, 0.0, -sx * 0.35)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	match variant:
		0:
			var bent := 0 if v > 0.3 else (1 if v < -0.3 else -1)
			for i in 2:
				var sx := 1.0 if i == 0 else -1.0
				if i == bent:
					_leg_ik(i, Vector3(sx * 0.15, ANKLE_H, 0.5), 0.0, sx * 0.25)
					_ik2(B_THIGH_L + i * 3, B_SHIN_L + i * 3, B_FOOT_L + i * 3, Vector3(sx * 0.15, ANKLE_H, 0.5), Vector3(sx * 0.6, 1.0, 0.3), 1.0, _l_thigh, _l_shin)
					_set_end(B_FOOT_L + i * 3, Basis.from_euler(Vector3(0.0, sx * 0.25, 0.0)))
				else:
					_ik2(B_THIGH_L + i * 3, B_SHIN_L + i * 3, B_FOOT_L + i * 3, Vector3(sx * (0.2 + 0.03 * i), 0.07, 0.86 + 0.04 * v), Vector3(sx * 0.4, 1.0, 0.0), 1.0, _l_thigh, _l_shin)
					_set_end(B_FOOT_L + i * 3, Basis.from_euler(Vector3(-0.75, sx * 0.55, sx * 0.25)))
		1:
			for i in 2:
				var sx := 1.0 if i == 0 else -1.0
				_ik2(B_THIGH_L + i * 3, B_SHIN_L + i * 3, B_FOOT_L + i * 3, Vector3(sx * 0.16, ANKLE_H, 0.48 + 0.05 * i), Vector3(sx * 0.3, 1.0, 0.2), 1.0, _l_thigh, _l_shin)
				_set_end(B_FOOT_L + i * 3, Basis.from_euler(Vector3(0.0, sx * 0.15, 0.0)))
			var ps := 0 if sg > 0.0 else 1
			var psx := 1.0 if ps == 0 else -1.0
			_arm_ik(ps, Vector3(psx * 0.3, 0.06, -0.05), Vector3(psx * 0.3, 0.3, -1.0), _e(-1.0, 0.0, 0.0))
		_:
			for i in 2:
				var sx := 1.0 if i == 0 else -1.0
				_ik2(B_THIGH_L + i * 3, B_SHIN_L + i * 3, B_FOOT_L + i * 3, Vector3(sx * 0.15, ANKLE_H, 0.42), Vector3(sx * 0.4, 1.0, 0.2), 1.0, _l_thigh, _l_shin)
				_set_end(B_FOOT_L + i * 3, Basis.from_euler(Vector3(0.2, sx * 0.15, 0.0)))
			for s in 2:
				var sx := 1.0 if s == 0 else -1.0
				_arm_ik(s, Vector3(sx * 0.24, 0.05, 0.5), Vector3(sx * 0.8, 0.2, -0.6), _e(-1.1, 0.0, 0.0))
	_t_root_p.y -= _lowest(_tg)
	if variant == 0:
		# back against the wall at rig z = 0 (the root)
		var mz := 10.0
		for i in _probe_b.size():
			var b := _probe_b[i]
			if b == B_SPINE or b == B_CHEST or b == B_HEAD or b == B_HIPS:
				mz = minf(mz, (_tg[b] * _probe_p[i]).z - _probe_r[i])
		_t_root_p.z -= mz
	_fk(_tq, _tg, _t_root_p, _t_hips_p)


## Kneeling. both: true both knees, false one knee (left foot planted).
func _pose_kneel(both: bool, lean: float) -> void:
	_clear()
	_t_hips_p = Vector3(0.0, -0.45 if both else -0.40, -0.04)
	_tq[B_HIPS] = _e(0.25 + lean * 0.3, 0.0, 0.0)
	_tq[B_SPINE] = _e(0.3 + lean * 0.4, 0.0, 0.0)
	_tq[B_CHEST] = _e(0.25 + lean * 0.3, 0.0, _sh_drop * 0.3)
	_tq[B_NECK] = _e(0.5, 0.0, 0.0)
	_tq[B_HEAD] = _e(0.4, 0.0, _tilt)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, -sx * 0.14, -sx * 0.05 - _sh_drop)
		_tq[B_UARM_L + o] = _e(-0.5 - lean * 0.5, -sx * 0.25, sx * 0.1)
		_tq[B_FARM_L + o] = _e(-0.3, sx * 0.3, 0.0)
		_tq[B_HAND_L + o] = _e(-0.15, 0.0, -sx * 0.25)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	for i in 2:
		var sx := 1.0 if i == 0 else -1.0
		var lo := i * 3
		if both or i == 1:
			_aim2(B_THIGH_L + lo, B_SHIN_L + lo, B_FOOT_L + lo, Vector3(sx * 0.11, 0.06, 0.16), Vector3(sx * 0.12, 0.075, -0.3),
				Vector3(0, 0.2, 1), Vector3(0, -1, 0.1), _l_thigh, _l_shin)
			_set_end(B_FOOT_L + lo, Basis.from_euler(Vector3(2.35 if both else 1.6, 0.0, 0.0)))
		else:
			_ik2(B_THIGH_L + lo, B_SHIN_L + lo, B_FOOT_L + lo, Vector3(sx * 0.14, ANKLE_H, 0.36), Vector3(sx * 0.2, 0.3, 1.0), 1.0, _l_thigh, _l_shin)
			_set_end(B_FOOT_L + lo, Basis.from_euler(Vector3(0.0, sx * 0.12, 0.0)))
	if not both:
		_arm_ik(0, Vector3(0.14, 0.52, 0.36), Vector3(0.8, 0.0, -0.6), _e(-0.4, 0.0, -0.3))


func _pose_allfours() -> void:
	_clear()
	_t_hips_p = Vector3(0.0, -0.40, -0.05)
	_tq[B_HIPS] = _e(1.35, 0.0, 0.0)
	_tq[B_SPINE] = _e(0.12, 0.0, 0.0)
	_tq[B_CHEST] = _e(0.0, 0.0, 0.0)
	_tq[B_NECK] = _e(0.35, 0.0, 0.0)
	_tq[B_HEAD] = _e(0.5, 0.0, _tilt)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	for i in 2:
		var sx := 1.0 if i == 0 else -1.0
		var lo := i * 3
		_aim2(B_THIGH_L + lo, B_SHIN_L + lo, B_FOOT_L + lo, Vector3(sx * 0.12, 0.06, -0.02), Vector3(sx * 0.13, 0.075, -0.45),
			Vector3(0, 0, 1), Vector3(0, -1, 0.1), _l_thigh, _l_shin)
		_set_end(B_FOOT_L + lo, Basis.from_euler(Vector3(2.35, 0.0, 0.0)))
	for s in 2:
		var sx := 1.0 if s == 0 else -1.0
		_arm_ik(s, Vector3(sx * 0.2, 0.05, 0.42), Vector3(sx * 0.2, 0.0, -1.0), _e(-1.2, 0.0, 0.0))


func _pose_stoop() -> void:
	_clear()
	_t_hips_p = Vector3(0.0, -0.1, -0.03)
	_tq[B_HIPS] = _e(0.3, 0.0, 0.0)
	_tq[B_SPINE] = _e(0.3, 0.0, 0.0)
	_tq[B_CHEST] = _e(0.2, 0.0, _sh_drop * 0.3)
	_tq[B_NECK] = _e(0.6, 0.0, 0.0)
	_tq[B_HEAD] = _e(0.45, 0.0, _tilt)
	_tq[B_JAW] = _e(_jaw_slack, 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, -sx * 0.15, -sx * 0.06 - _sh_drop)
		_tq[B_UARM_L + o] = _e(-0.72, -sx * 0.25, sx * 0.1)
		_tq[B_FARM_L + o] = _e(-0.2, sx * 0.3, 0.0)
		_tq[B_HAND_L + o] = _e(-0.1, 0.0, -sx * 0.25)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_leg_ik(0, Vector3(0.11, ANKLE_H, 0.04), 0.0, 0.09)
	_leg_ik(1, Vector3(-0.11, ANKLE_H, -0.06), 0.0, -0.09)


func _pose_stand_still() -> void:
	# the idle stance without time dependence (rise target)
	_clear()
	_t_hips_p = Vector3(0.0, -0.045, 0.0)
	_tq[B_HIPS] = _e(0.06, 0.0, 0.0)
	_tq[B_SPINE] = _e(0.09 + 0.05 * _slump, 0.0, 0.0)
	_tq[B_CHEST] = _e(0.17 + 0.07 * _slump, 0.0, _sh_drop * 0.25)
	_tq[B_NECK] = _e(0.32, 0.0, 0.0)
	_tq[B_HEAD] = _e(0.38 - (0.06 + 0.09 + 0.17 + 0.32 + 0.12 * _slump), 0.0, _tilt)
	_tq[B_JAW] = _e(_jaw_slack, 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, -sx * (0.1 + 0.06 * _slump), -sx * 0.04 - _sh_drop)
		_tq[B_UARM_L + o] = _e(0.06, -sx * 0.25, sx * 0.09)
		_tq[B_FARM_L + o] = _e(-0.22, sx * 0.35, 0.0)
		_tq[B_HAND_L + o] = _e(-0.12, 0.0, -sx * 0.25)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_leg_ik(0, Vector3(0.105, ANKLE_H, _stance.x), 0.0, 0.09)
	_leg_ik(1, Vector3(-0.105, ANKLE_H, _stance.y), 0.0, -0.09)


# ------------------------------------------------------------------ keyframed sequences
var _lie_cur := 0          # lying kind of the current/last lying pose

func _kf_push_snapshot(time: float) -> void:
	var a: Array[Quaternion] = _kf_q[_kf_n]
	for i in B_COUNT:
		a[i] = _sq[i]
	_kf_rp[_kf_n] = _s_root_p
	_kf_hp[_kf_n] = _s_hips_p
	_kf_t[_kf_n] = time
	_kf_n += 1


func _kf_cap(time: float) -> void:
	if _kf_n >= KF_MAX:
		return
	var a: Array[Quaternion] = _kf_q[_kf_n]
	for i in B_COUNT:
		a[i] = _tq[i]
	_kf_rp[_kf_n] = _t_root_p
	_kf_hp[_kf_n] = _t_hips_p
	_kf_t[_kf_n] = time
	_kf_n += 1


func _kf_eval(t: float, b0: int, b1: int) -> void:
	var s := 0
	while s < _kf_n - 2 and t >= _kf_t[s + 1]:
		s += 1
	var t0 := _kf_t[s]
	var t1 := _kf_t[mini(s + 1, _kf_n - 1)]
	var u := clampf((t - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0)
	u = u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
	var qa: Array[Quaternion] = _kf_q[s]
	var qb: Array[Quaternion] = _kf_q[mini(s + 1, _kf_n - 1)]
	for i in range(b0, b1 + 1):
		_tq[i] = qa[i].slerp(qb[i], u)
	if b0 == 0:
		_t_root_p = _kf_rp[s].lerp(_kf_rp[mini(s + 1, _kf_n - 1)], u)
		_t_hips_p = _kf_hp[s].lerp(_kf_hp[mini(s + 1, _kf_n - 1)], u)


func _start_rise() -> void:
	_kf_n = 0
	_kf_push_snapshot(0.0)
	var t := 0.0
	match _ground:
		"lie":
			if _lie_cur == 1:
				t += 0.6
				_pose_allfours()
			else:
				t += 0.6
				_pose_sit(1)
			_kf_cap(t)
			t += 0.55
			_pose_kneel(false, 0.5)
			_kf_cap(t)
		"sit":
			t += 0.5
			_pose_sit(2)
			_kf_cap(t)
			t += 0.55
			_pose_kneel(false, 0.5)
			_kf_cap(t)
		"kneel":
			t += 0.45
			_pose_kneel(false, 0.4)
			_kf_cap(t)
	if _ground != "stand":
		t += 0.5
		_pose_stoop()
		_kf_cap(t)
		t += 0.45
	else:
		t += 0.3
	_pose_stand_still()
	_kf_cap(t)
	_rise_end = t + 0.3
	_ground = "rising"


func _start_takedown() -> void:
	_kf_n = 0
	_kf_push_snapshot(0.0)
	_pose_stand_still()
	_tq[B_SPINE] = _e(-0.12, 0.0, 0.0)
	_tq[B_CHEST] = _e(-0.15, 0.0, 0.0)
	_tq[B_NECK] = _e(-0.5, 0.0, 0.0)
	_tq[B_HEAD] = _e(-0.45, 0.1, 0.0)
	_tq[B_JAW] = _e(0.5, 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, 0.0, sx * 0.12)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	for s in 2:
		var sx := 1.0 if s == 0 else -1.0
		_arm_ik(s, Vector3(sx * 0.06, 1.47, 0.16), Vector3(sx * 0.7, -1.0, 0.3), _e(0.3, 0.0, -sx * 0.6))
	_kf_cap(0.16)
	_tq[B_HEAD] = _e(-0.35, 0.15, 0.08)
	_t_hips_p.y += 0.015
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_arm_ik(0, Vector3(0.09, 1.42, 0.2), Vector3(0.8, -1.0, 0.2), _e(0.4, 0.0, -0.6))
	_arm_ik(1, Vector3(-0.03, 1.5, 0.14), Vector3(-0.8, -1.0, 0.2), _e(0.2, 0.0, 0.6))
	_kf_cap(0.6)
	_pose_kneel(true, 0.9)
	_tq[B_NECK] = _e(0.75, 0.0, 0.0)
	_tq[B_HEAD] = _e(0.55, 0.2, 0.2)
	_tq[B_JAW] = _e(0.25, 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_UARM_L + o] = _e(-0.3, -sx * 0.2, sx * 0.15)
		_tq[B_FARM_L + o] = _e(-0.15, sx * 0.3, 0.0)
	_kf_cap(0.95)
	_pose_lie(1, Vector3(0, 0, 1), 0.45)
	_lie_cur = 1
	_kf_cap(1.3)
	_rise_end = 1.3
	_ground = "lie"


func _pose_keyframes() -> void:
	var t := _mode_t
	_kf_eval(t, 0, B_COUNT - 1)
	if _mode == "rise":
		# the head comes last: it hangs and lags the body, then lifts
		_kf_eval(t - 0.3, B_NECK, B_HEAD)
		if t >= _rise_end - 0.12 and t - 0.04 < _rise_end - 0.12:
			_kick(B_HEAD, Vector3(-3.5, _rng.randf_range(-1.5, 1.5), 0))
	elif _mode == "takedown_victim":
		var tr := smoothstep(0.12, 0.2, t) * (1.0 - smoothstep(0.55, 0.75, t))
		if tr > 0.0:
			_tq[B_CHEST] = _tq[B_CHEST] * _e(sin(_t * 37.0) * 0.025 * tr, sin(_t * 29.0) * 0.03 * tr, 0.0)
			_tq[B_UARM_L] = _tq[B_UARM_L] * _e(sin(_t * 41.0) * 0.05 * tr, 0.0, 0.0)
			_tq[B_UARM_R] = _tq[B_UARM_R] * _e(sin(_t * 43.0 + 1.0) * 0.05 * tr, 0.0, 0.0)
			_tq[B_HEAD] = _tq[B_HEAD] * _e(sin(_t * 33.0) * 0.04 * tr, 0.0, 0.0)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	if t < _rise_end + 0.2 or _mode == "takedown_victim":
		var lo := _lowest(_tg)
		_t_root_p.y -= lo
	if _mode == "rise" and t >= _rise_end:
		_rise_done = true
		_ground = "stand"
		_enter("idle")
		_rise_done = true
		_blend = 1.0
	elif _mode == "takedown_victim" and t >= _rise_end + 0.15:
		_static = true
		_corpse = true


func _start_dead() -> void:
	_dead_t = 0.0
	_bounces = 0
	var d := _last_imp_dir if (_t - _last_imp_t) < 1.5 else Vector3(_rng.randf_range(-0.35, 0.35), 0.0, -1.0)
	d.y = 0.0
	d = d.normalized().rotated(Vector3.UP, _rng.randf_range(-0.3, 0.3))
	_fall_dir = d
	_fall_axis = Vector3.UP.cross(d).normalized()
	_kf_n = 0
	_kf_push_snapshot(0.0)
	if _ground != "stand" and _ground != "rising":
		_dead_ground = true
		match _ground:
			"kneel":
				var k := 1 if d.z > 0.3 else 2
				_pose_lie(k, d if k == 1 else Vector3(signf(d.x + 0.001), 0, 0), 0.5)
				_lie_cur = k
			"sit":
				_pose_sit(0)
			_:
				for i in B_COUNT:
					_tq[i] = _sq[i]
				_t_root_p = _s_root_p
				_t_hips_p = _s_hips_p
		_kf_cap(0.7)
	else:
		_dead_ground = false
		_fall_ang = 0.0
		_fall_vel = 0.5
		_pose_stoop()
		_t_hips_p.y -= 0.22
		_tq[B_NECK] = _e(0.5, 0.0, 0.0)
		_tq[B_HEAD] = _e(0.45, 0.3, 0.0)
		_tq[B_UARM_L] = _e(-0.35, -0.1, 0.45)
		_tq[B_UARM_R] = _e(-0.3, 0.1, -0.5)
		_tq[B_FARM_L] = _e(-0.3, 0.0, 0.0)
		_tq[B_FARM_R] = _e(-0.4, 0.0, 0.0)
		_kf_cap(0.35)
		var kind := 2
		if d.z < -0.55:
			kind = 0
		elif d.z > 0.55:
			kind = 1
		_pose_lie(kind, d, 0.0)
		_lie_cur = kind
		_kf_cap(1.0)
	_ground = "lie"


func _pose_dead(dt: float) -> void:
	_dead_t += dt
	if _dead_ground:
		_kf_eval(_dead_t, 0, B_COUNT - 1)
		_fk(_tq, _tg, _t_root_p, _t_hips_p)
		_t_root_p.y -= _lowest(_tg)
		if _dead_t > 0.9:
			_static = true
			_corpse = true
		return
	var t := _dead_t
	var k1 := smoothstep(0.0, 0.35, t)
	if t > 0.12 and (_fall_vel != 0.0 or _fall_ang < PI * 0.5 - 0.001):
		var torque := 9.8 / 1.0 * sin(clampf(_fall_ang, 0.08, PI * 0.5))
		_fall_vel += torque * dt
		_fall_ang += _fall_vel * dt
		if _fall_ang >= PI * 0.5:
			_fall_ang = PI * 0.5
			if _fall_vel > 1.2 and _bounces < 2:
				_fall_vel = -_fall_vel * 0.28
				_bounces += 1
			else:
				_fall_vel = 0.0
		elif _fall_ang < 0.0:
			_fall_ang = 0.0
	var f := _fall_ang / (PI * 0.5)
	var fs := smoothstep(0.15, 1.0, f)
	var q0: Array[Quaternion] = _kf_q[0]
	var q1: Array[Quaternion] = _kf_q[1]
	var q2: Array[Quaternion] = _kf_q[2]
	for i in range(1, B_COUNT):
		_tq[i] = q0[i].slerp(q1[i], k1).slerp(q2[i], fs)
	var full := Quaternion(_fall_axis, PI * 0.5)
	var extra := full.inverse() * q2[B_ROOT]
	_tq[B_ROOT] = Quaternion(_fall_axis, _fall_ang) * Quaternion.IDENTITY.slerp(extra, fs)
	_t_hips_p = _kf_hp[0].lerp(_kf_hp[1], k1).lerp(_kf_hp[2], fs)
	_t_root_p = Vector3(_kf_rp[2].x, 0.0, _kf_rp[2].z) * fs
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	var lo := _lowest(_tg)
	if f > 0.97 and _fall_vel == 0.0:
		_t_root_p.y = -lo
	else:
		_t_root_p.y = maxf(0.0, -lo)
	if t > 2.6 and _fall_vel == 0.0 and not _imp_on:
		_static = true
		_corpse = true


# ------------------------------------------------------------------ actions
func _pose_feed(dt: float) -> void:
	_feed_t += dt
	if _feed_t >= _feed_len:
		_feed_t -= _feed_len
		_feed_len = _rng.randf_range(1.3, 2.1)
		if _rng.randf() < 0.6:
			_feed_side = -_feed_side
	var u := _feed_t / _feed_len
	var down := smoothstep(0.0, 0.32, u)
	var yank := smoothstep(0.34, 0.43, u) * (1.0 - smoothstep(0.55, 1.0, u))
	_pose_kneel(not _kneel_one, 0.9)
	var chew := sin(_t * 11.0) * (1.0 - yank) * down
	_tq[B_SPINE] = _e(0.55 + 0.12 * down - 0.22 * yank, 0.0, 0.0)
	_tq[B_CHEST] = _e(0.42 + 0.05 * down - 0.18 * yank, 0.12 * _feed_side * yank, 0.0)
	_tq[B_NECK] = _e(0.55 + 0.15 * down - 0.5 * yank, 0.15 * _feed_side * yank, 0.0)
	_tq[B_HEAD] = _e(0.3 + 0.2 * down - 0.45 * yank + 0.04 * chew, 0.45 * _feed_side * yank, 0.25 * _feed_side * yank + _tilt)
	_tq[B_JAW] = _e(0.15 + 0.3 * down * (1.0 - yank) + 0.08 * chew, 0.0, 0.0)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_t_root_p.y -= _lowest(_tg, false)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	for s in 2:
		var sx := 1.0 if s == 0 else -1.0
		var lead := 0.06 * sx * _feed_side
		var floor_p := Vector3(sx * 0.13 + 0.03 * _feed_side, 0.05 + 0.02 * sin(_t * 3.0 + s), 0.5 + lead)
		var yank_p := Vector3(sx * 0.1 + 0.12 * _feed_side, 0.42 + lead, 0.3)
		var tgt := floor_p.lerp(yank_p, yank)
		tgt.y = lerpf(0.2, tgt.y, down)
		_arm_ik(s, tgt, Vector3(sx * 0.8, 0.3, -0.6), _e(-0.6, 0.0, -sx * 0.35))


func _pose_batter(dt: float) -> void:
	_bat_t += dt * clampf(batter_rate, 0.35, 1.4)
	if _bat_t >= _bat_len:
		_bat_t -= _bat_len
		_bat_len = _rng.randf_range(1.0, 1.5)
		var k := _rng.randi() % 5
		_bat_kind = k if k < 4 else _bat_kind
		_bat_hit = false
	var u := _bat_t / _bat_len
	var wind := smoothstep(0.0, 0.55, u) * (1.0 - smoothstep(0.55, 0.68, u))
	var hit := clampf((u - 0.55) / 0.13, 0.0, 1.0)
	hit *= hit
	var rec := smoothstep(0.68, 1.0, u)
	var contact := hit * (1.0 - rec)
	if u >= 0.68 and not _bat_hit:
		_bat_hit = true
		strike.emit()
		_kick(B_CHEST, Vector3(-2.0, _rng.randf_range(-1, 1), 0))
		_kick(B_HEAD, Vector3(-2.5, _rng.randf_range(-2, 2), 0))
	var side := 1.0 if _bat_kind == 0 else -1.0
	var tw := 0.0
	if _bat_kind <= 1:
		tw = side * (0.35 * wind - 0.25 * contact)
	elif _bat_kind == 3:
		tw = 0.5 * wind + 0.35 * contact
	_clear()
	_t_hips_p = Vector3(0.0, -0.06, 0.02 + 0.07 * contact + (0.08 * contact if _bat_kind == 3 else 0.0))
	_tq[B_HIPS] = _e(0.08, tw * 0.3, 0.0)
	_tq[B_SPINE] = _e(0.1 + 0.12 * contact - 0.08 * wind, tw * 0.35, 0.0)
	_tq[B_CHEST] = _e(0.08 + 0.12 * contact - 0.06 * wind, tw * 0.5, (0.15 * contact if _bat_kind == 3 else 0.0))
	_tq[B_NECK] = _e(0.08 + 0.06 * contact, -tw * 0.4, 0.0)
	_tq[B_HEAD] = _e(-0.08 + 0.05 * contact, -tw * 0.3, _tilt * 0.5)
	_tq[B_JAW] = _e(0.25 + 0.25 * wind, 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, -sx * 0.1, -sx * 0.02)
		_tq[B_UARM_L + o] = _e(-0.3, -sx * 0.25, sx * 0.1)
		_tq[B_FARM_L + o] = _e(-0.6, sx * 0.3, 0.0)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_leg_ik(0, Vector3(0.13, ANKLE_H, 0.1), 0.0, 0.12)
	_leg_ik(1, Vector3(-0.12, ANKLE_H, -0.14), 0.0, -0.2)
	for s in 2:
		var sx := 1.0 if s == 0 else -1.0
		var rest := Vector3(sx * 0.2, 1.08, 0.24)
		var wu := rest
		var ct := rest
		match _bat_kind:
			0, 1:
				if (s == 0) == (_bat_kind == 0):
					wu = Vector3(sx * 0.27, 1.62, 0.06)
					ct = Vector3(sx * 0.08, 1.45, 0.47)
				else:
					wu = Vector3(sx * 0.2, 1.28, 0.42)
					ct = Vector3(sx * 0.2, 1.3, 0.45)
					rest = wu
			2:
				wu = Vector3(sx * 0.17, 1.72, 0.12)
				ct = Vector3(sx * 0.12, 1.32, 0.46)
			_:
				wu = Vector3(sx * 0.16, 1.15, 0.18)
				ct = Vector3(sx * 0.16, 1.18, 0.3)
		var p := rest.lerp(wu, wind).lerp(ct, contact)
		_arm_ik(s, p, Vector3(sx * 0.7, -0.3, -0.6), _e(-0.2, 0.0, -sx * 0.6))


func _pose_lunge() -> void:
	var t := _mode_t
	var coil := smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(0.5, 0.6, t))
	var go := smoothstep(0.5, 0.78, t)
	var rec := smoothstep(1.2, 1.9, t)
	go *= 1.0 - rec * 0.6
	if t >= 0.78 and not _lunge_hit:
		_lunge_hit = true
		lunge_hit.emit()
	_clear()
	_t_hips_p = Vector3(0.0, -0.06 - 0.08 * coil - 0.07 * go, -0.08 * coil + 0.2 * go)
	_tq[B_HIPS] = _e(0.05 - 0.1 * coil + 0.25 * go, 0.0, 0.0)
	_tq[B_SPINE] = _e(0.1 - 0.12 * coil + 0.3 * go, 0.0, 0.0)
	_tq[B_CHEST] = _e(0.1 + 0.05 * coil + 0.2 * go, 0.0, _sh_drop * 0.3)
	_tq[B_NECK] = _e(0.2 + 0.15 * coil - 0.1 * go, 0.0, 0.0)
	_tq[B_HEAD] = _e(-0.1 + 0.1 * coil - 0.2 * go, 0.0, _tilt * 0.5)
	_tq[B_JAW] = _e(0.15 + 0.45 * go, 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, -sx * 0.12, sx * 0.1 * coil)
		_tq[B_UARM_L + o] = _e(-0.3, -sx * 0.25, sx * 0.1)
		_tq[B_FARM_L + o] = _e(-0.6, sx * 0.3, 0.0)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	var st := clampf((t - 0.5) / 0.24, 0.0, 1.0)
	var fz := lerpf(0.06, 0.45, st * st * (3.0 - 2.0 * st))
	var lift := sin(st * PI) * 0.11 * (1.0 - rec)
	_leg_ik(0, Vector3(0.13, ANKLE_H + lift, lerpf(fz, 0.1, rec)), -0.2 * sin(st * PI), 0.08)
	_leg_ik(1, Vector3(-0.12, ANKLE_H + 0.03 * go, -0.14), 0.3 * go, -0.12)
	for s in 2:
		var sx := 1.0 if s == 0 else -1.0
		var rest := Vector3(sx * 0.21, 1.0, 0.16)
		var cp := Vector3(sx * 0.25, 1.3, 0.12)
		var rp := Vector3(sx * 0.17, 1.4, 1.0)
		_arm_ik(s, rest.lerp(cp, coil).lerp(rp, go), Vector3(sx * 0.6, -0.4, -0.7), _e(-0.1, 0.0, -sx * 0.5))


func _pose_grab(dt: float) -> void:
	_grab_timer -= dt
	if _grab_timer <= 0.0:
		_grab_timer = _rng.randf_range(0.45, 1.1)
		_kick(B_CHEST, Vector3(_rng.randf_range(-3, 3), _rng.randf_range(-4, 4), _rng.randf_range(-2, 2)))
		_kick(B_NECK, Vector3(_rng.randf_range(1, 4), _rng.randf_range(-3, 3), 0))
	var bph := 0.5 + 0.5 * sin(_t * TAU * 1.6)
	var bite := bph * bph * bph
	_clear()
	_t_hips_p = Vector3(0.0, -0.07, 0.04)
	_tq[B_HIPS] = _e(0.06, 0.0, 0.0)
	_tq[B_SPINE] = _e(0.08, 0.04 * _n(6, _t * 5.0), 0.0)
	_tq[B_CHEST] = _e(0.06 + 0.08 * bite, 0.06 * _n(7, _t * 6.0), 0.0)
	_tq[B_NECK] = _e(0.25 + 0.3 * bite, 0.0, 0.0)
	_tq[B_HEAD] = _e(-0.35 + 0.12 * bite, 0.1 * _n(8, _t * 4.0), _tilt * 0.5)
	_tq[B_JAW] = _e(0.12 + 0.5 * (1.0 - bite), 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, -sx * 0.15, sx * 0.08)
		_tq[B_UARM_L + o] = _e(-1.0, -sx * 0.2, sx * 0.2)
		_tq[B_FARM_L + o] = _e(-0.8, sx * 0.3, 0.0)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_leg_ik(0, Vector3(0.14, ANKLE_H, 0.08), 0.0, 0.12)
	_leg_ik(1, Vector3(-0.14, ANKLE_H, -0.12), 0.0, -0.15)
	for s in 2:
		var sx := 1.0 if s == 0 else -1.0
		var j := Vector3(_n(5 + s, _t * 7.0) * 0.04, _n(6 + s, _t * 8.0) * 0.04, _n(7, _t * 6.0 + s) * 0.05)
		_arm_ik(s, Vector3(sx * 0.24, 1.36, 0.52) + j, Vector3(sx * 0.4, -1.0, -0.3), _e(-0.3, 0.0, -sx * 0.9))


func _pose_scream() -> void:
	var t := _mode_t
	var e := smoothstep(0.0, 0.25, t) * (1.0 - 0.7 * smoothstep(1.0, 1.4, t))
	var tr := sin(_t * 31.0) * 0.02 * e
	_clear()
	_t_hips_p = Vector3(0.0, -0.05, 0.0)
	_tq[B_HIPS] = _e(-0.04 * e, 0.0, 0.0)
	_tq[B_SPINE] = _e(-0.08 * e, 0.0, 0.0)
	_tq[B_CHEST] = _e(-0.18 * e + tr, 0.0, 0.0)
	_tq[B_NECK] = _e(-0.3 * e, 0.0, 0.0)
	_tq[B_HEAD] = _e(-0.45 * e + tr, 0.0, _tilt * (1.0 - e))
	_tq[B_JAW] = _e(0.1 + 0.6 * e, 0.0, 0.0)
	for s in 2:
		var o := 0 if s == 0 else 4
		var sx := 1.0 if s == 0 else -1.0
		_tq[B_CLAV_L + o] = _e(0.0, sx * 0.1 * e, sx * 0.15 * e)
		_tq[B_UARM_L + o] = _e(0.25 * e, -sx * 0.25, sx * (0.1 + 0.25 * e))
		_tq[B_FARM_L + o] = _e(-0.2 - 0.5 * e, sx * 0.3, 0.0)
		_tq[B_HAND_L + o] = _e(0.3 * e, 0.0, -sx * 0.5 * e)
	_fk(_tq, _tg, _t_root_p, _t_hips_p)
	_leg_ik(0, Vector3(0.13, ANKLE_H, 0.05), 0.0, 0.12)
	_leg_ik(1, Vector3(-0.13, ANKLE_H, -0.05), 0.0, -0.12)
