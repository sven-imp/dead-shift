// Polluted dusk: drifting cloud deck lit from the horizon and by the spire.
shader_type sky;

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 zenith : source_color = vec3(0.035, 0.065, 0.13);
uniform vec3 horizon : source_color = vec3(0.52, 0.27, 0.15);
uniform vec3 spire_glow : source_color = vec3(0.05, 0.55, 0.65);

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.38));
	vec2 uv = EYEDIR.xz / (up + 0.18) * 0.16;
	float n = texture(noise_tex, uv + TIME * 0.0035).r * 0.65 + texture(noise_tex, uv * 3.1 - TIME * 0.005).b * 0.35;
	float cloud = smoothstep(0.43, 0.72, n) * smoothstep(0.0, 0.12, up);
	vec3 lit = mix(vec3(0.62, 0.30, 0.17), vec3(0.10, 0.11, 0.16), clamp(up * 2.2, 0.0, 1.0));
	col = mix(col, lit, cloud * 0.85);
	float toward = max(dot(EYEDIR, normalize(vec3(0.11, 0.55, -0.83))), 0.0);
	col += spire_glow * pow(toward, 40.0) * (0.35 + cloud * 0.6);
	col = mix(col, vec3(0.025, 0.022, 0.025), smoothstep(0.0, -0.15, EYEDIR.y));
	COLOR = col;
}
