class_name Token
extends Node2D
## Darstellung einer Figur auf der Karte. Die Daten liegen in `data`.
##
## Jede Figur hat zwei Gesichter: eines nur für die DM-Ansicht und eines nur für den Spieler-TV.
## So kann der TV Figuren ausblenden, die die Gruppe gerade nicht sieht, während der DM sie behält
## – und nur der DM sieht Namen, Trefferpunkte und Zustände.

var data: TokenData
var radius := 30.0

var selected := false:
	set(value):
		selected = value
		_dm_face.queue_redraw()

## Diese Figur ist in der Kampfreihenfolge gerade am Zug.
var active_turn := false:
	set(value):
		if active_turn != value:
			active_turn = value
			_redraw()

var _dm_face: _Face
var _player_face: _Face
var _vision_material: Material
var _texture: Texture2D
var _image_id := ""


func _init() -> void:
	_dm_face = _Face.new()
	_dm_face.token = self
	_dm_face.for_dm = true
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
	radius = cell_px * 0.43 * maxf(0.5, data.size_cells) if data else cell_px * 0.43
	set_meta("cell_px", cell_px)
	_redraw()


## Nach Änderungen an `data` aufrufen.
func refresh() -> void:
	if has_meta("cell_px"):
		radius = float(get_meta("cell_px")) * 0.43 * maxf(0.5, data.size_cells)
	_dm_face.modulate.a = 0.5 if data.dm_only else 1.0
	_player_face.visible = not data.dm_only
	# Spielerfiguren sehen sich selbst immer.
	_player_face.material = null if data.is_pc else _vision_material
	if data.image != _image_id:
		_image_id = data.image
		_texture = null
		var asset := Library.assets.get_item(data.image)
		if asset.get("kind", "") == "image":
			var wanted := _image_id
			Library.load_asset_texture(asset, func(texture: Texture2D) -> void:
				if is_instance_valid(self) and _image_id == wanted:
					_texture = texture
					_redraw())
	_redraw()


func _redraw() -> void:
	_dm_face.queue_redraw()
	_player_face.queue_redraw()


class _Face extends Node2D:
	var token: Token
	var for_dm := false

	func _draw() -> void:
		var d := token.data
		if d == null:
			return
		var radius := token.radius
		var font := ThemeDB.fallback_font
		if token.active_turn:
			draw_arc(Vector2.ZERO, radius * 1.22, 0.0, TAU, 64, Look.c("accent"), maxf(2.0, radius * 0.12), true)
		draw_circle(Vector2(0, radius * 0.08), radius, Color(0, 0, 0, 0.4))
		if token._texture:
			var s := radius * 2.0
			draw_texture_rect(token._texture, Rect2(-radius, -radius, s, s), false)
		else:
			draw_circle(Vector2.ZERO, radius * 0.92, d.color)
			var font_size := int(radius * 0.9)
			var text := d.name.left(1).to_upper()
			var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			var baseline := font.get_ascent(font_size) - font.get_height(font_size) * 0.5
			draw_string(font, Vector2(-text_size.x * 0.5, baseline), text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.95))
		var ring := Color(0.95, 0.85, 0.5) if d.is_pc else Color(0.1, 0.1, 0.12)
		draw_arc(Vector2.ZERO, radius * 0.92, 0.0, TAU, 48, ring, radius * 0.1, true)
		if not for_dm:
			return

		if token.selected:
			draw_arc(Vector2.ZERO, radius * 1.12, 0.0, TAU, 48, Look.c("sel"), maxf(2.0, radius * 0.08), true)
		# Trefferpunkte als Balken unter der Figur.
		var y := radius * 1.1
		if d.hp_max > 0:
			var width := radius * 1.7
			var height := maxf(4.0, radius * 0.16)
			var share := clampf(float(d.hp) / d.hp_max, 0.0, 1.0)
			draw_rect(Rect2(-width * 0.5, y, width, height), Color(0, 0, 0, 0.7))
			var bar_color := Look.c("ok") if share > 0.5 else (Look.c("warn") if share > 0.25 else Look.c("crit"))
			draw_rect(Rect2(-width * 0.5, y, width * share, height), bar_color)
			y += height
		var name_size := maxi(9, int(radius * 0.42))
		var label := d.name
		if not d.conditions.is_empty():
			label += "  (%d)" % d.conditions.size()
		var label_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size)
		var origin := Vector2(-label_size.x * 0.5, y + name_size * 1.1)
		draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, 4, Color(0, 0, 0, 0.85))
		draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, Color(1, 1, 1, 0.95))
