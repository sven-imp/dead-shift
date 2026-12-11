// Flowing plasma for the arc rifle, mag-tether, perks and the spire.
shader_type spatial;
render_mode fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 color : source_color;
uniform float strength = 3.0;
uniform float z_clip = 1.0;
uniform float view_fov = 0.0;   // set on view models only

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	Z_CLIP_SCALE = z_clip;
	if (view_fov > 0.0) {
		float k = 1.0 / (tan(radians(view_fov) * 0.5) * abs(PROJECTION_MATRIX[1][1]));
		PROJECTION_MATRIX[0][0] *= k;
		PROJECTION_MATRIX[1][1] *= k;
	}
}

void fragment() {
	float a = texture(noise_tex, local_pos.xy * 1.7 + vec2(0.0, TIME * 0.45)).g;
	float b = texture(noise_tex, local_pos.zx * 2.3 - vec2(TIME * 0.3, 0.0)).b;
	float flow = pow(a * b * 2.2, 2.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = color * 0.15;
	ROUGHNESS = 0.2;
	EMISSION = color * strength * (0.35 + flow + rim) + vec3(flow * flow * 0.6);
}
