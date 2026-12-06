shader_type canvas_item;
render_mode light_only;
// Fläche, auf die die Sicht-Lichter der Spielerfiguren fallen (siehe VisionLayer).
// Zusätzlich zu den Schatten der Wände rechnet light() hier die Klippen ein:
//  - Von unten blockiert eine Klippe die Sicht wie eine Wand.
//  - Von oben verdeckt die Kante unten einen Streifen, der mit dem Abstand des Betrachters zur
//    Kante wächst (Strahlensatz): Wer an der Kante steht, sieht bis ganz hinunter.

const int MAX_CLIFF_SEGMENTS = 128;

// Kartenpixel pro Texel dieses Render-Targets.
uniform vec2 world_per_texel = vec2(4.0);
uniform int cliff_count = 0;
// Je Segment: Anfang (xy) und Ende (zw) in Kartenpixeln. Bergab liegt rechts der Zeichenrichtung.
uniform vec4 cliff_segments[MAX_CLIFF_SEGMENTS];
// Je Segment: Klippenhöhe geteilt durch Augenhöhe.
uniform float cliff_factors[MAX_CLIFF_SEGMENTS];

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
		// Der Sichtstrahl trifft die Kante bei viewer + t * ray (t = 1 wäre der Bildpunkt selbst).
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
	LIGHT = vec4(LIGHT_COLOR.rgb * COLOR.rgb * LIGHT_ENERGY, LIGHT_COLOR.a) * visible;
}
