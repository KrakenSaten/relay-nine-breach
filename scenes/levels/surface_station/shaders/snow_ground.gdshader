shader_type spatial;
render_mode diffuse_burley, fog_disabled;
// Snow lying on rock: snow where the ground is flat enough to hold it, frosted rock
// where it is not. Near the player the wind has cut ridges into it and single crystals
// catch the light. The northern light reaches it as a weak glow from above, and
// distance turns it into the colour of the horizon.
uniform sampler2D snow_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_detail : filter_linear_mipmap, repeat_enable;       // height, glints, broad noise
uniform sampler2D rock_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 snow = vec3(0.60, 0.68, 0.78);
uniform vec3 rock = vec3(0.30, 0.32, 0.36);       // over the picture of the rock
uniform vec3 haze = vec3(0.0150, 0.0400, 0.0500);
uniform vec3 glow = vec3(0.16, 0.50, 0.46);
uniform float glow_energy = 0.040;
uniform float haze_distance = 900.0;
uniform float hold = 0.62;            // the slope (normal y) from which snow stays
uniform float snow_scale = 0.22;      // repeats per metre
uniform float rock_scale = 0.07;
uniform float relief = 0.42;          // how deep the wind has cut
uniform float glints = 1.0;

varying vec3 at;
varying vec3 up;

vec2 tilt(vec3 n) {
	return n.xy * 2.0 - 1.0;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 flat_up = normalize(up);
	float away = length(at - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(12.0, 60.0, away);
	vec2 uv = at.xz * snow_scale;
	vec3 d = texture(snow_detail, uv).rgb;
	float broad = texture(snow_detail, uv * 0.13).b;
	// Rock, seen from the side it faces
	vec2 w = pow(abs(flat_up.xz), vec2(3.0)) + 0.001;
	w /= w.x + w.y;
	vec2 ux = at.zy * rock_scale;
	vec2 uz = at.xy * rock_scale;
	vec3 stone = texture(rock_albedo, ux).rgb * w.x + texture(rock_albedo, uz).rgb * w.y;
	vec2 tx = tilt(texture(rock_normal, ux).rgb);
	vec2 tz = tilt(texture(rock_normal, uz).rgb);
	vec3 n_rock = normalize(flat_up + (vec3(0.0, -tx.y, tx.x) * w.x + vec3(tz.x, -tz.y, 0.0) * w.y) * 0.9);
	// Snow holds in every crack that is flat enough
	float held = smoothstep(hold - 0.10, hold + 0.08, flat_up.y + (broad - 0.5) * 0.30 + (n_rock.y - flat_up.y) * 0.45);
	vec2 cut = tilt(texture(snow_normal, uv).rgb) * near + tilt(texture(snow_normal, uv * 0.21).rgb) * 0.8;
	vec3 n_snow = normalize(flat_up + vec3(cut.x, 0.0, -cut.y) * relief);
	// Crystals: one texel in some hundreds turns its own way and is smooth
	vec3 c = texture(snow_detail, at.xz * 1.9).rgb;
	float glint = smoothstep(0.93, 0.97, c.g) * near * near * glints * held;
	n_snow = normalize(n_snow + (vec3(c.r, 0.5, c.b) - 0.5) * glint * 1.6);
	vec3 n_world = normalize(mix(n_rock, n_snow, held));
	vec3 col = mix(stone * rock, snow * (0.86 + 0.12 * broad + 0.10 * d.r * near), held);
	float fade = 1.0 - exp(-away / haze_distance);
	ALBEDO = col * (1.0 - fade);
	ROUGHNESS = mix(mix(0.85, 0.62, held), 0.16, glint);
	SPECULAR = mix(0.25, 0.7, glint);
	AO = mix(1.0, 0.72 + 0.28 * d.r, held * near);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	EMISSION = col * glow * glow_energy * clamp(0.35 + 0.65 * n_world.y, 0.0, 1.0) * (1.0 - fade) + haze * fade;
}
