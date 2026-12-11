// The parasitic growth: it breathes, and molten veins crawl across it.
shader_type spatial;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 base : source_color;
uniform vec3 vein : source_color;
uniform float strength = 2.0;
uniform float swell = 0.008;
uniform float z_clip = 1.0;
uniform float view_fov = 0.0;   // set on view models only

void vertex() {
	float beat = pow(0.5 + 0.5 * sin(TIME * 3.2 + float(INSTANCE_ID)), 3.0);
	VERTEX += NORMAL * swell * beat;
	Z_CLIP_SCALE = z_clip;
	if (view_fov > 0.0) {
		float k = 1.0 / (tan(radians(view_fov) * 0.5) * abs(PROJECTION_MATRIX[1][1]));
		PROJECTION_MATRIX[0][0] *= k;
		PROJECTION_MATRIX[1][1] *= k;
	}
}

void fragment() {
	vec2 uv = UV * 0.9;
	float n = texture(noise_tex, uv + vec2(TIME * 0.02, -TIME * 0.015)).r;
	float veins = 1.0 - smoothstep(0.0, 0.07, abs(n - 0.5));
	float beat = 0.55 + 0.45 * pow(0.5 + 0.5 * sin(TIME * 3.2), 3.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = base * (0.6 + texture(noise_tex, uv * 3.0).g * 0.6);
	ROUGHNESS = 0.28;
	EMISSION = vein * (veins * strength * beat + rim * 0.35);
}
