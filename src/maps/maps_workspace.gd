extends Workspace
## Arbeitsbereich „Karten": die globale Kartenbibliothek als Katalog und der Karteneditor.
## Reiter „Bibliothek": Suchfeld und Karten als Kacheln. Links der Browser nach Art, rechts Vorschau
## und Einstellungen der gewählten Karte. Reiter „Editor" (auch per Doppelklick auf eine Karte):
## die Karte groß auf der Arbeitsfläche, um ihr Raster auszurichten und ihre Angaben zu pflegen.

const KINDS := [
	["", "Alle Karten", "map"],
	[MapEntry.KIND_IMAGE, "Bilder", "image"],
	[MapEntry.KIND_VIDEO, "Animiert", "film"],
	[MapEntry.KIND_BLANK, "Leere Karten", "grid"],
	[MapEntry.KIND_PROCEDURAL, "Demo", "sparkles"],
]

var _catalog: CatalogView
var _browser: CategoryTree
var _details: Control
var _no_selection: Label
var _preview: PanZoomView
var _backdrop: MapBackdrop
## Karteneditor: die gewählte Karte groß auf der Arbeitsfläche.
var _editor: PanZoomView
var _editor_backdrop: MapBackdrop
var _editor_hint: Label
var _name_edit: LineEdit
var _filters: FilterBar
var _type_option: OptionButton
var _subtype_edit: LineEdit
var _biome_option: OptionButton
var _tags_edit: LineEdit
var _notes_edit: TextEdit
var _cell_spin: SpinBox
var _columns_spin: SpinBox
var _offset_x_spin: SpinBox
var _offset_y_spin: SpinBox
var _info: Label
var _file_dialog: FileDialog

var _selected: MapEntry
## True, während die Felder programmatisch gefüllt werden (verhindert Rückkopplung).
var _filling := false


func ws_id() -> String:
	return "maps"


func ws_title() -> String:
	return "Karten"


func ws_description() -> String:
	return "Kartenbibliothek: importieren, Raster ausrichten, leere Karten anlegen"


func ws_icon() -> String:
	return "map"


func ribbon_tabs() -> Array:
	var map_group := {"label": "Karte", "buttons": [
		{"id": "scene", "icon": "scene", "label": "Als Szene", "tip": "Aus der gewählten Karte eine Szene in der aktiven Session anlegen und öffnen"},
		{"id": "delete", "icon": "trash", "label": "Löschen", "tip": "Die gewählte Karte in den Papierkorb verschieben"},
	]}
	return [{"label": "Bibliothek", "groups": [
		{"label": "Neu", "buttons": [
			{"id": "import", "icon": "import", "label": "Importieren", "tip": "Bilder (PNG, JPG, WebP) oder Videos (MP4, WebM) als Karten importieren. Dateien lassen sich auch ins Fenster ziehen."},
			{"id": "blank", "icon": "grid", "label": "Leere Karte", "tip": "Eine leere Karte anlegen, auf der du eine Szene aus Assets von Grund auf baust"},
		]},
		map_group,
	]}, {"label": "Editor", "groups": [
		{"label": "Ansicht", "buttons": [
			{"id": "fit", "icon": "fit", "label": "Einpassen", "tip": "Die ganze Karte zeigen"},
			{"id": "grid", "icon": "grid", "label": "Raster", "toggle": true, "tip": "Das Raster über der Karte ein- oder ausblenden"},
		]},
		map_group,
	]}]


func _ready() -> void:
	name = "MapsWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog = CatalogView.new(false, "Karte suchen …")
	_catalog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog.set_empty_text("Noch keine Karten.\nBilder oder Videos hierher ziehen oder im Ribbon „Importieren“ wählen.")
	_catalog.list.fixed_icon_size = Vector2i(208, 140)
	_catalog.list.fixed_column_width = 216
	_catalog.query_changed.connect(func(_text: String) -> void: _refresh_list())
	_catalog.selected.connect(func(id: String) -> void: _select(Library.get_map(id)))
	_catalog.activated.connect(func(id: String) -> void:
		_select(Library.get_map(id))
		ribbon.show_tab(1)
		on_tab(1))
	_filters = FilterBar.new()
	_filters.add_filter("type", "Typ")
	_filters.add_filter("biome", "Biom")
	_filters.add_filter("tag", "Tag")
	_filters.changed.connect(_refresh_list)
	_catalog.add_tool(_filters)
	add_child(_catalog)

	_editor = PanZoomView.new()
	_editor.drag_pans = true
	_editor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_editor.visible = false
	add_child(_editor)
	_editor_hint = Ui.label("Keine Karte gewählt. Wähle im Reiter „Bibliothek“ eine aus.", "Dim")
	_editor_hint.position = Vector2(16, 12)
	_editor_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_editor.add_child(_editor_hint)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.use_native_dialog = true
	_file_dialog.filters = PackedStringArray([Library.import_filter()])
	_file_dialog.files_selected.connect(_import)
	add_child(_file_dialog)


func build_panels() -> Array:
	_browser = CategoryTree.new()
	_browser.picked.connect(func(_id: String) -> void: _refresh_list())
	return [
		{"id": "browser", "title": "Browser", "icon": "folder", "zone": "left", "control": _browser},
		{"id": "properties", "title": "Eigenschaften", "icon": "list", "zone": "right", "control": _build_details()},
	]


func ws_ready() -> void:
	Library.maps_changed.connect(_refresh_list)
	Library.active_session_changed.connect(_update_info)
	get_window().files_dropped.connect(_on_files_dropped)
	_refresh_list()
	_select(null)


func ws_activated() -> void:
	_update_info()


func on_tab(index: int) -> void:
	_catalog.visible = index == 0
	_editor.visible = index == 1
	# Im Editor liegt die Karte groß in der Mitte; die kleine Vorschau rechts wäre doppelt.
	_preview.visible = index == 0
	if index == 1:
		ribbon.set_pressed("grid", true)
		dock.reveal("properties")
		_show_in_editor(true)
	_update_info()


## Baut die gewählte Karte im Editor auf. `refit` stellt die Ansicht auf die ganze Karte.
func _show_in_editor(refit: bool) -> void:
	if _editor_backdrop and _editor_backdrop.map != _selected:
		_editor_backdrop.queue_free()
		_editor_backdrop = null
		refit = true
	_editor_hint.visible = _selected == null
	if _selected == null or not _editor.visible:
		return
	if _editor_backdrop == null:
		_editor_backdrop = MapBackdrop.new()
		_editor_backdrop.build(_selected)
		_editor.viewport.add_child(_editor_backdrop)
		ribbon.set_pressed("grid", true)
	if refit:
		_editor.fit(_selected.size)


func status_items() -> Array[String]:
	return ["%d Karten" % Library.maps.size()]


func on_tool(id: String, _pressed: bool) -> void:
	match id:
		"import":
			_file_dialog.popup_centered_ratio(0.6)
		"blank":
			_ask_blank()
		"scene":
			_create_scene()
		"delete":
			_ask_delete()
		"fit":
			if _selected:
				_editor.fit(_selected.size)
		"grid":
			if _editor_backdrop:
				_editor_backdrop.grid_visible = _pressed


# --- Liste ----------------------------------------------------------------------------------

func _refresh_list() -> void:
	var filter := _catalog.search.text.strip_edges().to_lower()
	var entries: Array = Library.maps.values()
	entries.sort_custom(func(a: MapEntry, b: MapEntry) -> bool:
		return a.name.naturalnocasecmp_to(b.name) < 0)

	var pick := _browser.current
	var counts := {}
	var by := {"type": {}, "biome": {}, "tag": {}}
	var items: Array = []
	for map: MapEntry in entries:
		counts[map.kind] = int(counts.get(map.kind, 0)) + 1
		for pair: Array in [["type", [map.map_type]], ["biome", [map.biome]], ["tag", map.tags]]:
			for value: String in pair[1]:
				if not value.is_empty():
					by[pair[0]][value] = int(by[pair[0]].get(value, 0)) + 1
		if pick.begins_with("type:") and map.map_type != pick.trim_prefix("type:"):
			continue
		elif pick.begins_with("biome:") and map.biome != pick.trim_prefix("biome:"):
			continue
		elif pick.begins_with("tag:") and pick.trim_prefix("tag:") not in map.tags:
			continue
		elif not pick.is_empty() and not pick.contains(":") and map.kind != pick:
			continue
		if not (_filters.accepts("type", map.map_type) and _filters.accepts("biome", map.biome) and _filters.accepts("tag", map.tags)):
			continue
		if not filter.is_empty() and not " ".join([map.name, map.map_type, map.subtype, map.biome, ", ".join(map.tags), map.notes]).to_lower().contains(filter):
			continue
		var cells := (map.size / map.cell_px).round()
		var sub := "%d × %d Felder" % [cells.x, cells.y]
		var marks: Array = [map.map_type, map.subtype, map.biome].filter(func(t: String) -> bool: return not t.is_empty())
		if not marks.is_empty():
			sub += " · " + " · ".join(marks)
		items.append({"id": map.id, "title": map.name, "sub": sub, "icon": "map",
				"thumb": func(on_loaded: Callable) -> void: Library.load_thumbnail(map, on_loaded)})
	_catalog.set_items(items, _selected.id if _selected else "")

	var categories: Array = []
	for kind: Array in KINDS:
		var count: int = entries.size() if String(kind[0]).is_empty() else int(counts.get(kind[0], 0))
		if count > 0 or String(kind[0]).is_empty():
			categories.append({"id": kind[0], "label": kind[1], "icon": kind[2], "count": count})
	for group: Array in [["type", "Typ", "layers"], ["biome", "Biom", "sparkles"], ["tag", "Tags", "flag"]]:
		_filters.set_counts(group[0], by[group[0]])
		var names: Array = by[group[0]].keys()
		names.sort()
		if names.is_empty():
			continue
		var children: Array = names.map(func(value: String) -> Dictionary:
			return {"id": "%s:%s" % [group[0], value], "label": value, "icon": "folder", "count": by[group[0]][value]})
		categories.append({"id": "group:" + String(group[0]), "label": group[1], "icon": group[2], "count": "", "children": children})
	_browser.set_categories(categories)
	if _selected and not Library.maps.has(_selected.id):
		_select(null)


# --- Details --------------------------------------------------------------------------------

func _select(map: MapEntry) -> void:
	_selected = map
	_details.visible = map != null
	_no_selection.visible = map == null
	if ribbon:
		for tool: String in ["scene", "delete", "fit", "grid"]:
			ribbon.set_disabled(tool, map == null)
	_show_in_editor(false)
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
	_fill_option(_type_option, Taxonomy.MAP_TYPES, map.map_type)
	_fill_option(_biome_option, Taxonomy.BIOMES, map.biome)
	_subtype_edit.text = map.subtype
	_tags_edit.text = ", ".join(map.tags)
	_notes_edit.text = map.notes
	_cell_spin.value = map.cell_px
	_columns_spin.value = map.size.x / map.cell_px
	_offset_x_spin.value = map.grid_offset.x
	_offset_y_spin.value = map.grid_offset.y
	_filling = false
	_update_info()


func _update_info() -> void:
	if _backdrop:
		_backdrop.active = is_visible_in_tree() and _preview.visible
	if _editor_backdrop:
		_editor_backdrop.active = _editor.is_visible_in_tree()
	if _selected == null or not is_visible_in_tree():
		return
	var map := _selected
	var cells := map.size / map.cell_px
	var kind := "Bild (%s)" % map.file
	match map.kind:
		MapEntry.KIND_PROCEDURAL:
			kind = "Prozedurale Demo-Karte"
		MapEntry.KIND_VIDEO:
			kind = "Animierte Karte (%s)" % map.file
		MapEntry.KIND_BLANK:
			kind = "Leere Karte"
	var used := Library.count_scenes_using(map.id)
	_info.text = "%d × %d px   ·   %s × %s Felder\n%s\n%s" % [
		map.size.x, map.size.y, _trim(cells.x), _trim(cells.y), kind,
		"In keiner Szene verwendet" if used == 0 else "In %d Szene%s verwendet" % [used, "" if used == 1 else "n"]]
	var session := Library.active_session
	ribbon.set_disabled("scene", session == null,
			"Szene in „%s“ anlegen und öffnen" % session.name if session else "Keine Session aktiv – unter „Kampagnen“ eine öffnen.")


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


func _fill_option(option: OptionButton, base: Array, current: String) -> void:
	option.clear()
	for choice: String in Taxonomy.choices(base, current):
		option.add_item(choice)
		if choice == current:
			option.select(option.item_count - 1)


## Übernimmt Typ, Subtyp, Biom, Tags und Beschreibung aus den Feldern.
func _apply_meta() -> void:
	if _filling or _selected == null:
		return
	var pick := func(option: OptionButton) -> String:
		var text := option.get_item_text(option.selected) if option.selected >= 0 else ""
		return "" if text == Taxonomy.NONE else text
	var map := _selected
	var before := [map.map_type, map.subtype, map.biome, map.tags, map.notes]
	map.map_type = pick.call(_type_option)
	map.biome = pick.call(_biome_option)
	map.subtype = _subtype_edit.text.strip_edges()
	map.tags = Taxonomy.parse_tags(_tags_edit.text)
	map.notes = _notes_edit.text
	if before != [map.map_type, map.subtype, map.biome, map.tags, map.notes]:
		Library.touch_map(map)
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
	if _editor_backdrop:
		_editor_backdrop.apply_grid()
	Library.touch_map(_selected)
	_update_info()


func _create_scene() -> void:
	if _selected == null:
		return
	if Library.active_session == null:
		say("Keine Session aktiv. Öffne unter „Kampagnen“ eine Session, dann lässt sich die Karte als Szene anlegen.")
		return
	Library.create_scene(Library.active_campaign, Library.active_session, _selected, _selected.name)
	say("Szene „%s“ in „%s“ angelegt." % [_selected.name, Library.active_session.name])
	shell.show_workspace("play")


func _ask_delete() -> void:
	if _selected == null:
		return
	var map := _selected
	var used := Library.count_scenes_using(map.id)
	var text := "Karte „%s“ aus der Bibliothek löschen?" % map.name
	if used > 0:
		text += "\n\nSie wird in %d Szene%s verwendet. Diese bleiben erhalten, zeigen dann aber nur noch eine leere Fläche." % [used, "" if used == 1 else "n"]
	text += "\n\nDie Dateien landen im Papierkorb."
	Ui.confirm(self, "Karte löschen", text, "Löschen", func() -> void:
		_select(null)
		Library.delete_map(map)
		say("Karte „%s“ liegt jetzt im Papierkorb." % map.name))


## Kleiner Dialog für eine neue leere Karte: Name, Größe in Feldern, Grundfarbe.
func _ask_blank() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Leere Karte anlegen"
	dialog.ok_button_text = "Anlegen"
	dialog.cancel_button_text = "Abbrechen"
	dialog.min_size = Vector2i(460, 0)
	var box := Ui.vbox(8)
	dialog.add_child(box)
	var name_edit := Ui.line_edit()
	name_edit.text = "Neue Karte"
	box.add_child(Ui.row("Name", name_edit))
	var width := Ui.spin(4, 300, 1, " Felder")
	width.value = 40
	box.add_child(Ui.row("Breite", width))
	var height := Ui.spin(4, 300, 1, " Felder")
	height.value = 30
	box.add_child(Ui.row("Höhe", height))
	var color := ColorPickerButton.new()
	color.color = Color(0.23, 0.27, 0.22)
	color.edit_alpha = false
	color.custom_minimum_size.y = 28
	box.add_child(Ui.row("Grundfarbe", color))
	box.add_child(Ui.hint("Auf der leeren Karte baust du die Szene unter „Spiel leiten › Aufbau“ aus Assets, Wänden und Türen."))
	dialog.confirmed.connect(func() -> void:
		var map := Library.create_blank_map(name_edit.text.strip_edges(), Vector2i(int(width.value), int(height.value)), color.color)
		_select(map)
		_refresh_list()
		say("Leere Karte „%s“ angelegt." % map.name))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


# --- Import ---------------------------------------------------------------------------------

func _on_files_dropped(files: PackedStringArray) -> void:
	if is_visible_in_tree():
		_import(files)


func _import(files: PackedStringArray) -> void:
	for path in files:
		if Library.is_importable(path):
			Library.import_map(path, _on_imported)
		else:
			say("„%s“ ist kein unterstütztes Kartenformat." % path.get_file())


func _on_imported(map: MapEntry) -> void:
	if map == null:
		say("Eine Datei ließ sich nicht als Karte importieren.")
		return
	_catalog.search.text = ""
	_browser.current = ""
	_select(map)
	_refresh_list()
	say("Karte „%s“ importiert." % map.name)


# --- Aufbau ---------------------------------------------------------------------------------

func _build_details() -> Control:
	var parts := Ui.scroll_box(8)
	var box: VBoxContainer = parts[1]
	_no_selection = Ui.hint("Wähle eine Karte, um ihr Raster auszurichten oder sie als Szene anzulegen.")
	box.add_child(_no_selection)
	_details = Ui.vbox(8)
	box.add_child(_details)

	_preview = PanZoomView.new()
	_preview.drag_pans = true
	_preview.custom_minimum_size.y = 260
	_details.add_child(_preview)

	_details.add_child(Ui.section("Karte"))
	_name_edit = Ui.line_edit("", _apply_name)
	_details.add_child(Ui.row("Name", _name_edit))
	_type_option = Ui.option([], func(_i: int) -> void: _apply_meta())
	_details.add_child(Ui.row("Typ", _type_option))
	_subtype_edit = Ui.line_edit("z. B. Gruft, Kanalisation, Marktplatz", _apply_meta)
	_details.add_child(Ui.row("Subtyp", _subtype_edit))
	_biome_option = Ui.option([], func(_i: int) -> void: _apply_meta())
	_details.add_child(Ui.row("Biom", _biome_option))
	_tags_edit = Ui.line_edit("mit Komma getrennt, z. B. Nacht, Stufe 1–4", _apply_meta)
	_details.add_child(Ui.row("Tags", _tags_edit))
	_notes_edit = TextEdit.new()
	_notes_edit.placeholder_text = "Beschreibung, Quelle, Hinweise …"
	_notes_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_notes_edit.custom_minimum_size.y = 70
	_notes_edit.focus_exited.connect(_apply_meta)
	_details.add_child(_notes_edit)

	_details.add_child(Ui.section("Raster"))
	_cell_spin = Ui.spin(8.0, 1000.0, 0.01, " px", _on_cell_changed)
	_details.add_child(Ui.row("Feldgröße", _cell_spin))
	_columns_spin = Ui.spin(1.0, 1000.0, 0.01, "", _on_columns_changed)
	_details.add_child(Ui.row("Felder in der Breite", _columns_spin))
	_offset_x_spin = Ui.spin(-500.0, 500.0, 0.5, " px", _on_offset_changed)
	_details.add_child(Ui.row("Versatz X", _offset_x_spin))
	_offset_y_spin = Ui.spin(-500.0, 500.0, 0.5, " px", _on_offset_changed)
	_details.add_child(Ui.row("Versatz Y", _offset_y_spin))
	_details.add_child(Ui.hint("Feldgröße oder Felderanzahl einstellen, bis das Raster auf der Karte sitzt. In der Vorschau zoomen und ziehen, um genau hinzusehen."))

	_details.add_child(Ui.section("Info"))
	_info = Ui.wrap("", "Dim")
	_details.add_child(_info)
	return parts[0]
