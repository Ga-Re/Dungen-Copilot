class_name MapView
extends Control
## Interaktive DM-Ansicht auf eine Szene: Pan/Zoom, Figuren ziehen, Nebel malen, Pings.

enum Tool { SELECT, REVEAL, HIDE, PING }

const ZOOM_MIN := 0.05
const ZOOM_MAX := 8.0

var tool := Tool.SELECT
var brush_cells := 2.0
## Liefert den aktuell auf dem TV sichtbaren Ausschnitt (Weltkoordinaten) oder ein leeres Array.
var tv_frame_provider: Callable

var scene: MapScene
var camera: Camera2D

var _viewport: SubViewport
var _panning := false
var _painting := false
var _drag_token: Token
var _drag_offset := Vector2.ZERO
var _selected: Token
var _mouse := Vector2(-1, -1)
var _needs_fit := true
var _empty_world := World2D.new()


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK

	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(container)

	_viewport = SubViewport.new()
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.canvas_cull_mask = MapScene.LAYER_SHARED | MapScene.LAYER_DM
	container.add_child(_viewport)

	camera = Camera2D.new()
	_viewport.add_child(camera)

	var overlay := _Overlay.new()
	overlay.view = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)

	resized.connect(_on_resized)
	mouse_exited.connect(func() -> void: _mouse = Vector2(-1, -1))


func set_scene(new_scene: MapScene) -> void:
	_select(null)
	_drag_token = null
	_painting = false
	scene = new_scene
	_viewport.world_2d = scene.get_world_2d() if scene else _empty_world
	camera.make_current()
	fit_map()


func selected_token() -> Token:
	return _selected if is_instance_valid(_selected) else null


func fit_map() -> void:
	if scene == null or size.x < 8.0:
		_needs_fit = true
		return
	_needs_fit = false
	camera.position = scene.map_size * 0.5
	camera.zoom = Vector2.ONE * minf(size.x / scene.map_size.x, size.y / scene.map_size.y) * 0.96


func screen_to_world(screen_pos: Vector2) -> Vector2:
	return camera.position + (screen_pos - size * 0.5) / camera.zoom.x


func world_to_screen(world_pos: Vector2) -> Vector2:
	return (world_pos - camera.position) * camera.zoom.x + size * 0.5


func view_center() -> Vector2:
	return camera.position


func _gui_input(event: InputEvent) -> void:
	if scene == null:
		return
	if event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)
	elif event is InputEventPanGesture:
		camera.position += event.delta * 14.0 / camera.zoom.x
	elif event is InputEventMagnifyGesture:
		_zoom_at(event.position, event.factor)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		var token := selected_token()
		if token:
			_select(null)
			scene.remove_token(token)
			accept_event()


func _on_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.12)
		MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / 1.12)
		MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
			_panning = event.pressed
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				_begin_action(event)
			else:
				_end_action(event)


func _begin_action(event: InputEventMouseButton) -> void:
	var world := screen_to_world(event.position)
	match tool:
		Tool.SELECT:
			var token := scene.token_at(world)
			_select(token)
			if token:
				_drag_token = token
				_drag_offset = token.position - world
				token.move_to_front()
			else:
				_panning = true
		Tool.REVEAL, Tool.HIDE:
			_painting = true
			_paint(world)
		Tool.PING:
			scene.ping(world)


func _end_action(event: InputEventMouseButton) -> void:
	if _drag_token:
		if not event.alt_pressed:
			_drag_token.position = scene.snap(_drag_token.position)
		scene.notify_token_moved(_drag_token)
		_drag_token = null
	_painting = false
	_panning = false


func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	_mouse = event.position
	if _drag_token:
		_drag_token.position = screen_to_world(event.position) + _drag_offset
		scene.notify_token_moved(_drag_token)
	elif _painting:
		_paint(screen_to_world(event.position))
	elif _panning:
		camera.position -= event.relative / camera.zoom.x


func _paint(world: Vector2) -> void:
	var radius := brush_cells * scene.cell_px
	if tool == Tool.REVEAL:
		scene.fog.reveal_circle(world, radius)
	else:
		scene.fog.hide_circle(world, radius)


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := screen_to_world(screen_pos)
	camera.zoom = Vector2.ONE * clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.position += before - screen_to_world(screen_pos)


func _select(token: Token) -> void:
	if is_instance_valid(_selected):
		_selected.selected = false
	_selected = token
	if token:
		token.selected = true


func _on_resized() -> void:
	if _needs_fit:
		fit_map()


func _draw_overlay(canvas: Control) -> void:
	if scene == null:
		return
	if tv_frame_provider.is_valid():
		var world_points: PackedVector2Array = tv_frame_provider.call()
		if world_points.size() == 4:
			var points := PackedVector2Array()
			for p in world_points:
				points.append(world_to_screen(p))
			points.append(points[0])
			var gold := Color(1.0, 0.8, 0.3, 0.9)
			canvas.draw_polyline(points, gold, 2.0, true)
			canvas.draw_string(ThemeDB.fallback_font, points[0] + Vector2(6, 18), "TV",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 14, gold)
	if (tool == Tool.REVEAL or tool == Tool.HIDE) and _mouse.x >= 0.0:
		canvas.draw_arc(_mouse, brush_cells * scene.cell_px * camera.zoom.x, 0.0, TAU, 64,
				Color(1, 1, 1, 0.8), 1.5, true)


class _Overlay extends Control:
	var view: MapView

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		view._draw_overlay(self)
