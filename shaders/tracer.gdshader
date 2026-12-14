// Bullet tracer: a glowing streak, hot white core and a coloured halo, brightest at the head.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.7, 0.35);
uniform float length_m = 10.0;
uniform float half_width = 0.01;
uniform float intensity = 3.5;

varying float along;
varying vec2 across;

void vertex() {
	along = VERTEX.z / length_m + 0.5;      // 1 at the muzzle end, 0 at the target
	across = VERTEX.xy / half_width;
}

void fragment() {
	float head = 1.0 - along;
	float streak = pow(head, 2.2) + 0.08;
	float r = clamp(length(across) / 1.414, 0.0, 1.0);
	float halo = pow(1.0 - r, 2.0);
	float core = pow(1.0 - r, 6.0);
	vec3 c = mix(color, vec3(1.0), core) * (halo + core * 1.5);
	ALBEDO = c * streak * intensity;
}
