class_name Token
extends Node2D
## Darstellung einer Figur auf der Karte (Platzhalter-Optik). Die Daten liegen in `data`.
##
## Jede Figur hat zwei Gesichter: eines nur für die DM-Ansicht und eines nur für den Spieler-TV.
## So kann der TV Figuren ausblenden, die die Gruppe gerade nicht sieht, während der DM sie behält.

var data: TokenData
var radius := 30.0

var selected := false:
	set(value):
		selected = value
		_dm_face.queue_redraw()

var _dm_face: _Face
var _player_face: _Face
var _vision_material: Material


func _init() -> void:
	_dm_face = _Face.new()
	_dm_face.token = self
	_dm_face.shows_selection = true
	_dm_face.visibility_layer = MapScene.LAYER_DM
	add_child(_dm_face)

	_player_face = _Face.new()
	_player_face.token = self
	_player_face.visibility_layer = MapScene.LAYER_PLAYERS
	add_child(_player_face)


## `vision_material` blendet das Spieler-Gesicht außerhalb der Sicht der Gruppe aus.
func setup(token_data: TokenData, cell_px: float, vision_material: Material) -> void:
	data = token_data
	_vision_material = vision_material
	position = data.position
	set_cell_px(cell_px)
	refresh()


func set_cell_px(cell_px: float) -> void:
	radius = cell_px * 0.43
	_redraw()


## Nach Änderungen an `data` aufrufen.
func refresh() -> void:
	_dm_face.modulate.a = 0.5 if data.dm_only else 1.0
	_player_face.visible = not data.dm_only
	# Spielerfiguren sehen sich selbst immer.
	_player_face.material = null if data.is_pc else _vision_material
	_redraw()


func _redraw() -> void:
	_dm_face.queue_redraw()
	_player_face.queue_redraw()


class _Face extends Node2D:
	var token: Token
	var shows_selection := false

	func _draw() -> void:
		if token.data == null:
			return
		var radius := token.radius
		draw_circle(Vector2(0, radius * 0.08), radius, Color(0, 0, 0, 0.4))
		draw_circle(Vector2.ZERO, radius * 0.92, token.data.color)
		var ring := Color(0.95, 0.85, 0.5) if token.data.is_pc else Color(0.1, 0.1, 0.12)
		draw_arc(Vector2.ZERO, radius * 0.92, 0.0, TAU, 48, ring, radius * 0.1, true)
		if shows_selection and token.selected:
			draw_arc(Vector2.ZERO, radius * 1.12, 0.0, TAU, 48, Color.WHITE, 2.0, true)

		var font := ThemeDB.fallback_font
		var font_size := int(radius * 0.9)
		var text := token.data.name.left(1).to_upper()
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline := font.get_ascent(font_size) - font.get_height(font_size) * 0.5
		draw_string(font, Vector2(-text_size.x * 0.5, baseline), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.95))
