class_name DockPanel
extends VBoxContainer
## Ein Panel im Dock: eine Karte mit Kopf (Symbol, Titel, Menü) und dem Inhalt darunter.

var id := ""
var title := ""
var spec: Dictionary
var dock: DockArea
var zone: Node
var collapsed := false
var shown := true
## Das eigene Fenster, solange das Panel gelöst ist.
var window: Window

const RADIUS := 6
## So schmal wird ein eingeklapptes Panel in der unteren Zone (dort liegen Panels nebeneinander).
const FOLDED_WIDTH := 150.0

var _body: PanelContainer
var _head: PanelContainer
var _label: Label
var _chevron: TextureRect
var _menu_button: Button
var _close_button: Button
var _menu: PopupMenu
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

	# Der ganze Kopf ist die Schaltfläche: Klick klappt ein und aus, Ziehen verschiebt,
	# Rechtsklick oder der Knopf rechts öffnet das Menü. Mit Tab erreichbar.
	_head = PanelContainer.new()
	_head.mouse_filter = Control.MOUSE_FILTER_STOP
	_head.focus_mode = Control.FOCUS_ALL
	_head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_head.tooltip_text = "Klick: ein- oder ausklappen  ·  Ziehen: verschieben  ·  Rechtsklick: Menü"
	_head.gui_input.connect(_on_head_input)
	_head.focus_entered.connect(_restyle)
	_head.focus_exited.connect(_restyle)
	add_child(_head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_child(row)
	_chevron = Icons.rect("chevron_down", 14, "fg_dim")
	_chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_chevron)
	var icon := Icons.rect(spec.get("icon", "panels"), 16, "accent")
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	_label = Ui.label(title, "PanelTitle")
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.clip_text = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_label)
	_menu_button = Ui.icon_button("more", "Panel-Menü: lösen, verschieben, ausblenden", _open_menu)
	row.add_child(_menu_button)
	_close_button = Ui.icon_button("close", "Schließen und wieder andocken", dock_back)
	_close_button.visible = false
	row.add_child(_close_button)
	for b: Button in [_menu_button, _close_button]:
		b.add_theme_constant_override("icon_max_width", 16)
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW

	_body = PanelContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.clip_contents = true
	add_child(_body)
	var content: Control = spec["control"]
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Der Inhalt darf breiter sein als das Panel: Dann rollt er quer, statt die Zone aufzudrücken.
	var holder := ScrollContainer.new()
	holder.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	holder.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(holder)
	holder.add_child(content)
	_restyle()


## Kopf und Fläche als eine Karte mit runden Ecken; eingeklappt ist der Kopf die ganze Karte.
func _restyle() -> void:
	var floating := window != null
	var radius := 9 if floating else RADIUS
	var open := not collapsed or floating
	var head := Look.box(Look.c("shell"), Color.TRANSPARENT, 0)
	head.corner_radius_top_left = radius
	head.corner_radius_top_right = radius
	if not open:
		head.corner_radius_bottom_left = radius
		head.corner_radius_bottom_right = radius
	head.content_margin_left = 12 if floating else 8
	head.content_margin_right = 6 if floating else 2
	head.content_margin_top = 6 if floating else 2
	head.content_margin_bottom = 6 if floating else 2
	if _head.has_focus():
		head.border_color = Look.c("sel")
		head.set_border_width_all(2)
	_head.add_theme_stylebox_override("panel", head)
	var body := Look.box(Look.c("panel"), Color.TRANSPARENT, 0)
	body.corner_radius_bottom_left = radius
	body.corner_radius_bottom_right = radius
	_body.add_theme_stylebox_override("panel", body)
	_chevron.texture = Icons.get_icon("chevron_down" if open else "chevron_right")
	_chevron.visible = not floating
	_label.add_theme_color_override("font_color", Look.c("fg" if open else "fg_dim"))
	_menu_button.visible = not floating
	_close_button.visible = floating


# --- Menü am Kopf: alles, was sonst nur mit Ziehen ginge ---------------------------------------

func _open_menu() -> void:
	if _menu == null:
		_menu = PopupMenu.new()
		_menu.theme = Look.theme
		_menu.id_pressed.connect(_on_menu)
		add_child(_menu)
	_menu.clear()
	if window:
		_menu.add_icon_item(Icons.get_icon("dock"), "Wieder andocken", 1)
	else:
		_menu.add_icon_item(Icons.get_icon("chevron_down" if collapsed else "chevron_up"),
				"Ausklappen" if collapsed else "Einklappen", 0)
		_menu.add_icon_item(Icons.get_icon("detach"), "In eigenes Fenster lösen", 1)
	_menu.add_separator("Verschieben")
	var names := {"left": "Nach links", "right": "Nach rechts", "bottom": "Nach unten"}
	var icons := {"left": "side_left", "right": "side_right", "bottom": "side_bottom"}
	for i in DockArea.ZONES.size():
		var zone_name: String = DockArea.ZONES[i]
		_menu.add_icon_item(Icons.get_icon(icons[zone_name]), names[zone_name], 10 + i)
		if window == null and zone.zone_name == zone_name:
			_menu.set_item_disabled(_menu.item_count - 1, true)
	_menu.add_separator()
	_menu.add_icon_item(Icons.get_icon("eye_off"), "Ausblenden (zurück über „Panels“)", 2)
	for i in _menu.item_count:
		_menu.set_item_icon_max_width(i, 16)
		_menu.set_item_icon_modulate(i, Look.c("fg_dim"))
	_menu.popup(Rect2i(DisplayServer.mouse_get_position(), Vector2i.ZERO))


func _on_menu(item: int) -> void:
	match item:
		0:
			set_collapsed(not collapsed)
		1:
			if window:
				dock_back()
			else:
				detach()
		2:
			set_shown(false)
		_:
			dock_back()
			dock.move_panel(self, DockArea.ZONES[item - 10], 0, -1)
			set_collapsed(false)


## Kopf ziehen = Panel verschieben. Wer den Druck bekam, erhält auch Bewegung und Loslassen.
## Mausposition im Hauptfenster – auch wenn das Panel gerade in einem eigenen Fenster steckt.
func _pointer(event: InputEventMouse) -> Vector2:
	if window == null:
		return event.global_position
	return Vector2(DisplayServer.mouse_get_position() - dock.get_window().position)


func _on_head_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_open_menu()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = _pointer(event)
			if window:
				_grab = DisplayServer.mouse_get_position() - window.position
		else:
			if _dragging:
				_dragging = false
				dock.drag_end(self, _pointer(event))
			elif _press != Vector2.INF and window == null:
				# Losgelassen, ohne zu ziehen: ein einfacher Klick.
				set_collapsed(not collapsed)
			_press = Vector2.INF
			# Der Fokusrahmen gehört zur Tastatur; nach einem Mausklick stört er nur.
			_head.release_focus()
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
	elif event.is_action_pressed("ui_accept") and window == null:
		set_collapsed(not collapsed)
		_head.accept_event()
	elif event.is_action_pressed("ui_menu"):
		_open_menu()
		_head.accept_event()


func set_collapsed(on: bool, save := true) -> void:
	collapsed = on
	_body.visible = not on or window != null
	size_flags_vertical = Control.SIZE_FILL if on else Control.SIZE_EXPAND_FILL
	# Unten liegen Panels nebeneinander: Eingeklappt bleibt nur ein schmaler Kopf stehen.
	var sideways: bool = on and zone != null and not zone.vertical
	size_flags_horizontal = Control.SIZE_FILL if sideways else Control.SIZE_EXPAND_FILL
	custom_minimum_size.x = FOLDED_WIDTH if sideways else 0.0
	_restyle()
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
	window.content_scale_factor = get_window().content_scale_factor
	window.size = Vector2i(maxi(360, int(size.x)), maxi(320, int(size.y)))
	window.position = Vector2i(get_screen_position()) + get_window().position + Vector2i(40, 40)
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
	_restyle()
	var grip := _Grip.new()
	grip.window = window
	window.add_child(grip)
	visible = false
	zone.refresh()
	window.show()


func dock_back() -> void:
	if window == null:
		return
	_head.reparent(self, false)
	_body.reparent(self, false)
	_dragging = false
	_press = Vector2.INF
	window.queue_free()
	window = null
	_head.release_focus()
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
