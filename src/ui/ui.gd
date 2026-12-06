class_name Ui
extends RefCounted
## Kleine Bausteine, aus denen Panels und Dialoge zusammengesetzt werden.


static func label(text: String, variation := "") -> Label:
	var l := Label.new()
	l.text = text
	if not variation.is_empty():
		l.theme_type_variation = variation
	return l


## Blasser, umbrechender Hinweistext.
static func hint(text: String) -> Label:
	var l := label(text, "Hint")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func wrap(text: String, variation := "") -> Label:
	var l := label(text, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, action: Callable, icon := "", variation := "") -> Button:
	var b := Button.new()
	b.text = text
	if not icon.is_empty():
		b.icon = Icons.get_icon(icon)
		b.add_theme_constant_override("icon_max_width", 16)
	if not variation.is_empty():
		b.theme_type_variation = variation
	if action.is_valid():
		b.pressed.connect(action)
	return b


## Symbolknopf ohne Rand; braucht immer einen Tooltip.
static func icon_button(icon: String, tooltip: String, action: Callable, toggle := false) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Flat"
	b.icon = Icons.get_icon(icon)
	b.add_theme_constant_override("icon_max_width", 18)
	b.tooltip_text = tooltip
	b.toggle_mode = toggle
	if action.is_valid():
		if toggle:
			b.toggled.connect(action)
		else:
			b.pressed.connect(action)
	return b


## Abschnittsüberschrift: kleine Großbuchstaben, dahinter eine Linie bis zum Rand.
static func section(text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := label(text, "Head")
	l.uppercase = true
	row.add_child(l)
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	row.custom_minimum_size.y = 26
	return row


## Formularzeile: Beschriftung links, Feld rechts.
static func row(text: String, field: Control, label_width := 118.0) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	var l := label(text, "Dim")
	l.custom_minimum_size.x = label_width
	l.clip_text = true
	l.tooltip_text = text
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	r.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Reiner Text bricht um, statt das Panel breiter zu drücken oder abgeschnitten zu werden.
	if field is Label and field.autowrap_mode == TextServer.AUTOWRAP_OFF and not field.clip_text:
		field.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		field.custom_minimum_size.x = 60
	r.add_child(field)
	return r


static func vbox(separation := 6) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", separation)
	return b


## Reihe, die in die nächste Zeile umbricht, wenn das Panel zu schmal wird.
static func flow(separation := 4) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", separation)
	f.add_theme_constant_override("v_separation", separation)
	return f


static func hbox(separation := 6) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", separation)
	return b


static func spacer() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


static func spin(minimum: float, maximum: float, step: float, suffix := "", on_changed := Callable()) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minimum
	s.max_value = maximum
	s.step = step
	s.suffix = suffix
	s.select_all_on_focus = true
	if on_changed.is_valid():
		s.value_changed.connect(on_changed)
	return s


static func line_edit(placeholder := "", on_submit := Callable()) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	if on_submit.is_valid():
		e.text_submitted.connect(func(_t: String) -> void: on_submit.call())
		e.focus_exited.connect(on_submit)
	return e


static func check(text: String, on_toggled := Callable()) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	if on_toggled.is_valid():
		cb.toggled.connect(on_toggled)
	return cb


static func option(items: Array, on_selected := Callable()) -> OptionButton:
	var o := OptionButton.new()
	for item: String in items:
		o.add_item(item)
	o.clip_text = true
	if on_selected.is_valid():
		o.item_selected.connect(on_selected)
	return o


## Inhalt mit Innenabstand – der Standard-Rahmen für Panel-Inhalte.
static func padded(content: Control, margin := 8) -> MarginContainer:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, margin)
	m.add_child(content)
	return m


## Rollender Panel-Inhalt: ein VBox mit Innenabstand in einem ScrollContainer.
## Liefert [ScrollContainer, VBoxContainer].
static func scroll_box(separation := 6) -> Array:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := vbox(separation)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := padded(box)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(m)
	return [scroll, box]


## Fläche in einer Token-Farbe (für Leisten).
static func bar(color_token: String, margin_h := 8, margin_v := 4) -> PanelContainer:
	var p := PanelContainer.new()
	var style := Look.box(Look.c(color_token), Color.TRANSPARENT, 0)
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
	p.add_theme_stylebox_override("panel", style)
	p.set_meta("skin_bar", color_token)
	return p


## Bestätigungsdialog für Gefährliches. `on_ok` läuft nach Bestätigung.
static func confirm(parent: Node, title: String, text: String, ok_text: String, on_ok: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = title
	dialog.dialog_text = text
	dialog.ok_button_text = ok_text
	dialog.cancel_button_text = "Abbrechen"
	dialog.dialog_autowrap = true
	dialog.min_size = Vector2i(460, 0)
	dialog.confirmed.connect(on_ok)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	parent.add_child(dialog)
	dialog.popup_centered()
