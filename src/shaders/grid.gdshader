shader_type canvas_item;
// Quadratraster mit konstanter Linienbreite in Bildschirmpixeln (unabhängig vom Zoom).

uniform vec2 map_size = vec2(2800.0, 2100.0);
uniform float cell_px = 70.0;
uniform vec2 offset = vec2(0.0);
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.4);
uniform float thickness = 1.0;

void fragment() {
	vec2 p = (UV * map_size - offset) / cell_px;
	vec2 d = abs(fract(p - 0.5) - 0.5) / fwidth(p);
	float l = 1.0 - smoothstep(thickness * 0.5, thickness * 0.5 + 1.0, min(d.x, d.y));
	COLOR = vec4(line_color.rgb, line_color.a * l);
}
