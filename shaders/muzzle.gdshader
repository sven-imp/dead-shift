// Muzzle flash: a spiky star with a hot core, drawn additively over the barrel.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.7, 0.35);
uniform float spin = 0.0;
uniform float spikes = 6.0;
uniform float intensity = 3.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x) + spin;
	float star = pow(abs(cos(a * spikes * 0.5)), 6.0);
	float reach = mix(0.35, 1.0, star);
	float body = smoothstep(reach, 0.0, r);
	float core = smoothstep(0.32, 0.0, r);
	vec3 c = mix(color, vec3(1.0), core) * (body + core);
	ALBEDO = c * intensity;
}
