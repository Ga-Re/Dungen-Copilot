class_name PlayerWindow
extends Window
## Eigenes Betriebssystem-Fenster für den Spieler-TV.
##
## Rendert die World2D der Live-Szene mit eigener Kamera und eigener Cull-Maske
## (kein DM-Layer, dafür deckender Nebel). Läuft im selben Prozess wie das DM-Fenster –
## es gibt keinen Netzwerk- oder Sync-Code, beide Fenster sehen schlicht dieselben Nodes.

signal closed

var camera: Camera2D
var scene: MapScene
var blackout := false

var _fit := true
var _empty_world := World2D.new()
var _shade: ColorRect
var _standby: Label
var _tween: Tween


func _init() -> void:
	title = "Dungeon Copilot – Spieleranzeige"
	visible = false
	size = Vector2i(1280, 720)
	canvas_cull_mask = MapScene.LAYER_SHARED | MapScene.LAYER_PLAYERS
	world_2d = _empty_world

	camera = Camera2D.new()
	camera.ignore_rotation = false
	add_child(camera)

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	_standby = Label.new()
	_standby.text = "Dungeon Copilot"
	_standby.set_anchors_preset(Control.PRESET_FULL_RECT)
	_standby.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_standby.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_standby.add_theme_font_size_override("font_size", 42)
	_standby.modulate = Color(1, 1, 1, 0.25)
	layer.add_child(_standby)

	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_shade)

	close_requested.connect(close)
	size_changed.connect(_on_size_changed)
	window_input.connect(_on_window_input)


func open(screen: int, fullscreen: bool) -> void:
	hide()
	mode = Window.MODE_WINDOWED
	initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_OTHER_SCREEN
	current_screen = screen
	size = Vector2i(1280, 720)
	show()
	if fullscreen:
		mode = Window.MODE_FULLSCREEN
	camera.make_current()
	_refit()


func close() -> void:
	mode = Window.MODE_WINDOWED
	hide()
	closed.emit()


func set_scene(new_scene: MapScene) -> void:
	if new_scene == scene:
		return
	scene = new_scene
	if not visible or blackout:
		_apply_scene()
		return
	_restart_tween()
	_tween.tween_property(_shade, "color:a", 1.0, 0.3)
	_tween.tween_callback(_apply_scene)
	_tween.tween_property(_shade, "color:a", 0.0, 0.45)


## Schaltet sofort und ohne Überblendung auf Standby (wenn die Live-Szene entladen wird).
func clear() -> void:
	if _tween:
		_tween.kill()
	scene = null
	_apply_scene()
	_shade.color.a = 1.0 if blackout else 0.0


func set_blackout(on: bool) -> void:
	blackout = on
	_restart_tween()
	_tween.tween_property(_shade, "color:a", 1.0 if on else 0.0, 0.35)


func fit_map() -> void:
	_fit = true
	_refit()


func zoom_by(factor: float) -> void:
	_fit = false
	camera.zoom = (camera.zoom * factor).clampf(0.02, 20.0)


func center_on(world_pos: Vector2) -> void:
	_fit = false
	camera.position = world_pos


func rotate_cw() -> void:
	camera.rotation = fposmod(camera.rotation + PI * 0.5, TAU)
	_refit()


## Zoomt so, dass ein Rasterfeld auf dem TV physisch genau 1 Zoll groß ist.
func calibrate_inch(diagonal_inch: float) -> void:
	if scene == null or diagonal_inch <= 0.0:
		return
	var ppi := Vector2(DisplayServer.screen_get_size(current_screen)).length() / diagonal_inch
	_fit = false
	camera.zoom = Vector2.ONE * (ppi / scene.cell_px)


## Der auf dem TV sichtbare Ausschnitt in Weltkoordinaten (für den Rahmen in der DM-Ansicht).
func get_view_polygon() -> PackedVector2Array:
	var half := Vector2(size) * 0.5 / camera.zoom.x
	var points := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		points.append(camera.position + (corner * half).rotated(camera.rotation))
	return points


func _apply_scene() -> void:
	world_2d = scene.get_world_2d() if scene else _empty_world
	_standby.visible = scene == null
	fit_map()


func _refit() -> void:
	if not _fit or scene == null:
		return
	var view := Vector2(size)
	if absf(sin(camera.rotation)) > 0.5:
		view = Vector2(view.y, view.x)
	camera.position = scene.map_size * 0.5
	camera.zoom = Vector2.ONE * minf(view.x / scene.map_size.x, view.y / scene.map_size.y)


func _restart_tween() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()


func _on_size_changed() -> void:
	_refit()


func _on_window_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		mode = Window.MODE_WINDOWED
