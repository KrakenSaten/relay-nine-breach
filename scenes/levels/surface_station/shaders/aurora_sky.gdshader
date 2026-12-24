shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
// The night over the surface station, on a sphere around the level: stars, a glow along
// the horizon and slow curtains of northern light. A sphere and not a Sky resource, so
// that a moving sky does not have the engine rebuild its light maps every frame.
//
// A curtain is a line drawn in a flat layer high above, bent by noise and stretched
// upwards: the view ray is followed through STEPS layers and the light is added up.
// (Colours here and in the other shaders of this level are linear light, not sRGB.)
uniform vec3 zenith = vec3(0.0022, 0.0050, 0.0125);
uniform vec3 horizon = vec3(0.0150, 0.0400, 0.0500);
uniform float aurora = 1.0;
uniform float speed = 1.0;
const int STEPS = 26;

varying vec3 way;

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

// How bright the layer is at p: three bent lines, each broken into rays.
float curtain(vec2 p, float t) {
	float bend = (noise(vec2(p.x * 0.55 + t * 0.020, 3.0)) - 0.5) * 3.0 + (noise(vec2(p.x * 1.7 - t * 0.035, 9.0)) - 0.5) * 1.3;
	float rays = 0.45 + 0.75 * noise(vec2(p.x * 7.0 + t * 0.12, 1.0)) * (0.5 + noise(vec2(p.x * 19.0 - t * 0.2, 5.0)));
	float s = 0.0;
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		float d = p.y + 0.9 + fk * fk * 0.55 + fk * 0.75 + bend * (0.8 - fk * 0.1);
		float along = smoothstep(0.22, 0.62, noise(vec2(p.x * 0.42 + fk * 7.0 - t * 0.015, fk * 3.1)));
		// Sharp on one side, soft on the other, as a fold seen from below.
		s += (d > 0.0 ? exp(-d * 5.5) : exp(d * 13.0)) * along * (1.0 - fk * 0.25);
	}
	return s * rays;
}

vec3 sky(vec3 d, float t, vec2 px) {
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon, zenith, 1.0 - exp(-up * 4.5));
	// Stars, dimmed towards the horizon
	vec3 a = abs(d);
	vec2 uv = a.y > max(a.x, a.z) ? d.xz / a.y : (a.x > a.z ? d.yz / a.x + 7.0 : d.xy / a.z + 13.0);
	vec2 cell = floor(uv * 90.0);
	float h = hash(cell);
	vec2 at = fract(uv * 90.0) - 0.5 - (vec2(hash(cell + 3.1), hash(cell + 8.7)) - 0.5) * 0.7;
	float star = smoothstep(0.10, 0.0, length(at)) * step(0.955, h) * (0.25 + 1.2 * fract(h * 57.0));
	col += vec3(0.75, 0.85, 1.0) * star * smoothstep(0.02, 0.35, d.y);
	if (d.y > 0.015) {
		vec3 sum = vec3(0.0);
		float jitter = hash(px);
		for (int i = 0; i < STEPS; i++) {
			float k = (float(i) + jitter) / float(STEPS);
			vec2 p = d.xz / (d.y + 0.10) * (0.62 + k * 0.62);
			vec3 tint = mix(vec3(0.10, 1.0, 0.42), vec3(0.08, 0.62, 0.72), smoothstep(0.10, 0.55, k));
			tint = mix(tint, vec3(0.42, 0.22, 0.75), smoothstep(0.55, 1.0, k));
			sum += tint * curtain(p, t) * exp(-k * 2.5) * smoothstep(0.0, 0.05, k);
		}
		col += sum / float(STEPS) * 2.3 * aurora * smoothstep(0.015, 0.20, d.y);
	}
	return col;
}

void vertex() {
	way = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = sky(normalize(way - CAMERA_POSITION_WORLD), TIME * speed, FRAGCOORD.xy);
}
