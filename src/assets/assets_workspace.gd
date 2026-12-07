extends Workspace
## Arbeitsbereich „Assets": Bibliothek und Editor.
##
## Reiter „Bibliothek": Katalog aller Assets (Bilder, Videos, Klänge, Baugruppen), Browser links,
## Eigenschaften rechts – dort bekommen Assets Licht und Klang.
## Reiter „Editor": Auf der Arbeitsfläche wird eine Baugruppe aus anderen Assets zusammengesetzt
## (Teile ziehen, drehen, in der Größe ändern).

const PalettePanel := preload("res://src/play/panels/palette_panel.gd")
const KINDS := [["", "Alle Assets", "box"], ["image", "Bilder", "image"], ["video", "Videos", "film"],
		["sound", "Klänge", "sound"], ["composite", "Baugruppen", "layers"]]
const CELL := 70.0

var _catalog: CatalogView
var _editor: _EditorCanvas
var _browser: CategoryTree
var _props: VBoxContainer
var _filters: FilterBar
var _file_dialog: FileDialog
var _preview_player: AudioStreamPlayer
var _selected := ""
var _selected_part := -1


func ws_id() -> String:
	return "assets"


func ws_title() -> String:
	return "Assets"


func ws_description() -> String:
	return "Asset-Bibliothek und -Editor: importieren, zusammenbauen, Licht und Klang"


func ws_icon() -> String:
	return "box"


func zone_sizes() -> Dictionary:
	return {"right": 360.0}


func ribbon_tabs() -> Array:
	var asset_group := {"label": "Asset", "buttons": [
		{"id": "duplicate", "icon": "copy", "label": "Duplizieren", "tip": "Das gewählte Asset kopieren"},
		{"id": "delete", "icon": "trash", "label": "Löschen", "tip": "Das gewählte Asset in den Papierkorb verschieben"},
		{"id": "place", "icon": "target", "label": "In die Szene", "tip": "Zu „Spiel leiten“ wechseln und das Asset per Klick auf die Karte setzen"},
	]}
	return [
		{"label": "Bibliothek", "groups": [
			{"label": "Neu", "buttons": [
				{"id": "import", "icon": "import", "label": "Importieren", "tip": "Bilder (PNG, JPG, WebP), Videos (MP4, WebM) oder Klänge (OGG, MP3, WAV) importieren. Dateien lassen sich auch ins Fenster ziehen."},
				{"id": "new_group", "icon": "layers", "label": "Baugruppe", "tip": "Ein neues Asset aus anderen Assets zusammensetzen"},
				{"id": "new_light", "icon": "bulb", "label": "Lichtquelle", "tip": "Eine unsichtbare Lichtquelle anlegen (z. B. Mondlicht durch ein Fenster)"},
			]},
			asset_group,
		]},
		{"label": "Editor", "groups": [
			{"label": "Teile", "buttons": [
				{"id": "add_part", "icon": "plus", "label": "Teil hinzufügen", "tip": "Im Panel „Teile“ ein Asset wählen, um es der Baugruppe hinzuzufügen"},
				{"id": "part_front", "icon": "front", "label": "Nach vorn", "tip": "Das gewählte Teil über die anderen legen"},
				{"id": "part_remove", "icon": "trash", "label": "Teil entfernen", "tip": "Das gewählte Teil aus der Baugruppe nehmen (Entf)"},
			]},
			{"label": "Ansicht", "buttons": [
				{"id": "fit", "icon": "fit", "label": "Einpassen"},
				{"id": "fx", "icon": "sparkles", "label": "Effekte", "toggle": true, "tip": "Licht leuchten lassen und Klänge abspielen, so wie das Asset später in der Szene wirkt"},
			]},
			asset_group,
		]},
	]


func _ready() -> void:
	name = "AssetsWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog = CatalogView.new(false, "Asset suchen (Name, Schlagwort) …")
	_catalog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog.set_empty_text("Noch keine Assets.\nBilder, Videos oder Klänge hierher ziehen oder im Ribbon „Importieren“ wählen.")
	_catalog.query_changed.connect(func(_text: String) -> void: _refresh())
	_catalog.selected.connect(_select)
	_catalog.activated.connect(func(_id: String) -> void:
		ribbon.show_tab(1)
		on_tab(1))
	_filters = FilterBar.new()
	_filters.add_filter("type", "Typ")
	_filters.add_filter("biome", "Biom")
	_filters.add_filter("tag", "Tag")
	_filters.changed.connect(_refresh)
	_catalog.add_tool(_filters)
	add_child(_catalog)

	_editor = _EditorCanvas.new()
	_editor.workspace = self
	_editor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_editor.visible = false
	add_child(_editor)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.use_native_dialog = true
	_file_dialog.filters = PackedStringArray([Library.asset_filter()])
	_file_dialog.files_selected.connect(_import)
	add_child(_file_dialog)
	_preview_player = AudioStreamPlayer.new()
	add_child(_preview_player)


func build_panels() -> Array:
	_browser = CategoryTree.new()
	_browser.picked.connect(func(_id: String) -> void: _refresh())
	var parts_palette := PalettePanel.new("asset")
	parts_palette.picked.connect(func(_kind: String, asset: Dictionary) -> void: _add_part(asset))
	var parts := Ui.scroll_box(6)
	_props = parts[1]
	return [
		{"id": "browser", "title": "Browser", "icon": "folder", "zone": "left", "control": _browser},
		{"id": "parts", "title": "Teile", "icon": "layers", "zone": "left", "control": parts_palette, "collapsed": true},
		{"id": "properties", "title": "Eigenschaften", "icon": "list", "zone": "right", "control": parts[0]},
	]


func ws_ready() -> void:
	Library.assets.changed.connect(_refresh)
	get_window().files_dropped.connect(func(files: PackedStringArray) -> void:
		if is_visible_in_tree():
			_import(files))
	_refresh()
	_select("")
	ribbon.set_pressed("fx", true)


func on_tab(index: int) -> void:
	_catalog.visible = index == 0
	_editor.visible = index == 1
	if index == 1:
		dock.reveal("parts")
		_editor.show_asset(_asset())
		_editor.fit_asset()


func status_items() -> Array[String]:
	return ["%d Assets" % Library.assets.items.size()]


func on_tool(id: String, _pressed: bool) -> void:
	var asset := _asset()
	match id:
		"import":
			_file_dialog.popup_centered_ratio(0.6)
		"new_group":
			var group := Library.new_asset("composite", "Neue Baugruppe")
			if not asset.is_empty() and asset.get("kind", "") != "sound":
				group["parts"] = [{"asset_id": asset["id"], "x": 0.0, "y": 0.0, "rotation": 0.0, "width_cells": asset.get("width_cells", 1.0)}]
			_select(Library.assets.add(group))
			ribbon.show_tab(1)
			on_tab(1)
		"new_light":
			var light := Library.new_asset("composite", "Lichtquelle")
			light["category"] = "Licht"
			light["light"]["on"] = true
			_select(Library.assets.add(light))
		"duplicate":
			if not asset.is_empty() and asset.get("kind", "") == "composite":
				var copy: Dictionary = asset.duplicate(true)
				copy["id"] = ""
				copy["name"] = String(asset["name"]) + " (Kopie)"
				_select(Library.assets.add(copy))
			elif not asset.is_empty():
				say("Importierte Dateien lassen sich nicht duplizieren. Lege stattdessen eine Baugruppe daraus an.")
		"delete":
			if not asset.is_empty():
				Ui.confirm(self, "Asset löschen", "„%s“ löschen? Objekte in Szenen, die es verwenden, verschwinden. Die Dateien landen im Papierkorb." % asset["name"], "Löschen", func() -> void:
					Library.assets.remove(asset["id"])
					_select(""))
		"place":
			if not asset.is_empty():
				shell.show_workspace("play")
				shell.workspace("play").call("begin_place", "asset", asset)
		"add_part":
			dock.reveal("parts")
		"part_front":
			_part_to_front()
		"part_remove":
			remove_part(_selected_part)
		"fit":
			_editor.fit_asset()
		"fx":
			_editor.set_effects(_pressed)


func _asset() -> Dictionary:
	return Library.assets.get_item(_selected)


# --- Katalog --------------------------------------------------------------------------------

func _refresh() -> void:
	var filter := _catalog.search.text.strip_edges().to_lower()
	var pick := _browser.current
	var items: Array = []
	var by_kind := {}
	var by := {"type": {}, "biome": {}, "tag": {}}
	var all := Library.assets.sorted()
	for asset: Dictionary in all:
		var kind := String(asset.get("kind", ""))
		var category := String(asset.get("category", "Objekt"))
		var subtype := String(asset.get("subtype", ""))
		var biome := String(asset.get("biome", ""))
		var tags: Array = asset.get("tags", [])
		by_kind[kind] = int(by_kind.get(kind, 0)) + 1
		for pair: Array in [["type", [category]], ["biome", [biome]], ["tag", tags]]:
			for value: String in pair[1]:
				if not value.is_empty():
					by[pair[0]][value] = int(by[pair[0]].get(value, 0)) + 1
		if pick.begins_with("type:") and category != pick.trim_prefix("type:"):
			continue
		elif pick.begins_with("biome:") and biome != pick.trim_prefix("biome:"):
			continue
		elif pick.begins_with("tag:") and pick.trim_prefix("tag:") not in tags:
			continue
		elif not pick.is_empty() and not pick.contains(":") and kind != pick:
			continue
		if not (_filters.accepts("type", category) and _filters.accepts("biome", biome) and _filters.accepts("tag", tags)):
			continue
		if not filter.is_empty() and not " ".join([asset["name"], category, subtype, biome, ", ".join(tags)]).to_lower().contains(filter):
			continue
		var marks: Array = [category, subtype, biome].filter(func(t: String) -> bool: return not t.is_empty())
		if asset.get("light", {}).get("on", false):
			marks.append("Licht")
		if kind == "sound" or not String(asset.get("sound", {}).get("asset_id", "")).is_empty():
			marks.append("Klang")
		var item := {"id": asset["id"], "title": asset["name"], "sub": " · ".join(marks),
				"icon": {"image": "image", "video": "film", "sound": "sound", "composite": "layers"}.get(kind, "box")}
		if kind in ["image", "video"]:
			item["thumb"] = func(on_loaded: Callable) -> void: Library.load_asset_thumbnail(asset, on_loaded)
		items.append(item)
	_catalog.set_items(items, _selected)

	var categories: Array = []
	for entry: Array in KINDS:
		var count: int = all.size() if String(entry[0]).is_empty() else int(by_kind.get(entry[0], 0))
		categories.append({"id": entry[0], "label": entry[1], "icon": entry[2], "count": count})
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


func _import(files: PackedStringArray) -> void:
	for path in files:
		if Library.is_asset_file(path):
			Library.import_asset(path, func(asset: Dictionary) -> void:
				if asset.is_empty():
					say("„%s“ ließ sich nicht importieren." % path.get_file())
				else:
					_select(asset["id"])
					say("Asset „%s“ importiert." % asset["name"]))
		else:
			say("„%s“ ist kein unterstütztes Format." % path.get_file())


func _select(id: String) -> void:
	_selected = id if Library.assets.has(id) else ""
	_selected_part = -1
	_catalog.select_id(_selected)
	if ribbon:
		for tool: String in ["duplicate", "delete", "place"]:
			ribbon.set_disabled(tool, _selected.is_empty())
	_build_properties()
	if _editor.visible:
		_editor.show_asset(_asset())


func _touch() -> void:
	Library.assets.touch(_selected)
	if _editor.visible:
		_editor.show_asset(_asset())


# --- Eigenschaften ------------------------------------------------------------------------------

func _build_properties() -> void:
	for child in _props.get_children():
		_props.remove_child(child)
		child.queue_free()
	var asset := _asset()
	if asset.is_empty():
		_props.add_child(Ui.hint("Wähle ein Asset. Hier stellst du Größe, Licht und Klang ein. Im Reiter „Editor“ setzt du Baugruppen aus mehreren Assets zusammen."))
		return
	var kind := String(asset.get("kind", ""))

	if kind in ["image", "video"]:
		var thumb := TextureRect.new()
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.custom_minimum_size.y = 170
		_props.add_child(thumb)
		Library.load_asset_thumbnail(asset, func(texture: Texture2D) -> void:
			if is_instance_valid(thumb):
				thumb.texture = texture)

	_props.add_child(Ui.section("Asset"))
	var name_edit := Ui.line_edit()
	name_edit.text = asset["name"]
	var commit_name := func() -> void:
		var text := name_edit.text.strip_edges()
		if not text.is_empty() and text != asset["name"]:
			asset["name"] = text
			Library.assets.touch(asset["id"])
			_refresh()
	name_edit.text_submitted.connect(func(_t: String) -> void: commit_name.call())
	name_edit.focus_exited.connect(commit_name)
	_props.add_child(Ui.row("Name", name_edit))
	var types: Array = Taxonomy.ASSET_TYPES.duplicate()
	if asset.get("category", "") not in types:
		types.append(asset.get("category", "Objekt"))
	var type_option := Ui.option(types, func(index: int) -> void:
		asset["category"] = types[index]
		Library.assets.touch(asset["id"])
		_refresh())
	type_option.select(types.find(asset.get("category", "Objekt")))
	_props.add_child(Ui.row("Typ", type_option))
	var subtype := Ui.line_edit("z. B. Tisch, Baum, Fackel")
	subtype.text = asset.get("subtype", "")
	var commit_subtype := func() -> void:
		if subtype.text.strip_edges() != asset.get("subtype", ""):
			asset["subtype"] = subtype.text.strip_edges()
			Library.assets.touch(asset["id"])
			_refresh()
	subtype.text_submitted.connect(func(_t: String) -> void: commit_subtype.call())
	subtype.focus_exited.connect(commit_subtype)
	_props.add_child(Ui.row("Subtyp", subtype))
	var biomes := Taxonomy.choices(Taxonomy.BIOMES, asset.get("biome", ""))
	var biome_option := Ui.option(biomes, func(index: int) -> void:
		asset["biome"] = "" if biomes[index] == Taxonomy.NONE else biomes[index]
		Library.assets.touch(asset["id"])
		_refresh())
	biome_option.select(maxi(0, biomes.find(asset.get("biome", ""))))
	_props.add_child(Ui.row("Biom", biome_option))
	var tags := Ui.line_edit("mit Komma getrennt")
	tags.text = ", ".join(asset.get("tags", []))
	var commit_tags := func() -> void:
		var list := Taxonomy.parse_tags(tags.text)
		if list != asset.get("tags", []):
			asset["tags"] = list
			Library.assets.touch(asset["id"])
			_refresh()
	tags.text_submitted.connect(func(_t: String) -> void: commit_tags.call())
	tags.focus_exited.connect(commit_tags)
	_props.add_child(Ui.row("Tags", tags))
	var facts := {"image": "Bild", "video": "Video", "sound": "Klang", "composite": "Baugruppe"}.get(kind, kind) as String
	if int(asset.get("w", 0)) > 0:
		facts += "  ·  %d × %d px" % [int(asset["w"]), int(asset["h"])]
	if not String(asset.get("file", "")).is_empty():
		facts += "  ·  " + String(asset["file"])
	_props.add_child(Ui.hint(facts))

	if kind in ["image", "video"]:
		var width := Ui.spin(0.1, 80, 0.1, " Felder", func(value: float) -> void:
			asset["width_cells"] = value
			_touch())
		width.set_value_no_signal(asset.get("width_cells", 1.0))
		width.tooltip_text = "So breit ist das Asset, wenn es neu in eine Szene gesetzt wird. 1 Feld = 5 ft."
		_props.add_child(Ui.row("Breite", width))

	if kind != "sound":
		_build_light(asset)
	_build_sound(asset, kind)
	if kind == "composite":
		_build_parts(asset)


func _build_light(asset: Dictionary) -> void:
	_props.add_child(Ui.section("Licht"))
	var light: Dictionary = asset["light"]
	var on := Ui.check("Leuchtet", func(pressed: bool) -> void:
		light["on"] = pressed
		_touch()
		_refresh())
	on.set_pressed_no_signal(light.get("on", false))
	_props.add_child(on)
	var radius := Ui.spin(0.5, 60, 0.5, " Felder", func(value: float) -> void:
		light["radius_cells"] = value
		_touch())
	radius.set_value_no_signal(light.get("radius_cells", 4.0))
	radius.tooltip_text = "Fackel: 8 Felder (40 ft) · Kerze: 2 Felder · Laterne: 12 Felder"
	_props.add_child(Ui.row("Radius", radius))
	var color := ColorPickerButton.new()
	color.color = Color.from_string(light.get("color", ""), Color(1.0, 0.82, 0.55))
	color.edit_alpha = false
	color.custom_minimum_size.y = 26
	color.popup_closed.connect(func() -> void:
		light["color"] = "#" + color.color.to_html(false)
		_touch())
	_props.add_child(Ui.row("Farbe", color))
	var flicker := HSlider.new()
	flicker.min_value = 0.0
	flicker.max_value = 1.0
	flicker.step = 0.05
	flicker.value = light.get("flicker", 0.0)
	flicker.value_changed.connect(func(value: float) -> void:
		light["flicker"] = value
		Library.assets.touch(asset["id"]))
	_props.add_child(Ui.row("Flackern", flicker))
	_props.add_child(Ui.hint("In dunklen Szenen sieht die Gruppe nur, was beleuchtet ist. Wände werfen Schatten."))


func _build_sound(asset: Dictionary, kind: String) -> void:
	_props.add_child(Ui.section("Klang"))
	var sound: Dictionary = asset["sound"]
	if kind != "sound":
		var sounds: Array = [{"id": "", "name": "Kein Klang"}]
		for other: Dictionary in Library.assets.sorted():
			if other.get("kind", "") == "sound":
				sounds.append(other)
		var pick := Ui.option(sounds.map(func(a: Dictionary) -> String: return a["name"]), func(index: int) -> void:
			sound["asset_id"] = sounds[index]["id"]
			_touch()
			_refresh())
		for i in sounds.size():
			if sounds[i]["id"] == sound.get("asset_id", ""):
				pick.select(i)
		_props.add_child(Ui.row("Klang", pick))
		if sounds.size() == 1:
			_props.add_child(Ui.hint("Importiere zuerst eine Klangdatei (OGG, MP3, WAV), um sie hier zu wählen."))
	var radius := Ui.spin(0, 200, 1, " Felder", func(value: float) -> void:
		sound["radius_cells"] = value
		_touch())
	radius.set_value_no_signal(sound.get("radius_cells", 6.0))
	radius.tooltip_text = "So weit ist der Klang zu hören. Bis zum halben Radius in voller Lautstärke, danach wird er leiser.\n0 = überall in der Szene gleich laut (z. B. Hintergrundmusik)."
	_props.add_child(Ui.row("Hörweite", radius))
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = sound.get("volume", 0.8)
	volume.value_changed.connect(func(value: float) -> void:
		sound["volume"] = value
		Library.assets.touch(asset["id"]))
	_props.add_child(Ui.row("Lautstärke", volume))
	var loop := Ui.check("In Schleife spielen", func(pressed: bool) -> void:
		sound["loop"] = pressed
		_touch())
	loop.set_pressed_no_signal(sound.get("loop", true))
	_props.add_child(loop)
	var source: Dictionary = asset if kind == "sound" else Library.assets.get_item(sound.get("asset_id", ""))
	if not source.is_empty():
		var row := Ui.hbox(6)
		row.add_child(Ui.button("Anhören", func() -> void:
			_preview_player.stream = Library.load_audio(source)
			_preview_player.volume_db = linear_to_db(maxf(0.001, float(sound.get("volume", 0.8))))
			_preview_player.play(), "play"))
		row.add_child(Ui.button("Stopp", func() -> void: _preview_player.stop(), "stop"))
		_props.add_child(row)
	_props.add_child(Ui.hint("Die Lautstärke richtet sich nach dem Abstand zur nächsten Spielerfigur. Zu hören ist der Klang, solange die Szene auf dem TV läuft."))


func _build_parts(asset: Dictionary) -> void:
	_props.add_child(Ui.section("Teile der Baugruppe"))
	var parts: Array = asset.get("parts", [])
	if parts.is_empty():
		_props.add_child(Ui.hint("Noch keine Teile. Wechsle in den Reiter „Editor“ und wähle im Panel „Teile“ Assets aus."))
		return
	for i in parts.size():
		var part: Dictionary = parts[i]
		var source := Library.assets.get_item(part.get("asset_id", ""))
		var head := Ui.hbox(4)
		var title := Ui.button(source.get("name", "fehlt"), func() -> void: select_part(i))
		title.theme_type_variation = "Flat"
		title.alignment = HORIZONTAL_ALIGNMENT_LEFT
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		if i == _selected_part:
			title.add_theme_color_override("font_color", Look.c("sel"))
		head.add_child(title)
		head.add_child(Ui.icon_button("trash", "Teil entfernen", func() -> void: remove_part(i)))
		_props.add_child(head)
		if i != _selected_part:
			continue
		for entry: Array in [["x", "Lage X", -60, 60, 0.05, " Felder"], ["y", "Lage Y", -60, 60, 0.05, " Felder"],
				["width_cells", "Breite", 0.1, 80, 0.1, " Felder"], ["rotation", "Drehung", 0, 359, 1, " °"]]:
			var key: String = entry[0]
			var spin := Ui.spin(entry[2], entry[3], entry[4], entry[5], func(value: float) -> void:
				part[key] = value
				_touch())
			spin.set_value_no_signal(part.get(key, 0.0))
			_props.add_child(Ui.row(entry[1], spin))


# --- Baugruppen ---------------------------------------------------------------------------------

func _add_part(source: Dictionary) -> void:
	var asset := _asset()
	if asset.get("kind", "") != "composite":
		say("Teile lassen sich nur einer Baugruppe hinzufügen. Lege im Reiter „Bibliothek“ mit „Baugruppe“ eine an.")
		return
	if source["id"] == asset["id"] or _contains(source, asset["id"], 0):
		say("Eine Baugruppe kann sich nicht selbst enthalten.")
		return
	var parts: Array = asset["parts"]
	parts.append({"asset_id": source["id"], "x": 0.0, "y": 0.0, "rotation": 0.0, "width_cells": source.get("width_cells", 1.0)})
	_selected_part = parts.size() - 1
	_touch()
	_build_properties()
	_refresh()


## True, wenn `asset` (auch über mehrere Ebenen) die Baugruppe `target_id` enthält.
func _contains(asset: Dictionary, target_id: String, depth: int) -> bool:
	if depth > AssetVisual.MAX_DEPTH:
		return true
	for part: Dictionary in asset.get("parts", []):
		if part.get("asset_id", "") == target_id:
			return true
		if _contains(Library.assets.get_item(part.get("asset_id", "")), target_id, depth + 1):
			return true
	return false


func select_part(index: int) -> void:
	_selected_part = index
	_build_properties()
	_editor.queue_redraw_overlay()


func selected_part() -> int:
	return _selected_part


## Vom Editor: ein Teil wurde gezogen.
func part_moved(index: int, cells: Vector2, finished: bool) -> void:
	var parts: Array = _asset().get("parts", [])
	if index < 0 or index >= parts.size():
		return
	parts[index]["x"] = cells.x
	parts[index]["y"] = cells.y
	if finished:
		Library.assets.touch(_selected)
		_build_properties()


func remove_part(index: int) -> void:
	var parts: Array = _asset().get("parts", [])
	if index < 0 or index >= parts.size():
		return
	parts.remove_at(index)
	_selected_part = -1
	_touch()
	_build_properties()


func _part_to_front() -> void:
	var parts: Array = _asset().get("parts", [])
	if _selected_part < 0 or _selected_part >= parts.size():
		return
	var part: Dictionary = parts[_selected_part]
	parts.remove_at(_selected_part)
	parts.append(part)
	_selected_part = parts.size() - 1
	_touch()
	_build_properties()


## Arbeitsfläche des Editors: zeigt das Asset auf einem Raster, Teile lassen sich ziehen.
class _EditorCanvas extends PanZoomView:
	var workspace: Workspace
	var _asset: Dictionary
	var _visual: AssetVisual
	var _world_root: Node2D
	var _overlay: Control
	var _drag := -1
	var _drag_offset := Vector2.ZERO
	## Vorschau der Effekte: leuchtende Lichtquellen und laufende Klänge.
	var _effects := true
	var _glow_root: Node2D
	var _glows: Array = []  # [Sprite2D, Flackern 0..1, Phase]
	var _players: Dictionary = {}  # Asset-ID des Klangs -> AudioStreamPlayer
	var _time := 0.0

	static var _glow_texture: Texture2D

	func _init() -> void:
		super()
		_world_root = Node2D.new()
		viewport.add_child(_world_root)
		var grid := _Grid.new()
		_world_root.add_child(grid)
		_glow_root = Node2D.new()
		_glow_root.z_index = 10
		_world_root.add_child(_glow_root)
		visibility_changed.connect(_refresh_effects)

	func set_effects(on: bool) -> void:
		_effects = on
		_refresh_effects()

	## Baut Lichtschein und Klang der aktuellen Quellen neu auf. Klänge, die schon laufen, laufen weiter.
	func _refresh_effects() -> void:
		for entry: Array in _glows:
			entry[0].queue_free()
		_glows.clear()
		var active := _effects and is_visible_in_tree() and _visual != null
		var wanted := {}
		if active:
			if _glow_texture == null:
				var gradient := Gradient.new()
				gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
				gradient.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.38), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0)])
				var texture := GradientTexture2D.new()
				texture.gradient = gradient
				texture.fill = GradientTexture2D.FILL_RADIAL
				texture.fill_from = Vector2(0.5, 0.5)
				texture.fill_to = Vector2(1.0, 0.5)
				texture.width = 256
				texture.height = 256
				_glow_texture = texture
			var additive := CanvasItemMaterial.new()
			additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			for light: Dictionary in _visual.lights:
				var glow := Sprite2D.new()
				glow.texture = _glow_texture
				glow.material = additive
				glow.position = light["offset"]
				glow.scale = Vector2.ONE * float(light["radius_cells"]) * CELL * 2.0 / 256.0
				glow.modulate = light["color"]
				_glow_root.add_child(glow)
				_glows.append([glow, float(light["flicker"]), _glows.size() * 1.7])
			for sound: Dictionary in _visual.sounds:
				wanted[String(sound["asset"].get("id", ""))] = sound
		for key: String in _players.keys():
			if not wanted.has(key):
				_players[key].queue_free()
				_players.erase(key)
		var master := float(Library.get_setting("sound_volume", 1.0))
		for key: String in wanted:
			var sound: Dictionary = wanted[key]
			var player: AudioStreamPlayer = _players.get(key)
			if player == null:
				var stream := Library.load_audio(sound["asset"])
				if stream == null:
					continue
				if sound.get("loop", true):
					stream.set("loop", true)
					if stream is AudioStreamWAV:
						stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
				player = AudioStreamPlayer.new()
				player.stream = stream
				add_child(player)
				_players[key] = player
				player.play()
			player.volume_db = linear_to_db(maxf(0.001, float(sound["volume"]) * master))

	func _process(delta: float) -> void:
		_time += delta
		for entry: Array in _glows:
			var flicker: float = entry[1]
			var t: float = _time * 9.0 + entry[2]
			var wobble := (sin(t) * 0.5 + sin(t * 2.3 + 1.1) * 0.3 + sin(t * 5.1) * 0.2) * 0.5 + 0.5
			(entry[0] as Sprite2D).self_modulate.a = 1.0 - flicker * 0.45 * wobble
		_overlay = _Overlay.new()
		_overlay.set("canvas", self)
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_overlay)

	func queue_redraw_overlay() -> void:
		_overlay.queue_redraw()

	func show_asset(asset: Dictionary) -> void:
		_asset = asset
		if _visual:
			_visual.queue_free()
			_visual = null
		if not asset.is_empty():
			_visual = AssetVisual.new()
			_visual.build(asset, CELL)
			_world_root.add_child(_visual)
		_refresh_effects()
		_overlay.queue_redraw()

	func fit_asset() -> void:
		var extent := Vector2(8, 6) * CELL
		if _visual:
			extent = (_visual.size_px * 1.6).max(Vector2(4, 3) * CELL)
			for light: Dictionary in _visual.lights:
				extent = extent.max(Vector2.ONE * float(light["radius_cells"]) * CELL * 2.2)
			for sound: Dictionary in _visual.sounds:
				extent = extent.max(Vector2.ONE * float(sound["radius_cells"]) * CELL * 2.2)
		fit(extent)
		camera.position = Vector2.ZERO

	## Index des Teils unter dem Punkt (oberstes zuerst) oder -1.
	func _part_at(world: Vector2) -> int:
		var parts: Array = _asset.get("parts", [])
		for i in range(parts.size() - 1, -1, -1):
			var part: Dictionary = parts[i]
			var source := Library.assets.get_item(part.get("asset_id", ""))
			if source.is_empty():
				continue
			var width := float(part.get("width_cells", 1.0)) * CELL
			var w := float(source.get("w", 0))
			var h := float(source.get("h", 0))
			var half := Vector2(width, width * h / w if w > 0.0 and h > 0.0 else width) * 0.5
			var local := (world - Vector2(part.get("x", 0.0), part.get("y", 0.0)) * CELL).rotated(-deg_to_rad(part.get("rotation", 0.0)))
			if absf(local.x) <= half.x and absf(local.y) <= half.y:
				return i
		return -1

	func _view_input(event: InputEvent) -> void:
		if _asset.get("kind", "") != "composite":
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				_panning = event.pressed
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var world := screen_to_world(event.position)
				_drag = _part_at(world)
				workspace.call("select_part", _drag)
				if _drag >= 0:
					var part: Dictionary = _asset["parts"][_drag]
					_drag_offset = Vector2(part.get("x", 0.0), part.get("y", 0.0)) * CELL - world
				else:
					_panning = true
			else:
				if _drag >= 0:
					var part: Dictionary = _asset["parts"][_drag]
					workspace.call("part_moved", _drag, Vector2(part["x"], part["y"]), true)
				_drag = -1
				_panning = false
		elif event is InputEventMouseMotion and _drag >= 0:
			var cells := (screen_to_world(event.position) + _drag_offset) / CELL
			if not event.alt_pressed:
				cells = (cells / 0.25).round() * 0.25
			workspace.call("part_moved", _drag, cells, false)
			show_asset(_asset)
		elif event is InputEventKey and event.pressed and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
			workspace.call("remove_part", workspace.call("selected_part"))
			accept_event()

	func _draw_overlay(canvas: Control) -> void:
		if _asset.is_empty():
			var font := Look.font_ui
			canvas.draw_string(font, Vector2(16, 28), "Kein Asset gewählt. Wähle im Reiter „Bibliothek“ eines aus.", HORIZONTAL_ALIGNMENT_LEFT, -1, Look.FONT_SIZE, Look.c("fg_dim"))
			return
		if _visual:
			for light: Dictionary in _visual.lights:
				var center := world_to_screen(light["offset"])
				canvas.draw_arc(center, float(light["radius_cells"]) * CELL * camera.zoom.x, 0.0, TAU, 96, Color(light["color"], 0.8), 1.5, true)
				_draw_badge(canvas, center, "bulb", light["color"])
			for sound: Dictionary in _visual.sounds:
				var center := world_to_screen(sound["offset"])
				var reach := float(sound["radius_cells"]) * CELL * camera.zoom.x
				var color := Look.c("arcane")
				if reach > 0.0:
					canvas.draw_arc(center, reach, 0.0, TAU, 96, Color(color, 0.7), 1.5, true)
				# Laufender Klang: Wellen, die von der Quelle nach außen ziehen.
				if _effects and _players.has(String(sound["asset"].get("id", ""))):
					var span := reach if reach > 0.0 else 90.0
					for i in 3:
						var phase := fmod(_time * 0.45 + i / 3.0, 1.0)
						canvas.draw_arc(center, 14.0 + (span - 14.0) * phase, 0.0, TAU, 64, Color(color, 0.5 * (1.0 - phase)), 2.0, true)
				# Sitzen Licht und Klang an derselben Stelle, rückt das Klangzeichen daneben.
				var shift := Vector2.ZERO
				for light: Dictionary in _visual.lights:
					if (light["offset"] as Vector2).distance_to(sound["offset"]) < 1.0:
						shift = Vector2(28, 0)
				_draw_badge(canvas, center + shift, "speaker", color)
		var parts: Array = _asset.get("parts", [])
		var selected: int = workspace.call("selected_part")
		if selected >= 0 and selected < parts.size():
			var part: Dictionary = parts[selected]
			var source := Library.assets.get_item(part.get("asset_id", ""))
			var width := float(part.get("width_cells", 1.0)) * CELL
			var w := float(source.get("w", 0))
			var h := float(source.get("h", 0))
			var half := Vector2(width, width * h / w if w > 0.0 and h > 0.0 else width) * 0.5
			var xf := Transform2D(deg_to_rad(part.get("rotation", 0.0)), Vector2(part.get("x", 0.0), part.get("y", 0.0)) * CELL)
			var corners := PackedVector2Array()
			for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y), Vector2(-half.x, -half.y)]:
				corners.append(world_to_screen(xf * corner))
			canvas.draw_polyline(corners, Look.c("sel"), 2.0, true)

	## Kleines rundes Zeichen an der Stelle einer Licht- oder Klangquelle.
	func _draw_badge(canvas: Control, center: Vector2, icon: String, color: Color) -> void:
		canvas.draw_circle(center, 12.0, Color(0, 0, 0, 0.6))
		canvas.draw_arc(center, 12.0, 0.0, TAU, 32, color, 1.5, true)
		canvas.draw_texture_rect(Icons.get_icon(icon), Rect2(center - Vector2(8, 8), Vector2(16, 16)), false, color)

	class _Overlay extends Control:
		var canvas: PanZoomView

		func _process(_delta: float) -> void:
			if is_visible_in_tree():
				queue_redraw()

		func _draw() -> void:
			canvas.call("_draw_overlay", self)

	## Raster der Arbeitsfläche: ein Feld = 5 ft, die Achsen hervorgehoben.
	class _Grid extends Node2D:
		func _draw() -> void:
			var extent := 40
			var line := Look.c("line_soft")
			for i in range(-extent, extent + 1):
				var color := Look.c("line") if i == 0 else line
				draw_line(Vector2(i, -extent) * CELL, Vector2(i, extent) * CELL, color, 1.0)
				draw_line(Vector2(-extent, i) * CELL, Vector2(extent, i) * CELL, color, 1.0)
