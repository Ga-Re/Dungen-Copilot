extends VBoxContainer
## Arbeitsbereich „Kampagnen": Baum aus Kampagnen › Sessions › Szenen zum Anlegen,
## Umbenennen und Löschen. Bewusst schlicht – er macht das Datenmodell bedienbar.

## Der DM möchte die gewählte Session spielen (Library.set_active wurde bereits aufgerufen).
signal play_requested

var _tree: Tree
var _new_session_button: Button
var _new_scene_button: Button
var _rename_button: Button
var _delete_button: Button
var _play_button: Button
var _confirm: ConfirmationDialog
var _map_dialog: AcceptDialog
var _map_list: ItemList
var _file_dialog: FileDialog
var _pending_delete: Dictionary = {}
var _scene_target: Dictionary = {}
var _rebuild_queued := false


func _ready() -> void:
	name = "CampaignWorkspace"
	_build_ui()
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
	item.set_metadata(0, meta)
	item.set_editable(0, true)
	item.set_selectable(1, false)
	item.set_custom_color(1, Color(0.88, 0.72, 0.38))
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
	_new_session_button.disabled = meta.is_empty()
	_new_scene_button.disabled = not meta.has("session")
	_rename_button.disabled = meta.is_empty()
	_delete_button.disabled = meta.is_empty()
	_play_button.disabled = not meta.has("session")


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
	_map_dialog.popup_centered(Vector2i(460, 420))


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
	match meta["kind"]:
		"campaign":
			_confirm.dialog_text = "Kampagne „%s“ mit allen Sessions und Szenen löschen?" % meta["campaign"].name
		"session":
			_confirm.dialog_text = "Session „%s“ und ihre Szenen löschen?" % meta["session"].name
		"scene":
			_confirm.dialog_text = "Szene „%s“ löschen?" % meta["scene"].name
	_confirm.dialog_text += "\nDie Dateien landen im Papierkorb."
	_confirm.popup_centered()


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
	play_requested.emit()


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


# --- UI-Aufbau ------------------------------------------------------------------------------

func _build_ui() -> void:
	add_theme_constant_override("separation", 0)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	margin.add_child(bar)

	bar.add_child(_button("Neue Kampagne", _new_campaign))
	_new_session_button = _button("Neue Session", _new_session)
	bar.add_child(_new_session_button)
	_new_scene_button = _button("Neue Szene …", _new_scene)
	bar.add_child(_new_scene_button)
	bar.add_child(VSeparator.new())
	_rename_button = _button("Umbenennen", _rename)
	bar.add_child(_rename_button)
	_delete_button = _button("Löschen", _ask_delete)
	bar.add_child(_delete_button)
	bar.add_child(VSeparator.new())
	_play_button = _button("▶  Session spielen", _play)
	bar.add_child(_play_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_button("Datenordner öffnen", func() -> void: OS.shell_open(Library.root_dir)))

	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	_tree.columns = 2
	_tree.set_column_expand(0, true)
	_tree.set_column_expand(1, false)
	_tree.set_column_custom_minimum_width(1, 80)
	_tree.item_selected.connect(_update_buttons)
	_tree.item_edited.connect(_on_item_edited)
	add_child(_tree)

	_confirm = ConfirmationDialog.new()
	_confirm.title = "Löschen"
	_confirm.ok_button_text = "Löschen"
	_confirm.cancel_button_text = "Abbrechen"
	_confirm.confirmed.connect(_delete_confirmed)
	add_child(_confirm)

	_map_dialog = AcceptDialog.new()
	_map_dialog.title = "Karte für die neue Szene wählen"
	_map_dialog.ok_button_text = "Szene anlegen"
	_map_dialog.confirmed.connect(_create_scene_from_selected_map)
	add_child(_map_dialog)
	var dialog_box := VBoxContainer.new()
	_map_dialog.add_child(dialog_box)
	_map_list = ItemList.new()
	_map_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_list.custom_minimum_size.y = 280
	_map_list.item_activated.connect(func(_index: int) -> void:
		_map_dialog.hide()
		_create_scene_from_selected_map())
	dialog_box.add_child(_map_list)
	dialog_box.add_child(_button("Bilddatei in die Bibliothek importieren …", func() -> void: _file_dialog.popup_centered_ratio(0.6)))

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.use_native_dialog = true
	_file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Bilder"])
	_file_dialog.files_selected.connect(_on_import_files)
	add_child(_file_dialog)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	return button
