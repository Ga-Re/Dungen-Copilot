extends Control
## Hülle des DM-Fensters: Titelleiste, Ribbon, Dock-Bereich, Statusleiste.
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
]
const TV_PANEL_WIDTH := 420.0

## Protokoll der Meldungen (neueste zuletzt).
var messages: Array[String] = []

var _workspaces: Array[Workspace] = []
var _current: Workspace
var _ribbon_stack: Control
var _dock_stack: Control
var _switch_button: Button
var _switch_name: Label
var _switch_icon: TextureRect
var _switch_popup: PopupPanel
var _document_label: Label
var _save_label: Label
var _undo_button: Button
var _redo_button: Button
var _window_menu: MenuButton
var _tv_button: Button
var _title_bar: Control
## Ausfahrende Leiste unter der TV-Schaltfläche: ein Ausschnitt, in dem die Leiste herabgleitet.
var _tv_clip: Control
var _tv_sheet: PanelContainer
var _tv_box: VBoxContainer
var _tv_tween: Tween
var _settings: SettingsWindow
var _status_left: Label
var _status_right: Label
var _message_age := 0.0


func _ready() -> void:
	theme = Look.use(Library.get_setting("skin", "dark"))
	_fit_window()
	_build_shell()
	for path: String in WORKSPACES:
		if not ResourceLoader.exists(path):
			continue
		var instance: Object = load(path).new()
		if instance is Workspace:
			_add_workspace(instance)
		else:
			instance.free()
	_build_switch_popup()
	_build_tv_sheet()
	_settings = SettingsWindow.new(self)
	add_child(_settings)
	show_workspace(Library.get_setting("workspace", "play"))

	var timer := Timer.new()
	timer.wait_time = 0.4
	timer.autostart = true
	timer.timeout.connect(_refresh_bars)
	add_child(timer)
	_refresh_bars()


## Skaliert die Oberfläche und gibt dem Fenster beim Start eine dazu passende Größe.
func _fit_window() -> void:
	var window := get_window()
	var factor: float = Library.ui_scale()
	window.content_scale_factor = factor
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	var room := usable.size - Vector2i(0, 64)
	var wanted := Vector2i(Vector2(1600, 960) * factor)
	window.min_size = Vector2i(Vector2(room.min(Vector2i(Vector2(900, 560) * factor))) / factor)
	if window.mode == Window.MODE_WINDOWED and wanted != window.size:
		window.size = Vector2i(mini(wanted.x, room.x), mini(wanted.y, room.y))
		window.position = usable.position + Vector2i((usable.size.x - window.size.x) / 2, 48)


## Nach einer Änderung der Skalierung in den Einstellungen.
func apply_ui_scale() -> void:
	Library.apply_ui_scale()
	var factor: float = Library.ui_scale()
	var room := DisplayServer.screen_get_usable_rect(get_window().current_screen).size - Vector2i(0, 64)
	get_window().min_size = Vector2i(Vector2(room.min(Vector2i(Vector2(900, 560) * factor))) / factor)
	_show_tv_sheet(false)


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
	_switch_name.text = target.ws_title()
	_switch_icon.texture = Icons.get_icon(target.ws_icon())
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
	if key == null or not key.pressed or not key.is_command_or_control_pressed() or key.keycode != KEY_Z:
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
	_tv_button.text = "●  " + tv
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_tv_button.add_theme_color_override(state, tv_color)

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
	_title_bar = title_bar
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
	_tv_button = Button.new()
	_tv_button.toggle_mode = true
	_tv_button.focus_mode = Control.FOCUS_NONE
	_tv_button.tooltip_text = "Spieleranzeige: Bildschirm, Vollbild und Kalibrierung"
	_tv_button.add_theme_font_size_override("font_size", Look.FONT_SMALL)
	var pill := Look.box(Look.c("input"), Look.c("line"), 11, 1)
	pill.content_margin_left = 10
	pill.content_margin_right = 10
	pill.content_margin_top = 2
	pill.content_margin_bottom = 2
	var pill_hover: StyleBoxFlat = pill.duplicate()
	pill_hover.bg_color = Look.c("panel2")
	var pill_on: StyleBoxFlat = pill.duplicate()
	pill_on.bg_color = Look.c("sel_soft")
	pill_on.border_color = Look.c("sel")
	_tv_button.add_theme_stylebox_override("normal", pill)
	_tv_button.add_theme_stylebox_override("hover", pill_hover)
	for state in ["pressed", "hover_pressed"]:
		_tv_button.add_theme_stylebox_override(state, pill_on)
	_tv_button.toggled.connect(_show_tv_sheet)
	title_row.add_child(_tv_button)
	title_row.add_child(_gap(10))
	_window_menu = MenuButton.new()
	_window_menu.text = "Fenster"
	_window_menu.flat = true
	_window_menu.theme_type_variation = "Flat"
	_window_menu.about_to_popup.connect(_fill_window_menu)
	_window_menu.get_popup().index_pressed.connect(_on_window_menu)
	_window_menu.get_popup().hide_on_checkable_item_selection = false
	title_row.add_child(_window_menu)
	title_row.add_child(Ui.icon_button("gear", "Einstellungen", func() -> void: _settings.open()))

	# Ribbon: links der Arbeitsbereichs-Umschalter, daneben Reiter und Werkzeuggruppen.
	var ribbon_bar := Ui.bar("ribbon", 8, 4)
	rows.add_child(ribbon_bar)
	var ribbon_row := Ui.hbox(10)
	ribbon_bar.add_child(ribbon_row)
	ribbon_row.add_child(_build_switcher())
	ribbon_row.add_child(VSeparator.new())
	_ribbon_stack = MarginContainer.new()
	_ribbon_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ribbon_stack.clip_contents = true
	ribbon_row.add_child(_ribbon_stack)
	rows.add_child(_edge())

	_dock_stack = MarginContainer.new()
	_dock_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(_dock_stack)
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


func _build_switcher() -> Control:
	_switch_button = Button.new()
	_switch_button.theme_type_variation = "Flat"
	_switch_button.tooltip_text = "Arbeitsbereich wechseln"
	_switch_button.custom_minimum_size = Vector2(190, 0)
	_switch_button.pressed.connect(func() -> void:
		# get_screen_position liefert schon Bildschirmkoordinaten (samt Fensterposition).
		var below := Vector2(0, _switch_button.size.y + 4) * get_window().content_scale_factor
		_switch_popup.popup(Rect2i(Vector2i(_switch_button.get_screen_position() + below), Vector2i.ZERO)))
	var row := Ui.hbox(10)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_switch_button.add_child(row)

	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", Look.box(Look.c("accent"), Color.TRANSPARENT, 5, 0, 5))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_switch_icon = Icons.rect("cube", 22, "on_accent")
	badge.add_child(_switch_icon)
	row.add_child(badge)

	var texts := Ui.vbox(0)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var caption := Ui.label("ARBEITSBEREICH", "Hint")
	caption.add_theme_font_override("font", Look.font_head)
	caption.add_theme_font_size_override("font_size", Look.FONT_TINY)
	texts.add_child(caption)
	_switch_name = Ui.label("", "Head")
	_switch_name.add_theme_font_size_override("font_size", 18)
	_switch_name.add_theme_color_override("font_color", Look.c("fg"))
	texts.add_child(_switch_name)
	row.add_child(texts)
	row.add_child(Ui.spacer())
	var chevron := Icons.rect("chevron_down", 14)
	chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(chevron)
	row.add_child(_gap(4))
	return _switch_button


func _build_switch_popup() -> void:
	_switch_popup = PopupPanel.new()
	_switch_popup.theme = Look.theme
	add_child(_switch_popup)
	var box := Ui.vbox(2)
	_switch_popup.add_child(box)
	for ws in _workspaces:
		var entry := Button.new()
		entry.theme_type_variation = "Flat"
		entry.custom_minimum_size = Vector2(360, 50)
		var id := ws.ws_id()
		entry.pressed.connect(func() -> void:
			_switch_popup.hide()
			show_workspace(id))
		var row := Ui.hbox(12)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.add_child(row)
		var icon := Icons.rect(ws.ws_icon(), 24, "accent")
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var texts := Ui.vbox(0)
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.add_child(Ui.label(ws.ws_title()))
		texts.add_child(Ui.label(ws.ws_description(), "Hint"))
		row.add_child(texts)
		box.add_child(entry)


# --- TV-Leiste ----------------------------------------------------------------------------------

func _build_tv_sheet() -> void:
	var play := workspace("play")
	if play == null:
		_tv_button.disabled = true
		return
	_tv_clip = Control.new()
	_tv_clip.clip_contents = true
	_tv_clip.visible = false
	_tv_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tv_clip)
	_tv_sheet = PanelContainer.new()
	var style := Look.box(Look.c("shell"), Look.c("line"), 0, 1, 0)
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.border_width_top = 0
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 10
	_tv_sheet.add_theme_stylebox_override("panel", style)
	_tv_clip.add_child(_tv_sheet)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tv_sheet.add_child(scroll)
	_tv_box = play.tv_panel
	_tv_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := Ui.padded(_tv_box, 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)


## Lässt die TV-Leiste unter der Schaltfläche heraus- oder wieder hineinfahren.
func _show_tv_sheet(on: bool) -> void:
	if _tv_clip == null:
		return
	_tv_button.set_pressed_no_signal(on)
	if _tv_tween:
		_tv_tween.kill()
	if not on:
		workspace("play").tv_panel.hide_square()
		_tv_tween = create_tween()
		_tv_tween.tween_property(_tv_sheet, "position:y", -_tv_sheet.size.y - 12.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_tv_tween.tween_callback(func() -> void: _tv_clip.visible = false)
		return
	workspace("play").tv_panel.refresh()
	var top := _title_bar.global_position.y + _title_bar.size.y
	var room := size.y - top - 30.0
	var right := size.x - 8.0
	_tv_clip.position = Vector2(maxf(8.0, right - TV_PANEL_WIDTH) - 12.0, top)
	_tv_clip.size = Vector2(TV_PANEL_WIDTH + 24.0, room + 14.0)
	_tv_sheet.size = Vector2(TV_PANEL_WIDTH, room)
	_tv_sheet.position = Vector2(12.0, -room - 12.0)
	_tv_clip.visible = true
	_tv_clip.move_to_front()
	# Die Höhe ergibt sich erst, wenn die umbrechenden Texte ihre Breite kennen.
	await get_tree().process_frame
	await get_tree().process_frame
	if not _tv_button.button_pressed:
		return
	var height := minf(room, _tv_box.get_combined_minimum_size().y + 30.0)
	_tv_sheet.size.y = height
	_tv_sheet.position.y = -height - 12.0
	_tv_tween = create_tween()
	_tv_tween.tween_property(_tv_sheet, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Ein Klick neben die offene TV-Leiste oder Esc lässt sie wieder einfahren.
func _input(event: InputEvent) -> void:
	if _tv_clip == null or not _tv_button.button_pressed:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_show_tv_sheet(false)
	elif event is InputEventMouseButton and event.pressed:
		var at: Vector2 = event.position
		if not _tv_sheet.get_global_rect().has_point(at) and not _tv_button.get_global_rect().has_point(at):
			_show_tv_sheet(false)


func _fill_window_menu() -> void:
	var popup := _window_menu.get_popup()
	popup.clear()
	for panel: DockPanel in _current.dock.panels.values():
		popup.add_check_item(panel.title)
		popup.set_item_checked(popup.item_count - 1, panel.shown)
		popup.set_item_metadata(popup.item_count - 1, panel.id)
	popup.add_separator()
	popup.add_item("Anordnung zurücksetzen")
	popup.set_item_metadata(popup.item_count - 1, "")


func _on_window_menu(index: int) -> void:
	var popup := _window_menu.get_popup()
	var id: String = popup.get_item_metadata(index)
	if id.is_empty():
		_current.dock.reset_layout()
		popup.hide()
		return
	var panel: DockPanel = _current.dock.panels[id]
	panel.set_shown(not panel.shown)
	popup.set_item_checked(index, panel.shown)


func _gap(width: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.x = width
	return gap


func _edge() -> ColorRect:
	var edge := ColorRect.new()
	edge.color = Look.c("edge")
	edge.custom_minimum_size.y = 1
	return edge
