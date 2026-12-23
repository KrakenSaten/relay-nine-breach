shader_type spatial;
// The infected: baked maps, a tint for cloth and hair, and the wounds of this one body.
//
// arm = occlusion, roughness, tint mask. UV2 and COLOR.r hold the vertex's place in
// the bind pose (tools/outbreak/build_infected.py), so a wound is a line through the
// body there: it goes in, it comes out, and it follows the skin as the body moves.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float weave = 0.0;          // fine normal detail where the tint is
instance uniform vec3 tint = vec3(1.0);
instance uniform vec3 skin = vec3(1.0);
uniform float frost = 0.0;          // 0..1, the cold of the place (Infected.set_cold)
instance uniform float stain = 0.0; // old blood round the mouth, on the chest and the hands
// place and radius; the way it went (0 = no wound)
instance uniform vec4 wound_a = vec4(0.0);
instance uniform vec4 wound_a_dir = vec4(0.0);
instance uniform vec4 wound_b = vec4(0.0);
instance uniform vec4 wound_b_dir = vec4(0.0);
instance uniform vec4 wound_c = vec4(0.0);
instance uniform vec4 wound_c_dir = vec4(0.0);

varying vec3 bind;

void vertex() {
	bind = vec3(UV2.x, UV2.y, 0.25 - COLOR.r * 0.5);
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// x: blood around it and running down from it, y: the hole
vec2 wound(vec4 w, vec3 dir, float n) {
	if (w.w <= 0.0) {
		return vec2(0.0);
	}
	vec3 to = bind - w.xyz;
	float along = dot(to, dir);
	float inside = step(-0.12, along) * step(along, 0.34);
	float r = w.w * (along > 0.07 ? 1.45 : 1.0);
	float d = length(to - dir * along);
	float soak = smoothstep(r * 1.5, r * 0.55, d + (n - 0.5) * r * 1.5);
	float below = -to.y;
	float side = length(to.xz - dir.xz * along) + (n - 0.5) * 0.022;
	float run = smoothstep(r * 0.42, r * 0.16, side) * step(0.0, below) * smoothstep(r * 5.5, r * 2.5, below + n * r * 2.0);
	return vec2(max(soak, run), smoothstep(r * 0.36, r * 0.20, d + (n - 0.5) * r * 0.25)) * inside;
}

void fragment() {
	vec3 a = texture(albedo_map, UV).rgb;
	vec3 arm = texture(arm_map, UV).rgb;
	vec3 c = a * mix(skin, tint, arm.b);
	float rough = arm.g;
	vec3 nm = texture(normal_map, UV).rgb;
	if (weave > 0.0) {
		vec2 fine = texture(weave_map, UV * 22.0).rg - 0.5;
		nm.rg += fine * weave * arm.b;
	}
	float flesh = 1.0 - arm.b;
	float broad = noise(bind * 26.0);
	float fine_n = noise(bind * 120.0) * 0.6 + noise(bind * 310.0) * 0.4;
	// Dark veins under the skin, in patches.
	float vein = 1.0 - abs(noise(bind * vec3(34.0, 21.0, 34.0) + broad * 1.6) * 2.0 - 1.0);
	c = mix(c, c * vec3(0.42, 0.40, 0.56), smoothstep(0.90, 0.985, vein) * smoothstep(0.35, 0.65, broad) * flesh * 0.75);
	// What it has fed on: down from the mouth, and over the hands.
	float front = smoothstep(0.02, -0.05, bind.z);
	float bib = front * smoothstep(0.105, 0.02, abs(bind.x + (broad - 0.5) * 0.07)) * smoothstep(1.595, 1.565, bind.y) * smoothstep(1.16, 1.46, bind.y + broad * 0.14);
	float hands = smoothstep(0.43, 0.53, abs(bind.x) + (broad - 0.5) * 0.12);
	float old = clamp(max(bib, hands * 0.85) * smoothstep(0.75 - stain * 0.6, 0.95 - stain * 0.45, broad * 0.6 + fine_n * 0.4 + 0.12), 0.0, 1.0);
	c = mix(c, vec3(0.050, 0.010, 0.007) * (0.7 + 0.6 * fine_n), old * 0.9);
	rough = mix(rough, 0.42, old);
	if (frost > 0.0) {
		// Rime where the sky could see it, and pallor everywhere.
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		float rime = smoothstep(0.55, 1.05, up * 0.55 + 0.35 + (broad - 0.5) * 0.5 + (fine_n - 0.5) * 0.55) * mix(1.0, 0.45, flesh) * frost;
		c = mix(c, c * vec3(0.80, 0.92, 1.06), flesh * frost * 0.7);
		c = mix(c, vec3(0.60, 0.68, 0.75), rime * 0.8);
		rough = mix(rough, 0.72, rime);
	}
	if (wound_a.w + wound_b.w + wound_c.w > 0.0) {
		float n = noise(bind * 70.0) * 0.65 + noise(bind * 190.0) * 0.35;
		vec2 w = max(max(wound(wound_a, wound_a_dir.xyz, n), wound(wound_b, wound_b_dir.xyz, n)), wound(wound_c, wound_c_dir.xyz, n));
		c = mix(c, mix(vec3(0.085, 0.006, 0.005), vec3(0.030, 0.0025, 0.002), smoothstep(0.55, 1.0, w.x)), w.x * 0.96);
		c = mix(c, vec3(0.006, 0.0008, 0.0006), w.y);
		rough = mix(rough, 0.20, w.x);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.45;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = nm;
}
