shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
// Licht und Dunkelheit über der Karte. `illumination` enthält alle Lichtquellen der Szene samt
// Schattenwurf. In dunklen Szenen wird alles Unbeleuchtete auf `ambient` abgedunkelt; in hellen
// Szenen bleibt nur ein leichter farbiger Schein der Lichtquellen.

uniform sampler2D illumination : filter_linear, repeat_disable;
uniform bool dark = false;
// Sichtmaske der Gruppe: Was sie per Dunkelsicht sieht, wird um `vision_boost` aufgehellt (nur TV).
uniform sampler2D vision : filter_linear, repeat_disable;
uniform float vision_boost = 0.0;
uniform float ambient = 0.12;
uniform float glow = 0.10;
uniform vec3 night_tint : source_color = vec3(0.55, 0.65, 1.0);

void fragment() {
	vec3 il = texture(illumination, UV).rgb;
	float lum = clamp(max(il.r, max(il.g, il.b)), 0.0, 1.0);
	float seen = max(lum, texture(vision, UV).r * vision_boost);
	float darken = dark ? (1.0 - ambient) * (1.0 - seen) : 0.0;
	vec3 add = il * glow * (dark ? 1.6 : 1.0);
	// Vormultipliziert: Ergebnis = add + Untergrund * (1 - darken)
	COLOR = vec4(add + night_tint * 0.02 * darken, darken);
}
