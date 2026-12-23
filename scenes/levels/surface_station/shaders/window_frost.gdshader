shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;
// A pane of the gallery: nearly clear, with frost growing in from its frame.
uniform vec3 frost = vec3(0.36, 0.48, 0.55);
uniform float clear_alpha = 0.05;
uniform float growth = 0.17;          // how far in from the frame, in metres
uniform vec2 pane = vec2(1.9, 3.1);   // the size of the pane, in metres

varying vec3 at;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 m = UV * pane;
	float edge = min(min(m.x, pane.x - m.x), min(m.y, (pane.y - m.y) * 0.45));
	vec2 w = vec2(at.x + at.z, at.y);
	float n = noise(w * 3.0) * 0.5 + noise(w * 9.0) * 0.3 + noise(w * 34.0) * 0.2;
	float f = 1.0 - smoothstep(0.0, growth * (0.3 + 2.1 * n), edge);
	f *= 0.55 + 0.45 * noise(w * vec2(70.0, 44.0));
	ALBEDO = frost;
	ALPHA = clamp(clear_alpha + f * 0.72, 0.0, 0.85);
	ROUGHNESS = mix(0.06, 0.85, f);
	SPECULAR = 0.5;
}
