// Rain-slicked cobbles: puddles are dark, mirror-smooth and rippled.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float tile = 0.4;
uniform float wetness = 0.5;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * tile;
	float puddle = smoothstep(wetness, wetness + 0.09, texture(noise_tex, world_pos.xz * 0.055).r);
	vec3 base = texture(albedo_tex, uv).rgb * 1.05;
	ALBEDO = base * mix(1.0, 0.4, puddle);
	ROUGHNESS = mix(texture(rough_tex, uv).r, 0.04, puddle);
	SPECULAR = mix(0.4, 0.8, puddle);
	vec2 ripple = vec2(texture(noise_tex, world_pos.xz * 0.35 + TIME * 0.03).g,
			texture(noise_tex, world_pos.zx * 0.35 - TIME * 0.025).g) - 0.5;
	vec3 stones = texture(normal_tex, uv).rgb;
	NORMAL_MAP = mix(stones, vec3(0.5 + ripple.x * 0.08, 0.5 + ripple.y * 0.08, 1.0), puddle);
	// the floor is a flat box top, so build its tangent frame from world axes
	TANGENT = normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}
