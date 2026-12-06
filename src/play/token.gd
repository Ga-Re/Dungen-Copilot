class_name Token
extends Node2D
## Darstellung einer Figur auf der Karte (Platzhalter-Optik). Die Daten liegen in `data`.

var data: TokenData
var radius := 30.0

var selected := false:
	set(value):
		selected = value
		queue_redraw()


func setup(token_data: TokenData, cell_px: float) -> void:
	data = token_data
	position = data.position
	set_cell_px(cell_px)
	refresh()


func set_cell_px(cell_px: float) -> void:
	radius = cell_px * 0.43
	queue_redraw()


## Nach Änderungen an `data` aufrufen.
func refresh() -> void:
	# Nur-DM-Figuren existieren ausschließlich auf dem DM-Layer – der Spieler-TV rendert sie gar nicht.
	visibility_layer = MapScene.LAYER_DM if data.dm_only else MapScene.LAYER_SHARED
	modulate.a = 0.5 if data.dm_only else 1.0
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2(0, radius * 0.08), radius, Color(0, 0, 0, 0.4))
	draw_circle(Vector2.ZERO, radius * 0.92, data.color)
	var ring := Color(0.95, 0.85, 0.5) if data.is_pc else Color(0.1, 0.1, 0.12)
	draw_arc(Vector2.ZERO, radius * 0.92, 0.0, TAU, 48, ring, radius * 0.1, true)
	if selected:
		draw_arc(Vector2.ZERO, radius * 1.12, 0.0, TAU, 48, Color.WHITE, 2.0, true)

	var font := ThemeDB.fallback_font
	var font_size := int(radius * 0.9)
	var text := data.name.left(1).to_upper()
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := font.get_ascent(font_size) - font.get_height(font_size) * 0.5
	draw_string(font, Vector2(-text_size.x * 0.5, baseline), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.95))
