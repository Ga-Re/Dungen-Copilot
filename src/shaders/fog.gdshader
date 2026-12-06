shader_type canvas_item;
// Nebel des Krieges.
// `mask`   – was die Gruppe schon erkundet hat (rot = erkundet), niedrig aufgelöstes Render-Target.
// `vision` – was die Spielerfiguren in diesem Moment sehen (per 2D-Licht und Schatten gerendert).
// Unerkundet = dichter Nebel. Erkundet, aber gerade nicht im Blick = abgedunkelte „Erinnerung".
// Weichzeichnen, Rauschen und Animation passieren hier auf der GPU.

uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 mask_texel = vec2(0.003);
uniform sampler2D vision : filter_linear, repeat_disable;
uniform vec2 vision_texel = vec2(0.002);
uniform bool use_vision = false;
uniform float memory_dim = 0.62;
uniform vec2 world_size = vec2(2800.0, 2100.0);
uniform float opacity = 1.0;
uniform vec3 fog_color : source_color = vec3(0.10, 0.11, 0.15);
uniform vec3 memory_color : source_color = vec3(0.02, 0.025, 0.05);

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

float blurred(sampler2D tex, vec2 uv, vec2 o) {
	float r = texture(tex, uv).r * 0.36;
	r += texture(tex, uv + vec2(o.x, 0.0)).r * 0.16;
	r += texture(tex, uv - vec2(o.x, 0.0)).r * 0.16;
	r += texture(tex, uv + vec2(0.0, o.y)).r * 0.16;
	r += texture(tex, uv - vec2(0.0, o.y)).r * 0.16;
	return r;
}

void fragment() {
	float explored = blurred(mask, UV, mask_texel * 1.5);

	vec2 wp = UV * world_size / 240.0;
	float n = fbm(wp + vec2(TIME * 0.03, TIME * 0.017));
	float n2 = fbm(wp * 2.3 - vec2(TIME * 0.02, 0.0));
	float reveal = smoothstep(0.30, 0.70, explored + (n - 0.5) * 0.35);

	float fog_alpha = 1.0 - reveal;
	vec3 col = fog_color * (0.7 + 0.7 * n2);
	float alpha = fog_alpha;

	if (use_vision) {
		float seen = smoothstep(0.15, 0.6, blurred(vision, UV, vision_texel * 1.5));
		float memory = reveal * (1.0 - seen) * memory_dim;
		alpha = fog_alpha + memory;
		col = mix(memory_color, col, fog_alpha / max(alpha, 0.0001));
	}
	COLOR = vec4(col, alpha * opacity);
}
