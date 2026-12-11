// A falling stream: UV.y is time of flight, so scrolling it speeds up naturally.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float offset = 0.0;
uniform float density = 0.9;
uniform float fall_time = 0.6;

void vertex() {
	float u = UV.y / fall_time;
	float wobble = texture(noise_tex, vec2(UV.x * 2.0 + offset, (UV.y - TIME) * 1.8)).r - 0.5;
	VERTEX += NORMAL * wobble * (0.015 + u * 0.12);
}

void fragment() {
	float u = UV.y / fall_time;
	float t = UV.y - TIME;
	float streak = texture(noise_tex, vec2(UV.x * 3.0 + offset, t * 0.9)).b;
	float clump = texture(noise_tex, vec2(UV.x * 2.0 - offset, t * 2.3)).r;
	float foam = smoothstep(0.48, 0.78, streak * 0.55 + clump * 0.45 + u * 0.22);
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.5);
	ALBEDO = mix(vec3(0.20, 0.34, 0.36), vec3(0.85, 0.92, 0.94), foam);
	EMISSION = ALBEDO * (0.06 + foam * 0.12);
	ROUGHNESS = mix(0.04, 0.5, foam);
	SPECULAR = 0.8;
	// solid at the pipe, tearing into ragged strands as it drops
	float torn = smoothstep(0.30, 0.55, clump + (1.0 - u) * 0.45);
	ALPHA = clamp((0.35 + foam * 0.6 + rim * 0.35) * torn * density * (1.0 - smoothstep(0.93, 1.0, u) * 0.6), 0.0, 1.0);
}
