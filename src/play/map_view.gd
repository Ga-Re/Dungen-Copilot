class_name MapView
extends PanZoomView
## Interaktive DM-Ansicht auf eine Szene: Figuren ziehen, Nebel malen, Pings.

enum Tool { SELECT, REVEAL, HIDE, PING, WALL, CLIFF, BARRIER_ERASE }

## Klick-Abstand in Bildschirmpixeln, in dem ein Klick eine Wand oder Klippe trifft.
const WALL_PICK_PX := 10.0

var tool := Tool.SELECT:
	set(value):
		_finish_wall()
		tool = value
var brush_cells := 2.0
## Höhe neu gezeichneter Klippen in Feldern.
var cliff_height_cells := 2.0
## Liefert den aktuell auf dem TV sichtbaren Ausschnitt (Weltkoordinaten) oder ein leeres Array.
var tv_frame_provider: Callable

var scene: MapScene

var _painting := false
var _drag_token: Token
var _drag_offset := Vector2.ZERO
var _selected: Token
## Punkte der Wand oder Klippe, die gerade gezeichnet wird.
var _wall_points := PackedVector2Array()


func _init() -> void:
	super()
	viewport.canvas_cull_mask = MapScene.LAYER_SHARED | MapScene.LAYER_DM

	var overlay := _Overlay.new()
	overlay.view = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)


func set_scene(new_scene: MapScene) -> void:
	_finish_wall()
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
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_DELETE, KEY_BACKSPACE:
				var token := selected_token()
				if token:
					_select(null)
					scene.remove_token(token)
					accept_event()
			KEY_ENTER, KEY_KP_ENTER:
				_finish_wall()
				accept_event()
			KEY_ESCAPE:
				_wall_points.clear()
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
		Tool.WALL, Tool.CLIFF:
			# Der erste Klick eines Doppelklicks hat den Endpunkt schon gesetzt.
			if event.double_click:
				_finish_wall()
			elif tool == Tool.CLIFF and _wall_points.is_empty() \
					and scene.flip_cliff_at(world, WALL_PICK_PX / camera.zoom.x):
				pass  # Klick auf eine bestehende Klippe dreht sie um.
			else:
				_wall_points.append(_wall_point(world, event.alt_pressed))
		Tool.BARRIER_ERASE:
			scene.remove_barrier_at(world, WALL_PICK_PX / camera.zoom.x)


func _end_action(event: InputEventMouseButton) -> void:
	if _drag_token:
		if not event.alt_pressed:
			_drag_token.position = scene.snap(_drag_token.position)
		scene.notify_token_moved(_drag_token)
		_drag_token = null
	_painting = false
	_panning = false


func _wall_point(world: Vector2, free: bool) -> Vector2:
	return world if free else scene.snap_to_lines(world)


func _finish_wall() -> void:
	if scene and _wall_points.size() >= 2:
		if tool == Tool.CLIFF:
			scene.add_cliff(_wall_points.duplicate(), cliff_height_cells)
		else:
			scene.add_wall(_wall_points.duplicate())
	_wall_points.clear()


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
	if (tool == Tool.WALL or tool == Tool.CLIFF) and mouse_pos.x >= 0.0:
		var cursor := world_to_screen(_wall_point(screen_to_world(mouse_pos), Input.is_key_pressed(KEY_ALT)))
		var preview := PackedVector2Array()
		for p in _wall_points:
			preview.append(world_to_screen(p))
		preview.append(cursor)
		if preview.size() >= 2:
			canvas.draw_polyline(preview, Color(1.0, 0.75, 0.3), 2.0, true)
		canvas.draw_circle(cursor, 4.0, Color(1.0, 0.75, 0.3))
	if (tool == Tool.REVEAL or tool == Tool.HIDE) and mouse_pos.x >= 0.0:
		canvas.draw_arc(mouse_pos, brush_cells * scene.cell_px * camera.zoom.x, 0.0, TAU, 64,
				Color(1, 1, 1, 0.8), 1.5, true)


class _Overlay extends Control:
	var view: MapView

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		view._draw_overlay(self)
