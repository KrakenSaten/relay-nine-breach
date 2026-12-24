shader_type spatial;
// A clouded eye. A light held near the camera comes back out of it, as from an
// animal's eye on a road: with the flashlight on, eyes are seen before bodies are.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform float shine = 5.0;

void fragment() {
	ALBEDO = texture(albedo_map, UV).rgb;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
}

void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(max(dot(NORMAL, h), 0.0), 220.0) * nl * ATTENUATION * LIGHT_COLOR * 2.0;
	float back = pow(max(dot(LIGHT, VIEW), 0.0), 90.0) * smoothstep(0.55, 0.95, dot(NORMAL, VIEW));
	SPECULAR_LIGHT += back * shine * ATTENUATION * LIGHT_COLOR * vec3(0.85, 1.0, 0.62);
}
