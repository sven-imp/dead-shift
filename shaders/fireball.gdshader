// A lumpy, boiling ball of flame that cools into soot and breaks apart.
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset = 0.0;

varying float lump;

void vertex() {
	vec2 uv = UV * vec2(2.0, 1.0) + vec2(seed_offset, -age * 0.5);
	lump = textureLod(noise_tex, uv, 0.0).r * 0.65 + textureLod(noise_tex, uv * 2.7, 0.0).b * 0.35;
	VERTEX *= 0.55 + lump * 0.95;
}

void fragment() {
	vec2 uv = UV * vec2(3.0, 2.0) + vec2(seed_offset, -age * 1.1);
	float n = texture(noise_tex, uv).b * 0.5 + lump * 0.7;
	float heat = clamp((n - 0.25) * 1.7 + 0.62 - age * 1.5, 0.0, 1.0);
	vec3 col = mix(vec3(0.035, 0.028, 0.026), vec3(0.55, 0.06, 0.004), smoothstep(0.05, 0.4, heat));
	col = mix(col, vec3(1.7, 0.55, 0.03), smoothstep(0.4, 0.72, heat));
	col = mix(col, vec3(2.4, 1.6, 0.55), smoothstep(0.78, 1.0, heat));
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = col;
	ALPHA = smoothstep(0.0, 0.45, facing) * (1.0 - smoothstep(0.45, 1.0, age + (0.55 - n) * 0.5));
}
