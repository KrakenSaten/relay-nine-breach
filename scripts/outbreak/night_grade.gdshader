shader_type canvas_item;
// Film over the picture of SILENT OUTBREAK: darker corners and a little grain. It only
// darkens and speckles what is there; it does not read the screen.
uniform float corners = 0.42;
uniform float grain = 0.035;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, 0.86);
	float v = smoothstep(0.30, 0.78, length(p)) * corners;
	vec2 cell = floor(FRAGCOORD.xy / 1.5) + floor(fract(TIME * 13.0) * 24.0) * vec2(37.0, 17.0);
	float n = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float g = abs(n) * 2.0 * grain;
	float a = v + g * (1.0 - v);
	COLOR = vec4(vec3(step(0.0, n) * 0.55 * g / max(a, 0.0001)), a);
}
