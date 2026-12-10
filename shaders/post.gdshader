// Lens vignette, film grain and, when badly hurt, drained colour and fringing.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float hurt : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 from_center = SCREEN_UV - 0.5;
	float r2 = dot(from_center, from_center);
	vec2 shift = from_center * r2 * (0.006 + hurt * 0.03);
	vec3 col = vec3(texture(screen, SCREEN_UV + shift).r, texture(screen, SCREEN_UV).g, texture(screen, SCREEN_UV - shift).b);
	col = mix(col, vec3(dot(col, vec3(0.299, 0.587, 0.114))), hurt * 0.75);
	col *= 1.0 - smoothstep(0.12, 0.62, r2) * 0.35;
	float grain = fract(sin(dot(FRAGCOORD.xy + fract(TIME) * 91.7, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	COLOR = vec4(col + grain * 0.028, 1.0);
}
