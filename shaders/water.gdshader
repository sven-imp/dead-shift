// Dirty city water: refraction, fresnel reflections, wind ripples and wading rings.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 deep : source_color = vec3(0.03, 0.09, 0.09);
uniform vec2 area = vec2(4.0, 4.0);
uniform float ragged = 0.0;      // 1 = irregular puddle outline
uniform vec4 rings[12];          // x, z, start time, strength
uniform float clock = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float height(vec2 p) {
	float h = texture(noise_tex, p * 0.045 + vec2(clock * 0.012, clock * 0.008)).r * 0.22
			+ texture(noise_tex, p * 0.09 - vec2(clock * 0.018, -clock * 0.011)).b * 0.07;
	for (int i = 0; i < 12; i++) {
		float age = clock - rings[i].z;
		if (age < 0.0 || age > 2.0) {
			continue;
		}
		float d = distance(p, rings[i].xy) - age * 1.3;
		h += sin(d * 22.0) * exp(-d * d * 14.0) * (1.0 - age / 2.0) * 0.07 * rings[i].w;
	}
	return h;
}

void fragment() {
	vec2 p = world_pos.xz;
	float e = 0.12;
	float h = height(p);
	vec3 n = normalize(vec3((h - height(p + vec2(e, 0.0))) / e * 0.55, 1.0, (h - height(p + vec2(0.0, e))) / e * 0.55));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float alpha = 1.0;
	if (ragged > 0.0) {
		vec2 from_edge = (0.5 - abs(UV - 0.5)) * area;
		float edge = min(from_edge.x, from_edge.y) + (texture(noise_tex, p * 0.16).r - 0.5) * 3.2 - 0.5;
		alpha = smoothstep(0.0, 0.35, edge);
	}
	float fresnel = 0.03 + 0.97 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	vec3 below = textureLod(screen_tex, SCREEN_UV + n.xz * 0.035, 0.0).rgb;
	vec3 murk = mix(below, deep, ragged > 0.0 ? 0.74 : 0.55);
	// pale scum line where the flood meets dry stone
	float rim = ragged > 0.0 ? smoothstep(0.1, 0.5, alpha) * (1.0 - smoothstep(0.55, 1.0, alpha)) : 0.0;
	ALBEDO = deep * 0.25;
	EMISSION = murk * (1.0 - fresnel) + vec3(0.20, 0.17, 0.15) * (fresnel * 0.6 + rim * 0.3);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ALPHA = alpha;
}
