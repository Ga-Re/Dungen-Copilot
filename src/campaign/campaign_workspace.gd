extends Workspace
## Arbeitsbereich „Kampagnen": Baum aus Kampagnen › Sessions › Szenen zum Planen.
## Mitte: der Baum. Werkzeuge im Ribbon, Einzelheiten der Auswahl rechts.

var _tree: Tree
var _details: VBoxContainer
var _map_dialog: AcceptDialog
var _map_list: ItemList
var _file_dialog: FileDialog
var _pending_delete: Dictionary = {}
var _scene_target: Dictionary = {}
var _rebuild_queued := false


func ws_id() -> String:
	return "campaigns"


func ws_title() -> String:
	return "Kampagnen"


func ws_description() -> String:
	return "Kampagnen, Sessions und Szenen planen"


func ws_icon() -> String:
	return "flag"


func ribbon_tabs() -> Array:
	return [{"label": "Planung", "groups": [
		{"label": "Neu", "buttons": [
			{"id": "new_campaign", "icon": "flag", "label": "Kampagne", "tip": "Neue Kampagne mit einer ersten Session anlegen"},
			{"id": "new_session", "icon": "calendar", "label": "Session", "tip": "Neue Session in der gewählten Kampagne anlegen"},
			{"id": "new_scene", "icon": "scene", "label": "Szene", "tip": "Neue Szene in der gewählten Session anlegen (Karte wählen)"},
		]},
		{"label": "Bearbeiten", "buttons": [
			{"id": "rename", "icon": "pencil", "label": "Umbenennen", "tip": "Den gewählten Eintrag umbenennen (auch per Doppelklick)"},
			{"id": "delete", "icon": "trash", "label": "Löschen", "tip": "Den gewählten Eintrag in den Papierkorb verschieben"},
		]},
		{"label": "Spielen", "buttons": [
			{"id": "play", "icon": "play", "label": "Session spielen", "accent": true, "tip": "Die gewählte Session aktiv schalten und zu „Spiel leiten“ wechseln"},
		]},
		{"label": "Daten", "buttons": [
			{"id": "folder", "icon": "folder", "label": "Datenordner", "tip": "Den Ordner mit allen gespeicherten Daten im Finder öffnen"},
		]},
	]}]


func build_panels() -> Array:
	var parts := Ui.scroll_box(6)
	_details = parts[1]
	return [{"id": "properties", "title": "Eigenschaften", "icon": "list", "zone": "right", "control": parts[0]}]


func on_tool(id: String, _pressed: bool) -> void:
	match id:
		"new_campaign":
			_new_campaign()
		"new_session":
			_new_session()
		"new_scene":
			_new_scene()
		"rename":
			_rename()
		"delete":
			_ask_delete()
		"play":
			_play()
		"folder":
			OS.shell_open(Library.root_dir)


func status_items() -> Array[String]:
	return ["%d Kampagnen" % Library.campaigns.size()]


func _ready() -> void:
	name = "CampaignWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func ws_ready() -> void:
	Library.campaigns_changed.connect(_queue_rebuild)
	Library.active_session_changed.connect(_queue_rebuild)
	Library.maps_changed.connect(_refresh_map_list)
	_rebuild()


# --- Baum ---------------------------------------------------------------------------------

## Mehrere Änderungen im selben Frame lösen nur einen Neuaufbau aus – und nie mitten in einem Tree-Signal.
func _queue_rebuild() -> void:
	if _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	var selected_key := _key(_selection())
	_tree.clear()
	var root := _tree.create_item()
	for campaign in Library.campaigns:
		var campaign_item := _add_item(root, campaign.name, {"kind": "campaign", "campaign": campaign}, selected_key)
		for session in campaign.sessions:
			var session_meta := {"kind": "session", "campaign": campaign, "session": session}
			var session_item := _add_item(campaign_item, session.name, session_meta, selected_key)
			if session == Library.active_session:
				session_item.set_text(1, "aktiv")
			for scene in campaign.scenes_of(session):
				var scene_meta := {"kind": "scene", "campaign": campaign, "session": session, "scene": scene}
				_add_item(session_item, scene.name, scene_meta, selected_key)
	_update_buttons()


func _add_item(parent: TreeItem, text: String, meta: Dictionary, selected_key: String) -> TreeItem:
	var item := _tree.create_item(parent)
	item.set_text(0, text)
	item.set_icon(0, Icons.get_icon({"campaign": "flag", "session": "calendar", "scene": "scene"}[meta["kind"]]))
	item.set_icon_max_width(0, 16)
	item.set_icon_modulate(0, Look.c("accent") if meta["kind"] == "campaign" else Look.c("fg_dim"))
	item.set_metadata(0, meta)
	item.set_editable(0, true)
	item.set_selectable(1, false)
	item.set_custom_color(1, Look.c("accent"))
	if _key(meta) == selected_key:
		item.select(0)
	return item


func _selection() -> Dictionary:
	var item := _tree.get_selected() if _tree else null
	return item.get_metadata(0) if item else {}


func _key(meta: Dictionary) -> String:
	if meta.is_empty():
		return ""
	var parts: Array[String] = [meta["campaign"].id]
	if meta.has("session"):
		parts.append(meta["session"].id)
	if meta.has("scene"):
		parts.append(meta["scene"].id)
	return "/".join(parts)


func _select_key(key: String) -> void:
	var item := _tree.get_root()
	while item:
		if item != _tree.get_root() and _key(item.get_metadata(0)) == key:
			item.select(0)
			_tree.scroll_to_item(item)
			break
		item = item.get_next_in_tree()
	_update_buttons()


func _update_buttons() -> void:
	var meta := _selection()
	if ribbon == null:
		return
	ribbon.set_disabled("new_session", meta.is_empty())
	ribbon.set_disabled("new_scene", not meta.has("session"))
	ribbon.set_disabled("rename", meta.is_empty())
	ribbon.set_disabled("delete", meta.is_empty())
	ribbon.set_disabled("play", not meta.has("session"))
	_show_details(meta)


## Einzelheiten der Auswahl im Panel „Eigenschaften".
func _show_details(meta: Dictionary) -> void:
	for child in _details.get_children():
		child.queue_free()
	if meta.is_empty():
		_details.add_child(Ui.hint("Wähle eine Kampagne, Session oder Szene. Eine Szene ist eine Karte mit allem, was darauf steht."))
		return
	var campaign: CampaignData = meta["campaign"]
	match meta["kind"]:
		"campaign":
			_details.add_child(Ui.section("Kampagne"))
			_details.add_child(Ui.row("Name", Ui.label(campaign.name)))
			_details.add_child(Ui.row("Sessions", Ui.label(str(campaign.sessions.size()))))
			_details.add_child(Ui.row("Szenen", Ui.label(str(campaign.scenes.size()))))
		"session":
			var session: SessionData = meta["session"]
			_details.add_child(Ui.section("Session"))
			_details.add_child(Ui.row("Name", Ui.label(session.name)))
			_details.add_child(Ui.row("Szenen", Ui.label(str(session.scene_ids.size()))))
			_details.add_child(Ui.row("Zustand", Ui.label("aktiv" if session == Library.active_session else "nicht aktiv")))
		"scene":
			var scene: SceneData = meta["scene"]
			var map := Library.get_map(scene.map_id)
			_details.add_child(Ui.section("Szene"))
			_details.add_child(Ui.row("Name", Ui.label(scene.name)))
			_details.add_child(Ui.row("Karte", Ui.label(map.name if map else "fehlt in der Bibliothek")))
			_details.add_child(Ui.row("Inhalt", Ui.wrap("%d Figuren · %d Objekte · %d Wände · %d Türen" % [
				scene.tokens.size(), scene.objects.size(), scene.walls.size() + scene.cliffs.size(), scene.doors.size()])))
			if map:
				var thumb := TextureRect.new()
				thumb.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
				thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				_details.add_child(thumb)
				Library.load_thumbnail(map, func(texture: Texture2D) -> void:
					if is_instance_valid(thumb):
						thumb.texture = texture)
			_details.add_child(Ui.section("Notizen zur Szene"))
			var notes := TextEdit.new()
			notes.text = scene.notes
			notes.custom_minimum_size.y = 140
			notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			notes.placeholder_text = "Vorlesetext, Fallen, Schätze, was hier passieren soll …"
			notes.focus_exited.connect(func() -> void:
				if notes.text != scene.notes:
					scene.notes = notes.text
					Library.touch_scene(campaign, scene))
			_details.add_child(notes)


# --- Aktionen -------------------------------------------------------------------------------

func _new_campaign() -> void:
	var campaign := Library.create_campaign("Neue Kampagne")
	Library.create_session(campaign, "Session 1")
	_rebuild()
	_select_key(campaign.id)
	_tree.edit_selected(true)


func _new_session() -> void:
	var meta := _selection()
	if meta.is_empty():
		return
	var campaign: CampaignData = meta["campaign"]
	var session := Library.create_session(campaign, "Session %d" % (campaign.sessions.size() + 1))
	_rebuild()
	_select_key(campaign.id + "/" + session.id)
	_tree.edit_selected(true)


func _new_scene() -> void:
	var meta := _selection()
	if not meta.has("session"):
		return
	_scene_target = meta
	_refresh_map_list()
	_map_dialog.popup_centered(Vector2i(Vector2(460, 420) * Library.ui_scale()))


func _create_scene_from_selected_map() -> void:
	var selected := _map_list.get_selected_items()
	if selected.is_empty() or _scene_target.is_empty():
		return
	var map: MapEntry = Library.get_map(_map_list.get_item_metadata(selected[0]))
	var campaign: CampaignData = _scene_target["campaign"]
	var session: SessionData = _scene_target["session"]
	var scene := Library.create_scene(campaign, session, map, map.name)
	_rebuild()
	_select_key("%s/%s/%s" % [campaign.id, session.id, scene.id])


func _rename() -> void:
	if _tree.get_selected():
		_tree.edit_selected(true)


func _on_item_edited() -> void:
	var item := _tree.get_edited()
	var meta: Dictionary = item.get_metadata(0)
	var new_name := item.get_text(0).strip_edges()
	var target: RefCounted = meta[meta["kind"]]
	if new_name.is_empty() or new_name == target.name:
		item.set_text(0, target.name)
		return
	target.name = new_name
	if meta["kind"] == "scene":
		Library.touch_scene(meta["campaign"], meta["scene"], true)
	else:
		Library.touch_campaign(meta["campaign"])


func _ask_delete() -> void:
	var meta := _selection()
	if meta.is_empty():
		return
	_pending_delete = meta
	var text := ""
	match meta["kind"]:
		"campaign":
			text = "Kampagne „%s“ mit allen Sessions und Szenen löschen?" % meta["campaign"].name
		"session":
			text = "Session „%s“ und ihre Szenen löschen?" % meta["session"].name
		"scene":
			text = "Szene „%s“ löschen?" % meta["scene"].name
	Ui.confirm(self, "Löschen", text + "\n\nDie Dateien landen im Papierkorb.", "Löschen", _delete_confirmed)


func _delete_confirmed() -> void:
	var meta := _pending_delete
	_pending_delete = {}
	match meta.get("kind", ""):
		"campaign":
			Library.delete_campaign(meta["campaign"])
		"session":
			Library.delete_session(meta["campaign"], meta["session"])
		"scene":
			Library.delete_scene(meta["campaign"], meta["session"], meta["scene"])


func _play() -> void:
	var meta := _selection()
	if not meta.has("session"):
		return
	Library.set_active(meta["campaign"], meta["session"])
	say("Session „%s“ ist jetzt aktiv." % meta["session"].name)
	shell.show_workspace("play")


# --- Kartenauswahl ----------------------------------------------------------------------------

func _refresh_map_list() -> void:
	if _map_list == null:
		return
	_map_list.clear()
	var entries: Array = Library.maps.values()
	entries.sort_custom(func(a: MapEntry, b: MapEntry) -> bool:
		return a.name.naturalnocasecmp_to(b.name) < 0)
	for map: MapEntry in entries:
		var cells := (map.size / map.cell_px).round()
		_map_list.add_item("%s   (%d × %d Felder)" % [map.name, cells.x, cells.y])
		_map_list.set_item_metadata(_map_list.item_count - 1, map.id)


func _on_import_files(paths: PackedStringArray) -> void:
	for path in paths:
		Library.import_map(path, _on_map_imported)


func _on_map_imported(map: MapEntry) -> void:
	if map == null:
		return
	for i in _map_list.item_count:
		if _map_list.get_item_metadata(i) == map.id:
			_map_list.select(i)
			_map_list.ensure_current_is_visible()


# --- Aufbau ---------------------------------------------------------------------------------

func _build_ui() -> void:
	_tree = Tree.new()
	_tree.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tree.add_theme_stylebox_override("panel", Look.box(Look.c("canvas"), Color.TRANSPARENT, 0, 0, 12))
	_tree.hide_root = true
	_tree.columns = 2
	_tree.set_column_expand(0, true)
	_tree.set_column_expand(1, false)
	_tree.set_column_custom_minimum_width(1, 80)
	_tree.item_selected.connect(_update_buttons)
	_tree.item_edited.connect(_on_item_edited)
	_tree.item_activated.connect(_rename)
	add_child(_tree)

	_map_dialog = AcceptDialog.new()
	_map_dialog.title = "Karte für die neue Szene wählen"
	_map_dialog.ok_button_text = "Szene anlegen"
	_map_dialog.confirmed.connect(_create_scene_from_selected_map)
	add_child(_map_dialog)
	var dialog_box := Ui.vbox(8)
	_map_dialog.add_child(dialog_box)
	_map_list = ItemList.new()
	_map_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_list.custom_minimum_size.y = 280
	_map_list.item_activated.connect(func(_index: int) -> void:
		_map_dialog.hide()
		_create_scene_from_selected_map())
	dialog_box.add_child(_map_list)
	dialog_box.add_child(Ui.button("Bild oder Video in die Bibliothek importieren …", func() -> void: _file_dialog.popup_centered_ratio(0.6), "import"))
	dialog_box.add_child(Ui.hint("Leere Karten zum Bauen von Grund auf legst du im Arbeitsbereich „Karten“ an."))

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.use_native_dialog = true
	_file_dialog.filters = PackedStringArray([Library.import_filter()])
	_file_dialog.files_selected.connect(_on_import_files)
	add_child(_file_dialog)
