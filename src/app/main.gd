extends Control
## Hülle des DM-Fensters: Titelleiste, Arbeitsbereichs-Leiste, Ribbon, Dock-Bereich, Statusleiste.
##
## Die Leiste links zeigt alle Arbeitsbereiche dauerhaft (Cmd/Strg+1 … 8). In der Titelleiste
## stehen die Schalter für die drei Panel-Zonen und das Menü „Panels".
##
## Die Arbeitsbereiche stehen als Liste in WORKSPACES. Jeder bringt seine Ribbon-Reiter und
## Panels als Daten mit (siehe Workspace); die Hülle baut daraus Ribbon und Dock und schaltet um.

## Eine Meldung wurde ins Protokoll geschrieben.
signal message_logged(text: String)

const WORKSPACES := [
	"res://src/play/play_workspace.gd",
	"res://src/campaign/campaign_workspace.gd",
	"res://src/maps/maps_workspace.gd",
	"res://src/assets/assets_workspace.gd",
	"res://src/creatures/creatures_workspace.gd",
	"res://src/players/players_workspace.gd",
	"res://src/compendium/compendium_workspace.gd",
	"res://src/settings/settings_workspace.gd",
]

## Protokoll der Meldungen (neueste zuletzt).
var messages: Array[String] = []

var _workspaces: Array[Workspace] = []
var _current: Workspace
var _ribbon_stack: Control
var _dock_stack: Control
var _rail: VBoxContainer
var _rail_buttons: Dictionary = {}  # Arbeitsbereichs-ID -> Button
var _zone_buttons: Dictionary = {}  # Zonenname -> Button
var _document_label: Label
var _save_label: Label
var _undo_button: Button
var _redo_button: Button
var _window_menu: MenuButton
var _tv_pill: Label
var _status_left: Label
var _status_right: Label
var _message_age := 0.0


func _ready() -> void:
	theme = Look.use(Library.get_setting("skin", "dark"))
	apply_ui_scale()
	_build_shell()
	for path: String in WORKSPACES:
		if not ResourceLoader.exists(path):
			continue
		var instance: Object = load(path).new()
		if instance is Workspace:
			_add_workspace(instance)
		else:
			instance.free()
	_build_rail()
	show_workspace(Library.get_setting("workspace", "play"))

	var timer := Timer.new()
	timer.wait_time = 0.4
	timer.autostart = true
	timer.timeout.connect(_refresh_bars)
	add_child(timer)
	_refresh_bars()


## Größe der ganzen Oberfläche (Schrift, Symbole, Abstände) aus den Einstellungen.
func apply_ui_scale() -> void:
	get_window().content_scale_factor = clampf(float(Library.get_setting("ui_scale", 1.0)), 0.8, 1.6)


# --- Arbeitsbereiche ----------------------------------------------------------------------------

func workspace(id: String) -> Workspace:
	for ws in _workspaces:
		if ws.ws_id() == id:
			return ws
	return null


func show_workspace(id: String) -> void:
	var target := workspace(id)
	if target == null:
		target = _workspaces[0]
	_current = target
	for ws in _workspaces:
		ws.dock.visible = ws == target
		ws.ribbon.visible = ws == target
	for id_: String in _rail_buttons:
		(_rail_buttons[id_] as Button).set_pressed_no_signal(id_ == target.ws_id())
	Library.set_setting("workspace", target.ws_id())
	target.ws_activated()
	_refresh_bars()


func current_workspace() -> Workspace:
	return _current


## Schreibt eine Meldung in die Statusleiste und ins Protokoll.
func say(text: String) -> void:
	messages.append(text)
	if messages.size() > 300:
		messages.remove_at(0)
	_status_right.text = text
	_message_age = 0.0
	message_logged.emit(text)


func _add_workspace(ws: Workspace) -> void:
	ws.shell = self
	ws.dock = DockArea.new()
	ws.dock.layout_id = ws.ws_id()
	ws.dock.visible = false
	_dock_stack.add_child(ws.dock)
	ws.ribbon = Ribbon.new()
	ws.ribbon.visible = false
	_ribbon_stack.add_child(ws.ribbon)

	ws.dock.default_sizes.merge(ws.zone_sizes(), true)
	ws.dock.set_center(ws)
	ws.dock.set_panels(ws.build_panels())
	ws.ribbon.setup(ws.ribbon_tabs())
	ws.ribbon.tool_pressed.connect(ws.on_tool)
	ws.ribbon.tab_changed.connect(ws.on_tab)
	_workspaces.append(ws)
	ws.ws_ready()


func _process(delta: float) -> void:
	_message_age += delta
	if _message_age > 8.0 and not _status_right.text.is_empty():
		_status_right.text = ""


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not key.is_command_or_control_pressed():
		return
	var number := key.keycode - KEY_1
	if number >= 0 and number < _workspaces.size() and not key.shift_pressed and not key.alt_pressed:
		show_workspace(_workspaces[number].ws_id())
		get_viewport().set_input_as_handled()
		return
	if key.keycode != KEY_Z:
		return
	if key.shift_pressed:
		_current.redo()
	else:
		_current.undo()
	get_viewport().set_input_as_handled()
	_refresh_bars()


func _refresh_bars() -> void:
	if _current == null:
		return
	if Library.active_session:
		_document_label.text = "%s  ›  %s" % [Library.active_campaign.name, Library.active_session.name]
	elif Library.active_campaign:
		_document_label.text = Library.active_campaign.name
	else:
		_document_label.text = "Keine Kampagne geöffnet"
	_save_label.text = "speichert …" if Library.has_pending_changes() else "gespeichert"
	_undo_button.disabled = not _current.can_undo()
	_redo_button.disabled = not _current.can_redo()

	var play := workspace("play")
	var tv := "TV aus"
	var tv_color: Color = Look.c("fg_faint")
	if play and play.has_method("tv_state"):
		var state: Array = play.tv_state()
		tv = state[0]
		tv_color = Look.c(state[1])
	_tv_pill.text = "●  " + tv
	_tv_pill.add_theme_color_override("font_color", tv_color)

	var zone_names := {"left": "Linke Panels", "bottom": "Untere Panels", "right": "Rechte Panels"}
	for zone_name: String in _zone_buttons:
		var zone_button: Button = _zone_buttons[zone_name]
		var has := _current.dock.zone_has_panels(zone_name)
		zone_button.disabled = not has
		zone_button.set_pressed_no_signal(_current.dock.zone_open(zone_name))
		zone_button.tooltip_text = "%s %s" % [zone_names[zone_name], ("ausblenden" if zone_button.button_pressed else "einblenden")] \
				if has else "%s: hier liegt gerade kein Panel" % zone_names[zone_name]

	var items: Array[String] = [_current.ws_title()]
	items.append_array(_current.status_items())
	items.append("%d FPS" % Engine.get_frames_per_second())
	_status_left.text = "   ·   ".join(items)


# --- Aufbau -------------------------------------------------------------------------------------

func _build_shell() -> void:
	var background := ColorRect.new()
	background.color = Look.c("bg")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var rows := VBoxContainer.new()
	rows.set_anchors_preset(Control.PRESET_FULL_RECT)
	rows.add_theme_constant_override("separation", 0)
	add_child(rows)

	# Titelleiste: nur, was für das ganze Dokument gilt.
	var title_bar := Ui.bar("shell", 10, 3)
	rows.add_child(title_bar)
	var title_row := Ui.hbox(4)
	title_bar.add_child(title_row)
	var brand := Ui.label("DUNGEON COPILOT", "Head")
	brand.add_theme_color_override("font_color", Look.c("accent"))
	brand.add_theme_font_size_override("font_size", 15)
	title_row.add_child(brand)
	title_row.add_child(_gap(10))
	_undo_button = Ui.icon_button("undo", "Rückgängig (Cmd+Z)", func() -> void:
		_current.undo()
		_refresh_bars())
	title_row.add_child(_undo_button)
	_redo_button = Ui.icon_button("redo", "Wiederholen (Cmd+Umschalt+Z)", func() -> void:
		_current.redo()
		_refresh_bars())
	title_row.add_child(_redo_button)
	title_row.add_child(_gap(10))
	_document_label = Ui.label("")
	title_row.add_child(_document_label)
	_save_label = Ui.label("", "Hint")
	title_row.add_child(_gap(4))
	title_row.add_child(_save_label)
	title_row.add_child(Ui.spacer())
	_tv_pill = Ui.label("", "Hint")
	_tv_pill.tooltip_text = "Zustand der Spieleranzeige"
	_tv_pill.mouse_filter = Control.MOUSE_FILTER_PASS
	title_row.add_child(_tv_pill)
	title_row.add_child(_gap(10))
	for entry: Array in [["left", "side_left"], ["bottom", "side_bottom"], ["right", "side_right"]]:
		var zone_name: String = entry[0]
		var toggle := Ui.icon_button(entry[1], "", func(on: bool) -> void:
			_current.dock.set_zone_open(zone_name, on)
			_refresh_bars(), true)
		_zone_buttons[zone_name] = toggle
		title_row.add_child(toggle)
	title_row.add_child(_gap(4))
	_window_menu = MenuButton.new()
	_window_menu.text = "Panels"
	_window_menu.icon = Icons.get_icon("panels")
	_window_menu.add_theme_constant_override("icon_max_width", 18)
	_window_menu.tooltip_text = "Panels ein- und ausblenden, Anordnung zurücksetzen"
	_window_menu.flat = true
	_window_menu.theme_type_variation = "Flat"
	_window_menu.about_to_popup.connect(_fill_window_menu)
	_window_menu.get_popup().index_pressed.connect(_on_window_menu)
	_window_menu.get_popup().hide_on_checkable_item_selection = false
	title_row.add_child(_window_menu)
	rows.add_child(_edge())

	# Darunter: links die Leiste mit allen Arbeitsbereichen, rechts Ribbon und Dock des gewählten.
	var body := Ui.hbox(0)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(body)
	var rail_bar := Ui.bar("shell", 0, 6)
	body.add_child(rail_bar)
	_rail = Ui.vbox(2)
	rail_bar.add_child(_rail)
	var rail_edge := ColorRect.new()
	rail_edge.color = Look.c("edge")
	rail_edge.custom_minimum_size.x = 1
	body.add_child(rail_edge)
	var main_column := Ui.vbox(0)
	main_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(main_column)

	# Ribbon: Reiter und Werkzeuggruppen des Arbeitsbereichs.
	var ribbon_bar := Ui.bar("ribbon", 8, 4)
	main_column.add_child(ribbon_bar)
	_ribbon_stack = MarginContainer.new()
	_ribbon_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ribbon_stack.clip_contents = true
	ribbon_bar.add_child(_ribbon_stack)
	main_column.add_child(_edge())

	_dock_stack = MarginContainer.new()
	_dock_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_column.add_child(_dock_stack)
	rows.add_child(_edge())

	var status_bar := Ui.bar("shell", 10, 2)
	rows.add_child(status_bar)
	var status_row := Ui.hbox(8)
	status_bar.add_child(status_row)
	_status_left = Ui.label("", "Hint")
	status_row.add_child(_status_left)
	status_row.add_child(Ui.spacer())
	_status_right = Ui.label("", "Hint")
	_status_right.clip_text = true
	_status_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status_right)


## Ein Knopf je Arbeitsbereich, immer sichtbar; die Einstellungen stehen abgesetzt unten.
func _build_rail() -> void:
	var group := ButtonGroup.new()
	for i in _workspaces.size():
		var ws := _workspaces[i]
		var id := ws.ws_id()
		var entry := Button.new()
		entry.theme_type_variation = "RailItem"
		entry.text = ws.ws_title()
		entry.icon = Icons.get_icon(ws.ws_icon())
		entry.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		entry.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		entry.custom_minimum_size = Vector2(88, 56)
		entry.toggle_mode = true
		entry.button_group = group
		entry.tooltip_text = "%s\n%s\nCmd/Strg+%d" % [ws.ws_title(), ws.ws_description(), i + 1]
		entry.pressed.connect(show_workspace.bind(id))
		if id == "settings":
			_rail.add_child(Ui.spacer())
		_rail.add_child(entry)
		_rail_buttons[id] = entry


func _fill_window_menu() -> void:
	var popup := _window_menu.get_popup()
	popup.clear()
	var zone_labels := {"left": "Links", "right": "Rechts", "bottom": "Unten"}
	for zone_name: String in DockArea.ZONES:
		var first := true
		for panel: DockPanel in _current.dock.ordered_panels():
			if panel.zone.zone_name != zone_name:
				continue
			if first:
				popup.add_separator(zone_labels[zone_name])
				first = false
			popup.add_icon_check_item(Icons.get_icon(panel.spec.get("icon", "panels")), panel.title)
			popup.set_item_icon_max_width(popup.item_count - 1, 16)
			popup.set_item_icon_modulate(popup.item_count - 1, Look.c("fg_dim"))
			popup.set_item_checked(popup.item_count - 1, panel.shown)
			popup.set_item_metadata(popup.item_count - 1, panel.id)
	popup.add_separator()
	popup.add_icon_item(Icons.get_icon("refresh"), "Anordnung zurücksetzen")
	popup.set_item_icon_max_width(popup.item_count - 1, 16)
	popup.set_item_icon_modulate(popup.item_count - 1, Look.c("fg_dim"))
	popup.set_item_metadata(popup.item_count - 1, "")


func _on_window_menu(index: int) -> void:
	var popup := _window_menu.get_popup()
	var id: String = str(popup.get_item_metadata(index))
	if id.is_empty():
		_current.dock.reset_layout()
		popup.hide()
		return
	var panel: DockPanel = _current.dock.panels[id]
	if panel.shown:
		panel.set_shown(false)
	else:
		_current.dock.reveal(id)
	popup.set_item_checked(index, panel.shown)
	_refresh_bars()


func _gap(width: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.x = width
	return gap


func _edge() -> ColorRect:
	var edge := ColorRect.new()
	edge.color = Look.c("edge")
	edge.custom_minimum_size.y = 1
	return edge
