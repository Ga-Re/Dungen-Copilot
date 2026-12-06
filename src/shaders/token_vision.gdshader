shader_type canvas_item;
// Blendet eine Figur auf dem Spieler-TV aus, wenn ihr Standpunkt gerade von keiner
// Spielerfigur gesehen wird. Die Sichtmaske wird einmal pro Figur im Vertex-Shader gelesen.

uniform sampler2D vision : filter_linear, repeat_disable;
uniform vec2 map_size = vec2(2800.0, 2100.0);
uniform bool enabled = true;

varying float seen;

void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	seen = enabled ? smoothstep(0.2, 0.6, textureLod(vision, world / map_size, 0.0).r) : 1.0;
}

void fragment() {
	COLOR.a *= seen;
}
