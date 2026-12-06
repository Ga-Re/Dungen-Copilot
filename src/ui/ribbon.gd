class_name Ribbon
extends VBoxContainer
## Ribbon eines Arbeitsbereichs: Reiter, darunter Gruppen von Werkzeugen.
##
## Der Inhalt wird als Daten beschrieben:
##   [{ "label": "Leiten", "groups": [{ "label": "Werkzeug", "buttons": [
##       { "id": "select", "icon": "cursor", "label": "Auswählen", "tip": "…",
##         "radio": "tool", "toggle": false, "accent": false, "pressed": true } ] }] }]
## `radio` fasst Knöpfe zu einer Auswahl zusammen (genau einer ist gewählt), `toggle` macht einen
## Schalter. Jeder Klick meldet sich über `tool_pressed`.

signal tool_pressed(id: String, pressed: bool)
## Der Nutzer hat einen anderen Reiter gewählt.
signal tab_changed(index: int)

var current_tab := 0

var _buttons: Dictionary = {}  # id -> Array[Button] (dieselbe ID darf in mehreren Reitern stehen)
var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []


func setup(tabs: Array) -> void:
	add_theme_constant_override("separation", 2)
	for child in get_children():
		child.queue_free()
	_buttons.clear()
	_tab_buttons.clear()
	_pages.clear()

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 0)
	add_child(tab_row)
	var tab_group := ButtonGroup.new()
	var radio_groups: Dictionary = {}

	for i in tabs.size():
		var tab: Dictionary = tabs[i]
		var tab_button := Button.new()
		tab_button.theme_type_variation = "RibbonTab"
		tab_button.text = String(tab["label"]).to_upper()
		tab_button.toggle_mode = true
		tab_button.button_group = tab_group
		tab_button.pressed.connect(func() -> void:
			show_tab(i)
			tab_changed.emit(i))
		tab_row.add_child(tab_button)
		_tab_buttons.append(tab_button)

		var page := HBoxContainer.new()
		page.add_theme_constant_override("separation", 6)
		add_child(page)
		_pages.append(page)

		var groups: Array = tab["groups"]
		for g in groups.size():
			var group: Dictionary = groups[g]
			if g > 0:
				page.add_child(VSeparator.new())
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 0)
			page.add_child(column)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 2)
			row.size_flags_vertical = Control.SIZE_EXPAND_FILL
			column.add_child(row)
			var caption := Label.new()
			caption.theme_type_variation = "Hint"
			caption.text = String(group["label"]).to_upper()
			caption.add_theme_font_override("font", Look.font_head)
			caption.add_theme_font_size_override("font_size", Look.FONT_TINY)
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			column.add_child(caption)
			for spec: Dictionary in group["buttons"]:
				row.add_child(_make_tool(spec, radio_groups))
	show_tab(0)


func _make_tool(spec: Dictionary, radio_groups: Dictionary) -> Button:
	var button := Button.new()
	button.theme_type_variation = "RibbonToolAccent" if spec.get("accent", false) else "RibbonTool"
	button.text = spec["label"]
	button.icon = Icons.get_icon(spec.get("icon", "info"))
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.expand_icon = false
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# So breit, dass das längste Wort der Beschriftung passt – nie mitten im Wort umbrechen.
	var widest := 0.0
	for word in String(spec["label"]).split(" "):
		widest = maxf(widest, Look.font_ui.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.FONT_TINY).x)
	button.custom_minimum_size = Vector2(maxf(64.0, ceilf(widest) + 14.0), 60)
	button.tooltip_text = spec.get("tip", spec["label"])
	var id: String = spec["id"]
	if spec.has("radio"):
		var group_name: String = spec["radio"]
		if not radio_groups.has(group_name):
			radio_groups[group_name] = ButtonGroup.new()
		button.toggle_mode = true
		button.button_group = radio_groups[group_name]
		button.button_pressed = spec.get("pressed", false)
		button.pressed.connect(func() -> void: tool_pressed.emit(id, true))
	elif spec.get("toggle", false):
		button.toggle_mode = true
		button.button_pressed = spec.get("pressed", false)
		button.toggled.connect(func(on: bool) -> void: tool_pressed.emit(id, on))
	else:
		button.pressed.connect(func() -> void: tool_pressed.emit(id, true))
	if not _buttons.has(id):
		_buttons[id] = []
	_buttons[id].append(button)
	return button


func show_tab(index: int) -> void:
	current_tab = index
	for i in _pages.size():
		_pages[i].visible = i == index
		_tab_buttons[i].set_pressed_no_signal(i == index)


func button(id: String) -> Button:
	var list: Array = _buttons.get(id, [])
	return list[0] if not list.is_empty() else null


## Setzt den Zustand eines Schalters, ohne `tool_pressed` auszulösen.
func set_pressed(id: String, on: bool) -> void:
	for b: Button in _buttons.get(id, []):
		if b.button_group != null:
			if on:
				b.button_pressed = true  # hält die Gruppe konsistent; `pressed` feuert nur bei Klicks
		else:
			b.set_pressed_no_signal(on)


## Hebt die Auswahl in einer Radio-Gruppe auf (z. B. wenn ein Werkzeug von außen gewählt wurde).
func clear_radio(id: String) -> void:
	for b: Button in _buttons.get(id, []):
		b.set_pressed_no_signal(false)


func set_disabled(id: String, off: bool, tip := "") -> void:
	for b: Button in _buttons.get(id, []):
		b.disabled = off
		if not tip.is_empty():
			b.tooltip_text = tip


func set_label(id: String, text: String) -> void:
	for b: Button in _buttons.get(id, []):
		b.text = text
