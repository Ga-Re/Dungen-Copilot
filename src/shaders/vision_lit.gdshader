shader_type canvas_item;
render_mode light_only;
// Beleuchtete Fläche der Sichtmaske. Jede Spielerfigur ist ein 2D-Licht; Wände und geschlossene
// Türen werfen Schatten (das erledigt die Engine). Hier kommt dazu:
//  - Klippen: von unten blickdicht, von oben ein toter Streifen hinter der Kante (Strahlensatz).
//  - Dunkle Szenen: Die Figur sieht weit, aber nur Beleuchtetes – plus ihre Dunkelsicht im Nahbereich.
//    Der Rotkanal der Lichtfarbe trägt dafür den Anteil der Dunkelsicht an der Reichweite.

const int MAX_CLIFF_SEGMENTS = 128;

uniform vec2 world_per_texel = vec2(4.0);
uniform int cliff_count = 0;
uniform vec4 cliff_segments[MAX_CLIFF_SEGMENTS];
uniform float cliff_factors[MAX_CLIFF_SEGMENTS];

uniform bool dark = false;
uniform sampler2D illumination : filter_linear, repeat_disable;
uniform vec2 mask_size = vec2(512.0);
uniform float far_radius = 4000.0;
// Dunkelsicht je Betrachter: xy = Position in Karten-Pixeln, z = Reichweite in Karten-Pixeln.
const int MAX_VIEWERS = 32;
uniform int viewer_count = 0;
uniform vec3 viewer_dark[MAX_VIEWERS];

float cross2(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

void light() {
	vec2 viewer = LIGHT_POSITION.xy * world_per_texel;
	vec2 point = FRAGCOORD.xy * world_per_texel;
	vec2 ray = point - viewer;
	float visible = 1.0;
	for (int i = 0; i < cliff_count; i++) {
		vec2 a = cliff_segments[i].xy;
		vec2 edge = cliff_segments[i].zw - a;
		float denom = cross2(ray, edge);
		if (abs(denom) < 0.0001) {
			continue;
		}
		vec2 to_a = a - viewer;
		float t = cross2(to_a, edge) / denom;
		float u = cross2(to_a, ray) / denom;
		if (t <= 0.0 || t >= 1.0 || u < 0.0 || u > 1.0) {
			continue;
		}
		bool viewer_above = cross2(edge, viewer - a) < 0.0;
		if (!viewer_above || t > 1.0 / (1.0 + cliff_factors[i])) {
			visible = 0.0;
			break;
		}
	}
	float seen = 1.0;
	if (dark) {
		float near_radius = 0.0;
		for (int i = 0; i < viewer_count; i++) {
			if (distance(viewer_dark[i].xy, viewer) < world_per_texel.x * 2.0) {
				near_radius = max(near_radius, viewer_dark[i].z);
			}
		}
		float near = near_radius > 1.0 ? 1.0 - smoothstep(near_radius * 0.9, near_radius, length(ray)) : 0.0;
		vec3 il = texture(illumination, FRAGCOORD.xy / mask_size).rgb;
		float lit = smoothstep(0.05, 0.2, max(il.r, max(il.g, il.b)));
		seen = max(near, lit);
	}
	// Gemessen (Godot 4.7): Auf die Maske wirkt allein der Alphakanal von LIGHT, die Farbe nicht.
	LIGHT = vec4(1.0, 1.0, 1.0, LIGHT_COLOR.a * seen * visible);
}
