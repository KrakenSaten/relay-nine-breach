shader_type spatial;
render_mode fog_disabled, unshaded;
// The frozen sea: floes with snow on them, open leads between them that hold the sky.
uniform vec3 floe = vec3(0.030, 0.062, 0.080);
uniform vec3 lead = vec3(0.0015, 0.0040, 0.0060);
uniform vec3 haze = vec3(0.0150, 0.0400, 0.0500);
uniform vec3 glow = vec3(0.05, 0.40, 0.24);
uniform float haze_distance = 520.0;

varying vec3 at;

vec2 hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// Distance to the nearest and to the second nearest floe centre.
vec3 floes(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	float a = 9.0;
	float b = 9.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = hash2(c + g);
			float d = length(g + h - f);
			if (d < a) { b = a; a = d; id = h.x; } else if (d < b) { b = d; }
		}
	}
	return vec3(a, b, id);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 view = at - CAMERA_POSITION_WORLD;
	float away = length(view);
	vec3 d = view / away;
	vec2 bend = vec2(sin(at.z * 0.11 + sin(at.x * 0.07) * 2.0), sin(at.x * 0.13 + sin(at.z * 0.05) * 2.3));
	vec2 p = at.xz * 0.021 + bend * 0.10 + vec2(bend.y, bend.x) * sin(at.x * 0.31 + at.z * 0.27) * 0.035;
	vec3 big = floes(p);
	vec3 small = floes(at.xz * 0.085 + bend * 0.22 + 40.0);
	float wide = 0.05 + 0.10 * big.z;
	float open = 1.0 - smoothstep(wide * 0.6, wide, big.y - big.x);
	float crack = (1.0 - smoothstep(0.015, 0.05, small.y - small.x)) * (1.0 - smoothstep(60.0, 260.0, away)) * 0.28;
	vec3 ice = floe * (0.72 + 0.45 * big.z + 0.18 * small.z) * (1.0 - crack);
	float graze = pow(1.0 - clamp(-d.y, 0.0, 1.0), 4.0);
	vec3 water = lead + (haze * 0.7 + glow * 0.10 * smoothstep(0.7, -0.7, d.x + d.z * 0.3)) * graze;
	vec3 col = mix(ice, water, open);
	ALBEDO = mix(haze, col, exp(-away / haze_distance));
}
