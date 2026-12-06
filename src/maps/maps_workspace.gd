extends HBoxContainer
## Arbeitsbereich „Karten": die globale Kartenbibliothek.
## Links alle Karten als Kacheln, rechts Vorschau und Einstellungen der gewählten Karte
## (Name, Raster ausrichten, Szene daraus anlegen, löschen).

## Aus der gewählten Karte wurde eine Szene in der aktiven Session angelegt.
signal play_requested

var _list: ItemList
var _search: LineEdit
var _empty_hint: Label
var _details: Control
var _preview: PanZoomView
var _backdrop: MapBackdrop
var _name_edit: LineEdit
var _cell_spin: SpinBox
var _columns_spin: SpinBox
var _offset_x_spin: SpinBox
var _offset_y_spin: SpinBox
var _info: Label
var _scene_button: Button
var _confirm: ConfirmationDialog
var _file_dialog: FileDialog

var _selected: MapEntry
## True, während die Felder programmatisch gefüllt werden (verhindert Rückkopplung).
var _filling := false


func _ready() -> void:
	name = "MapsWorkspace"
	_build_ui()
	Library.maps_changed.connect(_refresh_list)
	Library.active_session_changed.connect(_update_info)
	get_window().files_dropped.connect(_on_files_dropped)
	visibility_changed.connect(_update_info)
	_refresh_list()


# --- Liste ----------------------------------------------------------------------------------

func _refresh_list() -> void:
	var filter := _search.text.strip_edges().to_lower()
	var entries: Array = Library.maps.values()
	entries.sort_custom(func(a: MapEntry, b: MapEntry) -> bool:
		return a.name.naturalnocasecmp_to(b.name) < 0)

	_list.clear()
	for map: MapEntry in entries:
		if not filter.is_empty() and not map.name.to_lower().contains(filter):
			continue
		var index := _list.add_item(map.name)
		_list.set_item_metadata(index, map.id)
		if map == _selected:
			_list.select(index)
		Library.load_thumbnail(map, _set_thumbnail.bind(map.id))

	if _selected and not Library.maps.has(_selected.id):
		_select(null)
	_empty_hint.visible = Library.maps.is_empty()


func _set_thumbnail(texture: Texture2D, map_id: String) -> void:
	var index := _index_of(map_id)
	if index >= 0:
		_list.set_item_icon(index, texture)


func _index_of(map_id: String) -> int:
	for i in _list.item_count:
		if _list.get_item_metadata(i) == map_id:
			return i
	return -1


# --- Details --------------------------------------------------------------------------------

func _select(map: MapEntry) -> void:
	_selected = map
	_details.visible = map != null
	if _backdrop:
		_backdrop.queue_free()
		_backdrop = null
	if map == null:
		return

	_backdrop = MapBackdrop.new()
	_backdrop.build(map)
	_preview.viewport.add_child(_backdrop)
	_preview.fit(map.size)

	_filling = true
	_name_edit.text = map.name
	_cell_spin.value = map.cell_px
	_columns_spin.value = map.size.x / map.cell_px
	_offset_x_spin.value = map.grid_offset.x
	_offset_y_spin.value = map.grid_offset.y
	_filling = false
	_update_info()


func _update_info() -> void:
	if _backdrop:
		_backdrop.active = is_visible_in_tree()
	if _selected == null or not is_visible_in_tree():
		return
	var map := _selected
	var cells := map.size / map.cell_px
	var kind := "Bild (%s)" % map.file
	if map.kind == MapEntry.KIND_PROCEDURAL:
		kind = "Prozedurale Demo-Karte"
	elif map.kind == MapEntry.KIND_VIDEO:
		kind = "Animierte Karte (%s)" % map.file
	var used := Library.count_scenes_using(map.id)
	_info.text = "%d × %d px   ·   %s × %s Felder\n%s\n%s" % [
		map.size.x, map.size.y, _trim(cells.x), _trim(cells.y), kind,
		"In keiner Szene verwendet" if used == 0 else "In %d Szene%s verwendet" % [used, "" if used == 1 else "n"]]
	var session := Library.active_session
	_scene_button.disabled = session == null
	_scene_button.text = "Szene in „%s“ anlegen" % session.name if session else "Keine Session aktiv"


func _trim(value: float) -> String:
	return str(snappedf(value, 0.01)).trim_suffix(".0")


func _apply_name() -> void:
	if _selected == null:
		return
	var new_name := _name_edit.text.strip_edges()
	if new_name.is_empty() or new_name == _selected.name:
		_name_edit.text = _selected.name
		return
	_selected.name = new_name
	Library.touch_map(_selected)
	_refresh_list()


func _on_cell_changed(value: float) -> void:
	if _filling or _selected == null:
		return
	_selected.cell_px = value
	_filling = true
	_columns_spin.value = _selected.size.x / value
	_filling = false
	_grid_edited()


func _on_columns_changed(value: float) -> void:
	if _filling or _selected == null:
		return
	_selected.cell_px = _selected.size.x / value
	_filling = true
	_cell_spin.value = _selected.cell_px
	_filling = false
	_grid_edited()


func _on_offset_changed(_value: float) -> void:
	if _filling or _selected == null:
		return
	_selected.grid_offset = Vector2(_offset_x_spin.value, _offset_y_spin.value)
	_grid_edited()


func _grid_edited() -> void:
	_backdrop.apply_grid()
	Library.touch_map(_selected)
	_update_info()


func _create_scene() -> void:
	if _selected == null or Library.active_session == null:
		return
	Library.create_scene(Library.active_campaign, Library.active_session, _selected, _selected.name)
	play_requested.emit()


func _ask_delete() -> void:
	if _selected == null:
		return
	var used := Library.count_scenes_using(_selected.id)
	_confirm.dialog_text = "Karte „%s“ aus der Bibliothek löschen?" % _selected.name
	if used > 0:
		_confirm.dialog_text += "\n\nSie wird in %d Szene%s verwendet. Diese bleiben erhalten,\nzeigen dann aber nur noch eine leere Fläche." % [used, "" if used == 1 else "n"]
	_confirm.dialog_text += "\n\nDie Dateien landen im Papierkorb."
	_confirm.popup_centered()


func _delete_confirmed() -> void:
	if _selected:
		var map := _selected
		_select(null)
		Library.delete_map(map)


# --- Import ---------------------------------------------------------------------------------

func _on_files_dropped(files: PackedStringArray) -> void:
	if is_visible_in_tree():
		_import(files)


func _import(files: PackedStringArray) -> void:
	for path in files:
		if Library.is_importable(path):
			Library.import_map(path, _on_imported)


func _on_imported(map: MapEntry) -> void:
	if map == null:
		return
	_search.text = ""
	_select(map)
	_refresh_list()
	_list.ensure_current_is_visible()


# --- UI-Aufbau ------------------------------------------------------------------------------

func _build_ui() -> void:
	add_theme_constant_override("separation", 0)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	add_child(left)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	left.add_child(margin)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	margin.add_child(bar)
	bar.add_child(_button("Karten importieren …", func() -> void: _file_dialog.popup_centered_ratio(0.6)))
	_search = LineEdit.new()
	_search.placeholder_text = "Suchen"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.x = 260
	_search.text_changed.connect(func(_text: String) -> void: _refresh_list())
	bar.add_child(_search)

	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.icon_mode = ItemList.ICON_MODE_TOP
	_list.fixed_icon_size = Vector2i(208, 140)
	_list.fixed_column_width = 216
	_list.max_columns = 0
	_list.same_column_width = true
	_list.max_text_lines = 2
	_list.item_selected.connect(func(index: int) -> void:
		_select(Library.get_map(_list.get_item_metadata(index))))
	left.add_child(_list)

	_empty_hint = Label.new()
	_empty_hint.text = "Noch keine Karten. Bilder oder Videos hierher ziehen oder „Karten importieren …“ wählen."
	_empty_hint.modulate = Color(1, 1, 1, 0.5)
	_empty_hint.set_anchors_preset(Control.PRESET_CENTER)
	_list.add_child(_empty_hint)

	add_child(_build_details())

	_confirm = ConfirmationDialog.new()
	_confirm.title = "Karte löschen"
	_confirm.ok_button_text = "Löschen"
	_confirm.cancel_button_text = "Abbrechen"
	_confirm.confirmed.connect(_delete_confirmed)
	add_child(_confirm)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.use_native_dialog = true
	_file_dialog.filters = PackedStringArray([Library.import_filter()])
	_file_dialog.files_selected.connect(_import)
	add_child(_file_dialog)


func _build_details() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 420
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.105, 0.13)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)

	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 8)
	_details.visible = false
	panel.add_child(_details)

	_preview = PanZoomView.new()
	_preview.drag_pans = true
	_preview.custom_minimum_size.y = 300
	_details.add_child(_preview)

	_details.add_child(_heading("Name"))
	_name_edit = LineEdit.new()
	_name_edit.text_submitted.connect(func(_text: String) -> void: _apply_name())
	_name_edit.focus_exited.connect(_apply_name)
	_details.add_child(_name_edit)

	_details.add_child(_heading("Raster"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	_details.add_child(grid)
	_cell_spin = _spin(grid, "Feldgröße", 8.0, 1000.0, 0.01, " px", _on_cell_changed)
	_columns_spin = _spin(grid, "Felder in der Breite", 1.0, 1000.0, 0.01, "", _on_columns_changed)
	_offset_x_spin = _spin(grid, "Versatz X", -500.0, 500.0, 0.5, " px", _on_offset_changed)
	_offset_y_spin = _spin(grid, "Versatz Y", -500.0, 500.0, 0.5, " px", _on_offset_changed)
	var hint := Label.new()
	hint.text = "Feldgröße oder Felderanzahl einstellen, bis das Raster auf der Karte sitzt. In der Vorschau zoomen und ziehen, um genau hinzusehen."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(1, 1, 1, 0.5)
	_details.add_child(hint)

	_details.add_child(_heading("Info"))
	_info = Label.new()
	_info.modulate = Color(1, 1, 1, 0.75)
	_details.add_child(_info)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.add_child(spacer)

	_scene_button = _button("", _create_scene)
	_details.add_child(_scene_button)
	_details.add_child(_button("Karte löschen", _ask_delete))
	return panel


func _spin(parent: Control, text: String, minimum: float, maximum: float, step: float, suffix: String, on_changed: Callable) -> SpinBox:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.suffix = suffix
	spin.custom_minimum_size.x = 150
	spin.value_changed.connect(on_changed)
	parent.add_child(spin)
	return spin


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.88, 0.72, 0.38))
	label.custom_minimum_size.y = 26
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	return button
