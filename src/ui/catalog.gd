class_name CatalogView
extends VBoxContainer
## Katalog-Ansicht: Suchfeld oben fest, darunter ein Raster gleich großer Karten (oder eine Liste).
## Der Arbeitsbereich liefert die Einträge; ItemList baut nur auf, was sichtbar ist.
##
## Einträge: [{ "id", "title", "sub" (optional), "icon" (Symbolname), "thumb": Callable(on_loaded) }]

signal selected(id: String)
signal activated(id: String)
## Der Suchtext hat sich geändert – der Arbeitsbereich filtert und ruft set_items erneut.
signal query_changed(text: String)

var search: LineEdit
var list: ItemList
var count_label: Label

var _empty: Label
var _ids: Array[String] = []
var _toolbar: HBoxContainer


func _init(as_list := false, placeholder := "Suchen …") -> void:
	add_theme_constant_override("separation", 0)
	var bar := Ui.bar("panel", 8, 6)
	add_child(bar)
	_toolbar = Ui.hbox(8)
	bar.add_child(_toolbar)
	search = Ui.line_edit(placeholder)
	search.clear_button_enabled = true
	search.custom_minimum_size.x = 280
	search.right_icon = Icons.get_icon("search")
	search.text_changed.connect(func(text: String) -> void: query_changed.emit(text))
	_toolbar.add_child(search)
	count_label = Ui.label("", "Hint")
	_toolbar.add_child(count_label)

	list = ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_stylebox_override("panel", Look.box(Look.c("canvas"), Color.TRANSPARENT, 0, 0, 10))
	if as_list:
		list.fixed_icon_size = Vector2i(18, 18)
	else:
		list.icon_mode = ItemList.ICON_MODE_TOP
		list.fixed_icon_size = Vector2i(168, 168)
		list.fixed_column_width = 180
		list.max_columns = 0
		list.same_column_width = true
		list.max_text_lines = 2
		list.add_theme_constant_override("h_separation", 10)
		list.add_theme_constant_override("v_separation", 10)
	list.item_selected.connect(func(index: int) -> void: selected.emit(_ids[index]))
	list.item_activated.connect(func(index: int) -> void: activated.emit(_ids[index]))
	add_child(list)

	_empty = Ui.wrap("", "Hint")
	_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(_empty)


## Zusätzliche Bedienelemente (Filter) rechts neben dem Suchfeld.
func add_tool(control: Control) -> void:
	_toolbar.add_child(control)
	_toolbar.move_child(count_label, _toolbar.get_child_count() - 1)


func set_empty_text(text: String) -> void:
	_empty.text = text


func set_items(items: Array, selected_id := "") -> void:
	list.clear()
	_ids.clear()
	for item: Dictionary in items:
		var text := String(item["title"])
		if item.has("sub") and not String(item["sub"]).is_empty():
			text += "\n" + String(item["sub"]) if list.icon_mode == ItemList.ICON_MODE_TOP else "   ·   " + String(item["sub"])
		var index := list.add_item(text, Icons.get_icon(item.get("icon", "cube")))
		list.set_item_icon_modulate(index, Look.c("fg_faint"))
		_ids.append(item["id"])
		if item["id"] == selected_id:
			list.select(index)
		if item.has("thumb"):
			(item["thumb"] as Callable).call(_set_thumb.bind(String(item["id"])))
	_empty.visible = items.is_empty()
	count_label.text = "%d Einträge" % items.size() if items.size() != 1 else "1 Eintrag"


func select_id(id: String) -> void:
	var index := _ids.find(id)
	if index >= 0:
		list.select(index)
		list.ensure_current_is_visible()
	else:
		list.deselect_all()


func _set_thumb(texture: Texture2D, id: String) -> void:
	var index := _ids.find(id)
	if index >= 0 and texture:
		list.set_item_icon(index, texture)
		list.set_item_icon_modulate(index, Color.WHITE)
