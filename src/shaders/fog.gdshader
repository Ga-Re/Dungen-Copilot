shader_type canvas_item;
// Nebel des Krieges. `mask` ist eine niedrig aufgelöste Render-Target-Textur
// (rot = aufgedeckt). Weichzeichnen, Rauschen und Animation passieren hier auf der GPU.

uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 mask_texel = vec2(0.003);
uniform vec2 world_size = vec2(2800.0, 2100.0);
uniform float opacity = 1.0;
uniform vec3 fog_color : source_color = vec3(0.10, 0.11, 0.15);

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
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.0);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 o = mask_texel * 1.5;
	float r = texture(mask, UV).r * 0.36;
	r += texture(mask, UV + vec2(o.x, 0.0)).r * 0.16;
	r += texture(mask, UV - vec2(o.x, 0.0)).r * 0.16;
	r += texture(mask, UV + vec2(0.0, o.y)).r * 0.16;
	r += texture(mask, UV - vec2(0.0, o.y)).r * 0.16;

	vec2 wp = UV * world_size / 240.0;
	float n = fbm(wp + vec2(TIME * 0.03, TIME * 0.017));
	float n2 = fbm(wp * 2.3 - vec2(TIME * 0.02, 0.0));
	float reveal = smoothstep(0.30, 0.70, r + (n - 0.5) * 0.35);
	vec3 col = fog_color * (0.7 + 0.7 * n2);
	COLOR = vec4(col, (1.0 - reveal) * opacity);
}
