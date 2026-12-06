shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
// Prozedurale Wettereffekte über der Karte, komplett auf der GPU.
// kind: 1 = Regen, 2 = Schnee, 3 = Glut, 4 = Nebelschwaden.

uniform int kind = 0;
uniform float strength = 0.5;
uniform vec2 world_size = vec2(2800.0, 2100.0);
uniform float cell_px = 70.0;
uniform vec2 wind = vec2(0.25, 1.0);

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

// Teilchen in einem Gitter: pro Zelle eines, mit eigener Phase und Größe.
float particles(vec2 p, float size, float seed) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float h = hash(cell + seed);
	if (h > strength * 1.4) {
		return 0.0;
	}
	vec2 center = vec2(hash(cell + seed + 3.1), hash(cell + seed + 7.7)) * 0.6 + 0.2;
	float d = length(f - center);
	return smoothstep(size, size * 0.3, d) * (0.5 + 0.5 * hash(cell + seed + 1.3));
}

void fragment() {
	vec2 p = UV * world_size / cell_px;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (kind == 1) {
		for (int i = 0; i < 3; i++) {
			float layer = float(i);
			vec2 q = p * (0.45 + layer * 0.3);
			q.x += q.y * wind.x;
			q.y -= TIME * (4.0 + layer * 2.0);
			vec2 cell = floor(q * vec2(6.0, 0.8));
			vec2 f = fract(q * vec2(6.0, 0.8));
			float h = hash(cell + layer * 11.0);
			float streak = step(h, strength * 0.22) * smoothstep(0.5, 0.42, abs(f.x - 0.5) * 6.0)
					* smoothstep(0.0, 0.2, f.y) * smoothstep(1.0, 0.6, f.y);
			a += streak * 0.28;
		}
		col = vec3(0.75, 0.82, 0.95) * a;
		float veil = 0.10 * strength;
		col += vec3(0.05, 0.07, 0.11) * veil;
		a = clamp(a + veil, 0.0, 1.0);
	} else if (kind == 2) {
		for (int i = 0; i < 3; i++) {
			float layer = float(i);
			vec2 q = p * (1.5 + layer * 0.9);
			q.y -= TIME * (0.7 + layer * 0.35);
			q.x += sin(q.y * 1.3 + layer * 2.0 + TIME * 0.5) * 0.25 + TIME * wind.x * 0.4;
			a += particles(q, 0.16 - layer * 0.03, layer * 17.0) * 0.8;
		}
		a = clamp(a, 0.0, 1.0);
		col = vec3(0.95, 0.97, 1.0) * a;
	} else if (kind == 3) {
		for (int i = 0; i < 3; i++) {
			float layer = float(i);
			vec2 q = p * (1.1 + layer * 0.8);
			q.y += TIME * (0.9 + layer * 0.5);
			q.x += sin(q.y * 0.9 + layer * 3.0 + TIME * 0.7) * 0.4 - TIME * wind.x * 0.5;
			float e = particles(q, 0.10 - layer * 0.02, layer * 23.0);
			float flicker = 0.6 + 0.4 * sin(TIME * 7.0 + hash(floor(q)) * 40.0);
			a += e * flicker;
		}
		a = clamp(a, 0.0, 1.0);
		col = mix(vec3(1.0, 0.35, 0.05), vec3(1.0, 0.85, 0.4), a) * a * 1.4;
		float heat = 0.10 * strength;
		col += vec3(0.35, 0.10, 0.02) * heat;
		a = clamp(a * 0.6 + heat * 0.3, 0.0, 1.0);
	} else if (kind == 4) {
		vec2 q = p * 0.22;
		float n = noise(q + vec2(TIME * 0.05, TIME * 0.02)) * 0.6
				+ noise(q * 2.3 - vec2(TIME * 0.04, 0.0)) * 0.3
				+ noise(q * 5.1 + vec2(0.0, TIME * 0.03)) * 0.1;
		a = smoothstep(0.35, 0.85, n) * strength * 0.9;
		col = vec3(0.82, 0.86, 0.9) * a;
	}
	COLOR = vec4(col, a);
}
