// Dead infected burn away to embers.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 albedo : source_color = vec4(0.2, 0.2, 0.2, 1.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float n = clamp((texture(noise_tex, UV * 0.8).r * 0.7 + texture(noise_tex, UV * 2.5).b * 0.3 - 0.2) / 0.6, 0.0, 1.0);
	float edge = n - amount * 1.1;
	if (edge < 0.0) {
		discard;
	}
	ALBEDO = albedo.rgb * mix(1.0, 0.15, smoothstep(0.0, 0.6, amount));
	ROUGHNESS = 0.9;
	EMISSION = vec3(1.0, 0.35, 0.05) * (1.0 - smoothstep(0.0, 0.045, edge)) * 2.5 * step(0.001, amount);
}
