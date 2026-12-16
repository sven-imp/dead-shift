// Muzzle flash: turbulent flame petals around a white-hot core, a soft glow and a sideways lens streak, drawn
// additively over the barrel. It is all procedural noise, no textures. `age` runs 0 (the bang) to 1 (gone): the
// flash shrinks, cools from white through yellow and orange to dull red, and its tongues keep licking forward.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.7, 0.35);
uniform float spin = 0.0;
uniform float spikes = 6.0;
uniform float intensity = 1.5;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float streak = 0.5;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + 11.7;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x) + spin;
	// jagged petals: a few strong lobes broken up by noise, licking outwards over time
	float lobes = pow(abs(cos(a * spikes * 0.5)), 3.0);
	float tongues = fbm(vec2(a * 1.6 + seed * 9.0, r * 3.2 - age * 5.0 + seed));
	float petal = mix(lobes, tongues * 1.5, 0.55);
	float life = 1.0 - age;
	float reach = mix(0.22, 1.0, clamp(petal, 0.0, 1.0)) * (0.35 + 0.65 * life);
	float body = smoothstep(reach, reach * 0.15, r);
	float core = smoothstep(0.22 * (0.4 + 0.6 * life), 0.0, r);
	float glow = exp(-r * r * 5.5) * 0.65;
	// light is stretched sideways by the lens
	float line = exp(-abs(p.y) * 22.0) * exp(-abs(p.x) * 1.7) * streak * life;
	// temperature ramp
	vec3 hot = mix(vec3(0.5, 0.05, 0.015), color, smoothstep(0.0, 0.45, body));
	hot = mix(hot, vec3(1.0, 0.95, 0.72), smoothstep(0.7, 1.0, body * (0.6 + 0.5 * life)));
	hot = mix(hot, vec3(1.0), core);
	vec3 c = hot * (body + core) + color * glow + mix(color, vec3(1.0), 0.6) * line;
	ALBEDO = c * intensity * (0.25 + 0.75 * life);
}
