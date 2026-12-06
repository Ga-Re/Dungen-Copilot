class_name MapView
extends PanZoomView
## Interaktive DM-Ansicht auf eine Szene: Figuren ziehen, Nebel malen, Pings.

enum Tool { SELECT, REVEAL, HIDE, PING }

var tool := Tool.SELECT
var brush_cells := 2.0
## Liefert den aktuell auf dem TV sichtbaren Ausschnitt (Weltkoordinaten) oder ein leeres Array.
var tv_frame_provider: Callable

var scene: MapScene

var _painting := false
var _drag_token: Token
var _drag_offset := Vector2.ZERO
var _selected: Token


func _init() -> void:
	super()
	viewport.canvas_cull_mask = MapScene.LAYER_SHARED | MapScene.LAYER_DM

	var overlay := _Overlay.new()
	overlay.view = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)


func set_scene(new_scene: MapScene) -> void:
	_select(null)
	_drag_token = null
	_painting = false
	scene = new_scene
	set_world(scene.get_world_2d() if scene else null)
	fit_map()


func fit_map() -> void:
	if scene:
		fit(scene.map_size)


func selected_token() -> Token:
	return _selected if is_instance_valid(_selected) else null


func _view_input(event: InputEvent) -> void:
	if scene == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_action(event)
		else:
			_end_action(event)
	elif event is InputEventMouseMotion:
		if _drag_token:
			_drag_token.position = screen_to_world(event.position) + _drag_offset
			scene.notify_token_moved(_drag_token)
		elif _painting:
			_paint(screen_to_world(event.position))
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		var token := selected_token()
		if token:
			_select(null)
			scene.remove_token(token)
			accept_event()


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


func _paint(world: Vector2) -> void:
	var radius := brush_cells * scene.cell_px
	if tool == Tool.REVEAL:
		scene.fog.reveal_circle(world, radius)
	else:
		scene.fog.hide_circle(world, radius)


func _select(token: Token) -> void:
	if is_instance_valid(_selected):
		_selected.selected = false
	_selected = token
	if token:
		token.selected = true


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
	if (tool == Tool.REVEAL or tool == Tool.HIDE) and mouse_pos.x >= 0.0:
		canvas.draw_arc(mouse_pos, brush_cells * scene.cell_px * camera.zoom.x, 0.0, TAU, 64,
				Color(1, 1, 1, 0.8), 1.5, true)


class _Overlay extends Control:
	var view: MapView

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		view._draw_overlay(self)
