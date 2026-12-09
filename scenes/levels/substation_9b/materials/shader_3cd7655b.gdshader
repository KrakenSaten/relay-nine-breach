
shader_type spatial;
uniform vec4 c1 : source_color = vec4(0.78, 0.56, 0.06, 1.0);
uniform vec4 c2 : source_color = vec4(0.03, 0.03, 0.03, 1.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float s = step(0.5, fract((wp.x + wp.z + wp.y) * 2.5));
	vec3 c = mix(c1.rgb, c2.rgb, s);
	// grime
	float g = fract(sin(dot(floor(wp.xz * 40.0), vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = c * (0.82 + 0.18 * g);
	ROUGHNESS = 0.7;
}
