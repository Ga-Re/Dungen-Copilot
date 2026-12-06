class_name DockPanel
extends VBoxContainer
## Ein Panel im Dock: Kopf mit Titel, Einklappen und Lösen, darunter der Inhalt.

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
var _collapse_button: Button
var _detach_button: Button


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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	head.add_child(row)
	var label := Ui.label(title, "Head")
	label.uppercase = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.double_click:
			set_collapsed(not collapsed))
	row.add_child(label)
	_detach_button = Ui.icon_button("detach", "In eigenes Fenster lösen", detach)
	row.add_child(_detach_button)
	_collapse_button = Ui.icon_button("chevron_up", "Ein- oder ausklappen", func() -> void:
		set_collapsed(not collapsed))
	row.add_child(_collapse_button)
	for b: Button in [_detach_button, _collapse_button]:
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
	_body.add_child(content)


func set_collapsed(on: bool, save := true) -> void:
	collapsed = on
	_body.visible = not on or window != null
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
func detach() -> void:
	if window:
		return
	window = Window.new()
	window.title = title
	window.theme = Look.theme
	window.size = Vector2i(maxi(360, int(size.x)), maxi(320, int(size.y)))
	window.position = Vector2i(get_screen_position()) + get_window().position + Vector2i(40, 40)
	window.close_requested.connect(dock_back)
	dock.add_child(window)
	var background := PanelContainer.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	window.add_child(background)
	_body.reparent(background, false)
	_body.visible = true
	visible = false
	zone.refresh()
	window.show()


func dock_back() -> void:
	if window == null:
		return
	_body.reparent(self, false)
	window.queue_free()
	window = null
	visible = shown
	set_collapsed(collapsed, false)
	zone.refresh()
