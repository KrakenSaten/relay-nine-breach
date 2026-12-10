
shader_type spatial;
uniform vec4 tint : source_color = vec4(0.5, 0.3, 0.1, 1.0);
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 2.2;
varying vec3 op;
varying vec3 on;
void vertex() { op = VERTEX * scale; on = abs(NORMAL); }
vec4 tri(sampler2D t) {
	vec3 w = pow(on, vec3(4.0)); w /= (w.x + w.y + w.z);
	return texture(t, op.zy) * w.x + texture(t, op.xz) * w.y + texture(t, op.xy) * w.z;
}
void fragment() {
	vec3 a = tri(alb).rgb;
	float lum = dot(a, vec3(0.299, 0.587, 0.114));
	float sat = length(a - vec3(lum));
	// Chips: where the scan departs from its dominant paint (rust/bare spots)
	float chip = smoothstep(0.30, 0.42, lum);
	vec3 paint = tint.rgb * (0.8 + 0.9 * (lum - 0.2));
	vec3 metal = vec3(0.32, 0.3, 0.28) * (0.6 + lum);
	ALBEDO = mix(paint, metal, chip * 0.75);
	vec4 r = tri(arm);
	ROUGHNESS = mix(clamp(r.g * 0.9 + 0.15, 0.35, 0.85), 0.38, chip);
	METALLIC = mix(0.15, 0.85, chip * 0.75);
	AO = r.r;
	AO_LIGHT_AFFECT = 0.5;
	NORMAL_MAP = tri(nrm).rgb;
	NORMAL_MAP_DEPTH = 0.7;
}
