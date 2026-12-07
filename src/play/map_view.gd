class_name MapView
extends PanZoomView
## Interaktive DM-Ansicht auf eine Szene: auswählen und ziehen, Nebel malen, messen,
## Wände, Klippen und Türen zeichnen, Assets und Kreaturen platzieren.

## Die Auswahl (Token, PlacedObject oder null) hat sich geändert.
signal selection_changed

enum Tool { SELECT, REVEAL, HIDE, PING, MEASURE, WALL, CLIFF, DOOR, BARRIER_ERASE, PLACE }

## Klick-Abstand in Bildschirmpixeln, in dem ein Klick eine Wand, Klippe oder Tür trifft.
const PICK_PX := 10.0

var tool := Tool.SELECT:
	set(value):
		_finish_chain()
		_measuring = false
		tool = value
var brush_cells := 2.0
## Höhe neu gezeichneter Klippen in Feldern.
var cliff_height_cells := 2.0
## Einrasten am Raster (Alt kehrt es für einen Klick um).
var snap_enabled := true
## Was das Werkzeug „Platzieren" setzt: {"kind": "asset"|"creature"|"character", "data": Dictionary}
var place_payload: Dictionary = {}
## Liefert den aktuell auf dem TV sichtbaren Ausschnitt (Weltkoordinaten) oder ein leeres Array.
var tv_frame_provider: Callable

var scene: MapScene

var _painting := false
var _dragging: Node2D
var _drag_offset := Vector2.ZERO
var _drag_checkpointed := false
var _selected: Node2D
## Punkte der Wand, Klippe oder Tür, die gerade gezeichnet wird.
var _chain := PackedVector2Array()
var _measuring := false
var _measure_from := Vector2.ZERO
var _measure_to := Vector2.ZERO


func _init() -> void:
	super()
	viewport.canvas_cull_mask = MapScene.LAYER_SHARED | MapScene.LAYER_DM

	var overlay := _Overlay.new()
	overlay.view = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)


func set_scene(new_scene: MapScene) -> void:
	_finish_chain()
	if scene and scene.rebuilt.is_connected(_on_scene_rebuilt):
		scene.rebuilt.disconnect(_on_scene_rebuilt)
	select(null)
	_dragging = null
	_painting = false
	scene = new_scene
	if scene:
		scene.rebuilt.connect(_on_scene_rebuilt)
	set_world(scene.get_world_2d() if scene else null)
	fit_map()


func fit_map() -> void:
	if scene:
		fit(scene.map_size)


func selection() -> Node2D:
	return _selected if is_instance_valid(_selected) and not _selected.is_queued_for_deletion() else null


func selected_token() -> Token:
	return selection() as Token


func selected_object() -> PlacedObject:
	return selection() as PlacedObject


func select(node: Node2D) -> void:
	var previous := selection()
	if previous == node:
		return
	if previous:
		previous.set("selected", false)
	_selected = node
	if node:
		node.set("selected", true)
	selection_changed.emit()


func delete_selection() -> void:
	var node := selection()
	if node == null or scene == null:
		return
	select(null)
	if node is Token:
		scene.remove_token(node)
	elif node is PlacedObject:
		scene.remove_object(node)


func _on_scene_rebuilt() -> void:
	_selected = null
	_dragging = null
	selection_changed.emit()


func _view_input(event: InputEvent) -> void:
	if scene == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_action(event)
		else:
			_end_action(event)
	elif event is InputEventMouseMotion:
		var world := screen_to_world(event.position)
		if _dragging:
			if not _drag_checkpointed:
				scene.checkpoint()
				_drag_checkpointed = true
			_dragging.position = world + _drag_offset
			if _dragging is Token:
				scene.notify_token_moved(_dragging)
			else:
				(_dragging as PlacedObject).data.position = _dragging.position
				scene.object_changed(_dragging, false)
		elif _painting:
			_paint(world)
		elif _measuring:
			_measure_to = _point(world, event.alt_pressed, true)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_DELETE, KEY_BACKSPACE:
				delete_selection()
				accept_event()
			KEY_ENTER, KEY_KP_ENTER:
				_finish_chain()
				accept_event()
			KEY_ESCAPE:
				_chain.clear()
				_measuring = false
				accept_event()
			KEY_R:
				var object := selected_object()
				if object:
					scene.checkpoint()
					object.data.rotation = fposmod(object.data.rotation + (-45.0 if event.shift_pressed else 45.0), 360.0)
					scene.object_changed(object)
					selection_changed.emit()
					accept_event()


func _begin_action(event: InputEventMouseButton) -> void:
	var world := screen_to_world(event.position)
	var tolerance := PICK_PX / camera.zoom.x
	match tool:
		Tool.SELECT:
			var hit: Node2D = scene.token_at(world)
			if hit == null:
				hit = scene.object_at(world)
			if hit == null and scene.toggle_door_at(world, tolerance):
				return
			select(hit)
			if hit:
				_dragging = hit
				_drag_offset = hit.position - world
				_drag_checkpointed = false
				if hit is Token:
					hit.move_to_front()
			else:
				_panning = true
		Tool.REVEAL, Tool.HIDE:
			_painting = true
			_paint(world)
		Tool.PING:
			scene.ping(world)
		Tool.MEASURE:
			_measuring = true
			_measure_from = _point(world, event.alt_pressed, true)
			_measure_to = _measure_from
		Tool.WALL, Tool.CLIFF:
			# Der erste Klick eines Doppelklicks hat den Endpunkt schon gesetzt.
			if event.double_click:
				_finish_chain()
			elif tool == Tool.CLIFF and _chain.is_empty() and scene.flip_cliff_at(world, tolerance):
				pass  # Klick auf eine bestehende Klippe dreht sie um.
			else:
				_chain.append(_point(world, event.alt_pressed))
		Tool.DOOR:
			if _chain.is_empty() and scene.toggle_door_at(world, tolerance):
				return
			_chain.append(_point(world, event.alt_pressed))
			if _chain.size() == 2:
				scene.add_door(_chain[0], _chain[1])
				_chain.clear()
		Tool.BARRIER_ERASE:
			scene.remove_barrier_at(world, tolerance)
		Tool.PLACE:
			_place(world, event.alt_pressed)


func _end_action(event: InputEventMouseButton) -> void:
	if _dragging:
		if _drag_checkpointed:
			var snapping := snap_enabled != event.alt_pressed
			if _dragging is Token:
				if snapping:
					_dragging.position = scene.snap(_dragging.position, (_dragging as Token).data.size_cells)
				scene.notify_token_moved(_dragging)
				scene.changed.emit()
			else:
				if snapping:
					_dragging.position = scene.snap_to_lines(_dragging.position)
				(_dragging as PlacedObject).data.position = _dragging.position
				scene.object_changed(_dragging)
		_dragging = null
	_painting = false
	_panning = false
	_measuring = false


func _place(world: Vector2, alt: bool) -> void:
	var payload_data: Dictionary = place_payload.get("data", {})
	if payload_data.is_empty():
		return
	match place_payload.get("kind", ""):
		"asset":
			select(scene.add_object(payload_data, _point(world, alt)))
		"creature":
			select(scene.add_creature_token(payload_data, world))
		"character":
			select(scene.add_character_token(payload_data, world))


## Rastet einen Punkt ein, wenn Einrasten an ist (Alt kehrt das um).
func _point(world: Vector2, alt: bool, to_center := false) -> Vector2:
	if snap_enabled == alt:
		return world
	return scene.snap(world) if to_center else scene.snap_to_lines(world)


func _finish_chain() -> void:
	if scene and _chain.size() >= 2:
		if tool == Tool.CLIFF:
			scene.add_cliff(_chain.duplicate(), cliff_height_cells)
		elif tool == Tool.WALL:
			scene.add_wall(_chain.duplicate())
	_chain.clear()


func _paint(world: Vector2) -> void:
	var radius := brush_cells * scene.cell_px
	if tool == Tool.REVEAL:
		scene.fog.reveal_circle(world, radius)
	else:
		scene.fog.hide_circle(world, radius)


func _draw_overlay(canvas: Control) -> void:
	if scene == null:
		return
	var font := Look.font_ui
	var accent := Look.c("accent")
	if tv_frame_provider.is_valid():
		var world_points: PackedVector2Array = tv_frame_provider.call()
		if world_points.size() == 4:
			var points := PackedVector2Array()
			for p in world_points:
				points.append(world_to_screen(p))
			points.append(points[0])
			canvas.draw_polyline(points, accent, 2.0, true)
			_draw_tag(canvas, points[0] + Vector2(4, 4), "TV", accent)
	var hovering := mouse_pos.x >= 0.0
	if tool in [Tool.WALL, Tool.CLIFF, Tool.DOOR] and hovering:
		var cursor := world_to_screen(_point(screen_to_world(mouse_pos), Input.is_key_pressed(KEY_ALT)))
		var preview := PackedVector2Array()
		for p in _chain:
			preview.append(world_to_screen(p))
		preview.append(cursor)
		if preview.size() >= 2:
			canvas.draw_polyline(preview, accent, 2.0, true)
		canvas.draw_circle(cursor, 4.0, accent)
	if tool in [Tool.REVEAL, Tool.HIDE] and hovering:
		canvas.draw_arc(mouse_pos, brush_cells * scene.cell_px * camera.zoom.x, 0.0, TAU, 64,
				Color(1, 1, 1, 0.8), 1.5, true)
	if tool == Tool.PLACE and hovering and not place_payload.is_empty():
		var cursor := mouse_pos
		canvas.draw_arc(cursor, 6.0, 0.0, TAU, 24, accent, 2.0, true)
		_draw_tag(canvas, cursor + Vector2(12, 8), "Platzieren: " + String(place_payload["data"].get("name", "")), Look.c("fg"))
	if _measuring:
		var a := world_to_screen(_measure_from)
		var b := world_to_screen(_measure_to)
		canvas.draw_line(a, b, accent, 2.0, true)
		canvas.draw_circle(a, 4.0, accent)
		canvas.draw_circle(b, 4.0, accent)
		var cells := _measure_from.distance_to(_measure_to) / scene.cell_px
		_draw_tag(canvas, b + Vector2(12, -10), "%s Felder  ·  %d ft  ·  %s m" % [
				str(snappedf(cells, 0.1)), roundi(cells * 5.0), str(snappedf(cells * 1.5, 0.1))], Look.c("fg"))
	if font == null:
		return


## Text über der Arbeitsfläche bekommt einen Schleier, damit er auf jeder Karte lesbar ist.
func _draw_tag(canvas: Control, pos: Vector2, text: String, color: Color) -> void:
	var font := Look.font_ui
	var font_size := Look.FONT_SMALL
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	canvas.draw_style_box(Look.box(Look.c("overlay"), Color.TRANSPARENT, 3), Rect2(pos, text_size + Vector2(12, 6)))
	canvas.draw_string(font, pos + Vector2(6, 3 + font.get_ascent(font_size)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


class _Overlay extends Control:
	var view: MapView

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		view._draw_overlay(self)
