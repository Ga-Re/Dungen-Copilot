shader_type canvas_item;
// Quadratraster mit konstanter Linienbreite in Bildschirmpixeln (unabhängig vom Zoom).

uniform vec2 cells = vec2(40.0, 30.0);
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.4);
uniform float thickness = 1.0;

void fragment() {
	vec2 p = UV * cells;
	vec2 d = abs(fract(p - 0.5) - 0.5) / fwidth(p);
	float l = 1.0 - smoothstep(thickness * 0.5, thickness * 0.5 + 1.0, min(d.x, d.y));
	COLOR = vec4(line_color.rgb, line_color.a * l);
}
