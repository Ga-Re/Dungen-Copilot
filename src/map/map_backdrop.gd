class_name MapBackdrop
extends Node2D
## Zeichnet eine Karte aus der Bibliothek samt Raster. Wird von Szenen und von der
## Vorschau in der Kartenbibliothek verwendet.

var map: MapEntry
var map_size := Vector2(2800, 2100)

var grid_visible := true:
	set(value):
		grid_visible = value
		if _grid:
			_grid.visible = value

## Animierte Karten dekodieren nur, solange die Karte aktiv (sichtbar) ist.
var active := true:
	set(value):
		active = value
		if _video:
			_video.paused = not value

var _video: VideoStreamPlayer
var _grid: ColorRect
var _grid_material: ShaderMaterial


## `p_map` darf null sein (Karte fehlt in der Bibliothek): Dann erscheint eine neutrale Fläche.
func build(p_map: MapEntry) -> void:
	map = p_map
	if map == null:
		var missing := _make_rect(null)
		missing.color = Color(0.2, 0.1, 0.1)
		add_child(missing)
	else:
		map_size = map.size
		if map.kind == MapEntry.KIND_PROCEDURAL:
			add_child(_make_rect(_procedural_material()))
		elif map.kind == MapEntry.KIND_BLANK:
			var ground := _make_rect(null)
			ground.color = Color.from_string(map.params.get("color", ""), Color.DIM_GRAY)
			add_child(ground)
		elif map.kind == MapEntry.KIND_VIDEO:
			if Library.video_supported():
				_video = VideoStreamPlayer.new()
				_video.stream = Library.make_video_stream(Library.map_file_path(map))
				_video.volume_db = -80.0
				_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(_video)
			else:
				var unsupported := _make_rect(null)
				unsupported.color = Color(0.1, 0.1, 0.2)
				add_child(unsupported)
		else:
			var sprite := Sprite2D.new()
			sprite.centered = false
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			add_child(sprite)
			Library.load_map_texture(map, func(texture: Texture2D) -> void:
				if is_instance_valid(sprite):
					sprite.texture = texture)

	_grid_material = ShaderMaterial.new()
	_grid_material.shader = preload("res://src/shaders/grid.gdshader")
	_grid = _make_rect(_grid_material)
	_grid.visible = grid_visible
	add_child(_grid)
	apply_grid()


func _ready() -> void:
	if _video:
		_video.play()
		_video.paused = not active


## Übernimmt Feldgröße und Versatz aus dem MapEntry in den Raster-Shader.
func apply_grid() -> void:
	_grid_material.set_shader_parameter("map_size", map_size)
	_grid_material.set_shader_parameter("cell_px", map.cell_px if map else 70.0)
	_grid_material.set_shader_parameter("offset", map.grid_offset if map else Vector2.ZERO)


func _procedural_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/shaders/demo_map.gdshader")
	# Das Muster hängt an der ursprünglichen Feldgröße, nicht am einstellbaren Raster.
	mat.set_shader_parameter("cells", map.size / 70.0)
	for key: String in map.params:
		var value: Variant = map.params[key]
		if value is String:
			value = Color.from_string(value, Color.MAGENTA)
		mat.set_shader_parameter(key, value)
	return mat


func _make_rect(mat: Material) -> ColorRect:
	var rect := ColorRect.new()
	rect.size = map_size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = mat
	return rect
