extends VBoxContainer
## Durchsuchbare Liste zum Platzieren: Kreaturen, Spielercharaktere oder Assets.
## Ein Klick wählt den Eintrag und schaltet das Werkzeug „Platzieren" ein.

## kind: "creature", "character" oder "asset"
signal picked(kind: String, data: Dictionary)

var kind := "creature"

var _search: LineEdit
var _list: ItemList
var _entries: Array = []


func _init(p_kind: String) -> void:
	kind = p_kind
	add_theme_constant_override("separation", 4)
	_search = Ui.line_edit({"creature": "Kreatur suchen …", "character": "Charakter suchen …", "asset": "Asset suchen …"}[kind])
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: refresh())
	var top := Ui.padded(_search, 6)
	add_child(top)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.custom_minimum_size.y = 120
	_list.fixed_icon_size = Vector2i(28, 28)
	_list.item_selected.connect(func(index: int) -> void:
		picked.emit(kind, _entries[_list.get_item_metadata(index)]))
	add_child(_list)


func _ready() -> void:
	match kind:
		"creature":
			Library.srd_loaded.connect(refresh)
			Library.creatures.changed.connect(refresh)
			Library.creatures.item_changed.connect(func(_id: String) -> void: refresh())
		"character":
			Library.characters.changed.connect(refresh)
			Library.characters.item_changed.connect(func(_id: String) -> void: refresh())
		"asset":
			Library.assets.changed.connect(refresh)
			Library.assets.item_changed.connect(func(_id: String) -> void: refresh())
	refresh()


func clear_selection() -> void:
	_list.deselect_all()


func refresh() -> void:
	match kind:
		"creature":
			_entries = CreatureText.all_creatures()
		"character":
			_entries = Library.characters.sorted()
		"asset":
			_entries = Library.assets.sorted()
	var filter := _search.text.strip_edges().to_lower()
	_list.clear()
	for i in _entries.size():
		var entry: Dictionary = _entries[i]
		var entry_name := String(entry.get("name", ""))
		if not filter.is_empty() and not entry_name.to_lower().contains(filter) \
				and not String(entry.get("type", entry.get("category", ""))).to_lower().contains(filter):
			continue
		var text := entry_name
		var icon := "dragon"
		match kind:
			"creature":
				text = "%s   ·   HG %s" % [entry_name, Rules.cr_text(float(entry.get("cr", 0)))]
			"character":
				icon = "user"
				text = "%s   ·   %s %s" % [entry_name, entry.get("class", ""), str(entry.get("level", ""))]
			"asset":
				icon = {"image": "image", "video": "film", "sound": "sound", "composite": "layers"}.get(entry.get("kind", ""), "cube")
		var index := _list.add_item(text, Icons.get_icon(icon))
		_list.set_item_metadata(index, i)
		_list.set_item_icon_modulate(index, Look.c("fg_dim"))
		if kind == "asset" and entry.get("kind", "") in ["image", "video"]:
			Library.load_asset_thumbnail(entry, _set_icon.bind(i))


func _set_icon(texture: Texture2D, entry_index: int) -> void:
	for index in _list.item_count:
		if _list.get_item_metadata(index) == entry_index:
			_list.set_item_icon(index, texture)
			_list.set_item_icon_modulate(index, Color.WHITE)
