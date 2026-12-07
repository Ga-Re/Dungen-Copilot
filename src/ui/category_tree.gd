class_name CategoryTree
extends Tree
## Browser eines Katalogs: Arten und Ordner mit Zählern. Ein Klick filtert den Katalog.

signal picked(id: String)

var current := ""

var _filling := false


func _init() -> void:
	hide_root = true
	columns = 2
	set_column_expand(0, true)
	set_column_expand(1, false)
	set_column_custom_minimum_width(1, 44)
	custom_minimum_size.y = 80
	add_theme_stylebox_override("panel", Look.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 4))
	item_selected.connect(func() -> void:
		if _filling:
			return
		current = get_selected().get_metadata(0)
		# Erst nach dem Klick melden: Wer darauf den Baum neu füllt, darf das nicht mitten in
		# dessen Auswahl tun.
		picked.emit.call_deferred(current))


## Kategorien: [{ "id", "label", "count", "icon", "children": [...] (optional) }]
func set_categories(categories: Array) -> void:
	_filling = true
	clear()
	_add(create_item(), categories)
	_filling = false


func _add(parent: TreeItem, categories: Array) -> void:
	for category: Dictionary in categories:
		var item := create_item(parent)
		item.set_text(0, category["label"])
		item.set_icon(0, Icons.get_icon(category.get("icon", "folder")))
		item.set_icon_max_width(0, 14)
		item.set_icon_modulate(0, Look.c("fg_dim"))
		item.set_metadata(0, category["id"])
		item.set_text(1, str(category.get("count", "")))
		item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		item.set_custom_color(1, Look.c("fg_faint"))
		item.set_selectable(1, false)
		if category["id"] == current:
			item.select(0)
		if category.has("children"):
			_add(item, category["children"])
