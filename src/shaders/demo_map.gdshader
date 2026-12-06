shader_type canvas_item;
// Prozedurale, animierte Platzhalterkarte für den Prototyp (Boden + bewegtes Wasser).

uniform vec2 cells = vec2(40.0, 30.0);
uniform vec3 color_a : source_color = vec3(0.2, 0.3, 0.15);
uniform vec3 color_b : source_color = vec3(0.35, 0.4, 0.2);
uniform vec3 water_color : source_color = vec3(0.1, 0.3, 0.45);
uniform float water_level = 0.36;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.0);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV * cells;
	float h = fbm(p * 0.12 + seed);
	float detail = fbm(p * 1.7 + seed * 3.0);
	vec3 ground = mix(color_a, color_b, smoothstep(0.3, 0.75, h + (detail - 0.5) * 0.3));
	ground *= 0.8 + 0.4 * detail;

	float in_water = smoothstep(water_level + 0.015, water_level - 0.015, h);
	float wave = fbm(p * 0.9 + vec2(TIME * 0.25, TIME * 0.18));
	float spark = smoothstep(0.62, 0.72, fbm(p * 2.5 - vec2(TIME * 0.4, TIME * 0.1)));
	vec3 water = water_color * (0.75 + 0.5 * wave) + spark * 0.10;
	float foam = smoothstep(0.03, 0.0, abs(h - water_level)) * 0.22;
	COLOR = vec4(mix(ground, water, in_water) + foam, 1.0);
}
