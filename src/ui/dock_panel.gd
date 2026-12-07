class_name DockPanel
extends VBoxContainer
## Ein Panel im Dock: Kopf mit Titel und Einklappen, darunter der Inhalt.
## Gelöst wird ein Panel, indem man es am Kopf aus den Zonen herauszieht.

var id := ""
var title := ""
var spec: Dictionary
var dock: DockArea
var zone: Node
var collapsed := false
var shown := true
## Das eigene Fenster, solange das Panel gelöst ist.
var window: Window
var strip_button: Button

var _body: Control
var _head: Control
var _collapse_button: Button
var _close_button: Button
## True, solange das Panel aus einer eingeklappten Leiste ausgefahren ist (siehe DockArea).
var flying := false
var _press := Vector2.INF
var _dragging := false
## Abstand der Maus zur Fensterecke, während ein eigenes Fenster am Kopf gezogen wird.
var _grab := Vector2i.ZERO


func setup(p_dock: DockArea, p_spec: Dictionary) -> void:
	dock = p_dock
	spec = p_spec
	id = spec["id"]
	title = spec["title"]
	add_theme_constant_override("separation", 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_stretch_ratio = spec.get("stretch", 1.0)

	var head := PanelContainer.new()
	var head_style := Look.box(Look.c("shell"), Color.TRANSPARENT, 0)
	head_style.content_margin_left = 8
	head_style.content_margin_right = 2
	head.add_theme_stylebox_override("panel", head_style)
	add_child(head)
	_head = head
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	head.add_child(row)
	var label := Ui.label(title, "Head")
	label.uppercase = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.mouse_default_cursor_shape = Control.CURSOR_MOVE
	label.tooltip_text = "Ziehen: Panel an eine andere Stelle, in eine andere Zone oder als neue Spalte neben eine vorhandene legen. Außerhalb loslassen: eigenes Fenster. Doppelklick: ein-/ausklappen."
	label.gui_input.connect(_on_head_input)
	row.add_child(label)
	_close_button = Ui.icon_button("close", "Schließen und wieder andocken", dock_back)
	_close_button.visible = false
	row.add_child(_close_button)
	_collapse_button = Ui.icon_button("chevron_up", "Ein- oder ausklappen", func() -> void:
		set_collapsed(not collapsed))
	row.add_child(_collapse_button)
	for b: Button in [_close_button, _collapse_button]:
		b.add_theme_constant_override("icon_max_width", 14)

	_body = PanelContainer.new()
	_body.add_theme_stylebox_override("panel", Look.box(Look.c("panel"), Color.TRANSPARENT, 0))
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.clip_contents = true
	add_child(_body)
	var content: Control = spec["control"]
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Der Inhalt darf breiter sein als das Panel: Dann rollt er quer, statt die Zone aufzudrücken.
	var holder := ScrollContainer.new()
	holder.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	holder.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(holder)
	holder.add_child(content)


## Kopf ziehen = Panel verschieben. Wer den Druck bekam, erhält auch Bewegung und Loslassen.
## Mausposition im Hauptfenster – auch wenn das Panel gerade in einem eigenen Fenster steckt.
func _pointer(event: InputEventMouse) -> Vector2:
	if window == null:
		return event.global_position
	var main := dock.get_window()
	return Vector2(DisplayServer.mouse_get_position() - main.position) / main.content_scale_factor


func _on_head_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if event.double_click and window == null:
				set_collapsed(not collapsed)
				_press = Vector2.INF
			else:
				_press = _pointer(event)
				if window:
					_grab = DisplayServer.mouse_get_position() - window.position
		else:
			if _dragging:
				_dragging = false
				dock.drag_end(self, _pointer(event))
			_press = Vector2.INF
	elif event is InputEventMouseMotion and _press != Vector2.INF:
		if not _dragging and _pointer(event).distance_to(_press) > (2.0 if window else 8.0):
			_dragging = true
		if _dragging:
			if window:
				window.position = DisplayServer.mouse_get_position() - _grab
			dock.drag_update(self, _pointer(event))
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and _dragging:
		_dragging = false
		_press = Vector2.INF
		dock.drag_cancel()


func set_collapsed(on: bool, save := true) -> void:
	collapsed = on
	_body.visible = not on or window != null or flying
	size_flags_vertical = Control.SIZE_FILL if on else Control.SIZE_EXPAND_FILL
	_collapse_button.icon = Icons.get_icon("chevron_down" if on else "chevron_up")
	if save:
		dock.save_state()


func set_shown(on: bool, save := true) -> void:
	shown = on
	visible = on and window == null
	if window:
		window.visible = on
	if zone:
		zone.refresh()
	if save:
		dock.save_state()


## Löst das Panel in ein echtes Fenster, das auch auf einen anderen Bildschirm darf.
func detach(at := Vector2i(-1, -1)) -> void:
	if window:
		return
	fly_in()
	window = Window.new()
	window.title = title
	window.theme = Look.theme
	# Ohne Titelleiste des Systems: Der Kopf des Panels ist die Kopfzeile. An ihm wird das
	# Fenster verschoben und zurück in eine Zone gezogen.
	window.borderless = true
	window.transparent = true
	window.transparent_bg = true
	window.transient = true
	window.min_size = Vector2i(220, 140)
	window.size = Vector2i(maxi(360, int(size.x)), maxi(320, int(size.y)))
	window.position = Vector2i(get_screen_position()) + Vector2i(40, 40)
	if at.x >= 0:
		window.position = at
	window.close_requested.connect(dock_back)
	dock.add_child(window)
	var background := PanelContainer.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	var frame := Look.box(Look.c("panel"), Look.c("line"), 10, 1)
	frame.set_content_margin_all(1)
	background.add_theme_stylebox_override("panel", frame)
	window.add_child(background)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	background.add_child(box)
	_head.reparent(box, false)
	_body.reparent(box, false)
	_body.visible = true
	_set_floating_look(true)
	var grip := _Grip.new()
	grip.window = window
	window.add_child(grip)
	visible = false
	zone.refresh()
	window.show()


## Im eigenen Fenster: größerer Kopf mit runden Ecken und ein Schließen-Kreuz statt der Dock-Knöpfe.
func _set_floating_look(on: bool) -> void:
	var style := Look.box(Look.c("shell"), Color.TRANSPARENT, 0)
	style.content_margin_left = 12 if on else 8
	style.content_margin_right = 6 if on else 2
	if on:
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		style.corner_radius_top_left = 9
		style.corner_radius_top_right = 9
		var body := Look.box(Look.c("panel"), Color.TRANSPARENT, 0)
		body.corner_radius_bottom_left = 9
		body.corner_radius_bottom_right = 9
		_body.add_theme_stylebox_override("panel", body)
	else:
		_body.add_theme_stylebox_override("panel", Look.box(Look.c("panel"), Color.TRANSPARENT, 0))
	_head.add_theme_stylebox_override("panel", style)
	_collapse_button.visible = not on
	_close_button.visible = on


## Hängt Kopf und Inhalt vorübergehend in die ausgefahrene Fläche des Docks.
func fly_out(holder: Control) -> void:
	if window or flying:
		return
	flying = true
	_head.reparent(holder, false)
	_body.reparent(holder, false)
	_body.visible = true
	_collapse_button.visible = false


func fly_in() -> void:
	if not flying:
		return
	flying = false
	_head.reparent(self, false)
	_body.reparent(self, false)
	_collapse_button.visible = true
	set_collapsed(collapsed, false)


func dock_back() -> void:
	if window == null:
		return
	_head.reparent(self, false)
	_body.reparent(self, false)
	_set_floating_look(false)
	_dragging = false
	_press = Vector2.INF
	window.queue_free()
	window = null
	visible = shown
	set_collapsed(collapsed, false)
	zone.refresh()


## Ecke unten rechts zum Ändern der Fenstergröße (das Fenster hat keinen Systemrahmen).
class _Grip extends Control:
	var window: Window
	var _start := Vector2i.ZERO
	var _start_size := Vector2i.ZERO
	var _dragging := false

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		offset_left = -18
		offset_top = -18
		offset_right = -2
		offset_bottom = -2
		mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE

	func _draw() -> void:
		for i in 3:
			var d := 4.0 + i * 4.0
			draw_line(Vector2(size.x - d, size.y - 1), Vector2(size.x - 1, size.y - d), Look.c("fg_faint"), 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			_start = DisplayServer.mouse_get_position()
			_start_size = window.size
		elif event is InputEventMouseMotion and _dragging:
			var wanted := _start_size + DisplayServer.mouse_get_position() - _start
			window.size = wanted.max(window.min_size)
