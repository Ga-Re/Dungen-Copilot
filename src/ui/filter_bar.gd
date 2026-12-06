class_name FilterBar
extends HBoxContainer
## Filterzeile eines Katalogs: je Merkmal (Typ, Biom, Tag …) ein Auswahlfeld mit Zählern.
## Der Arbeitsbereich meldet die vorhandenen Werte, fragt mit `accepts` ab und filtert selbst.

signal changed

var _buttons: Dictionary = {}
var _labels: Dictionary = {}
var _values: Dictionary = {}
var _reset: Button


func _init() -> void:
	add_theme_constant_override("separation", 6)
	_reset = Ui.icon_button("close", "Alle Filter zurücksetzen", clear)
	_reset.visible = false
	add_child(_reset)


func add_filter(key: String, label: String) -> void:
	var button := OptionButton.new()
	button.custom_minimum_size.x = 132
	button.clip_text = true
	button.fit_to_longest_item = false
	button.tooltip_text = "Nach %s filtern" % label
	button.item_selected.connect(func(index: int) -> void:
		_values[key] = String(button.get_item_metadata(index))
		_sync()
		changed.emit())
	add_child(button)
	move_child(_reset, get_child_count() - 1)
	_buttons[key] = button
	_labels[key] = label
	_values[key] = ""
	set_counts(key, {})


## Vorhandene Werte mit Anzahl: { "Wald": 3, … }
func set_counts(key: String, counts: Dictionary) -> void:
	var button: OptionButton = _buttons[key]
	var current: String = _values[key]
	button.clear()
	button.add_item("%s: alle" % _labels[key])
	button.set_item_metadata(0, "")
	var names: Array = counts.keys()
	if not current.is_empty() and current not in names:
		names.append(current)
	names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for value: String in names:
		button.add_item("%s  (%d)" % [value, int(counts.get(value, 0))])
		button.set_item_metadata(button.item_count - 1, value)
		if value == current:
			button.select(button.item_count - 1)
	button.disabled = names.is_empty()


func value(key: String) -> String:
	return _values.get(key, "")


func set_value(key: String, text: String) -> void:
	_values[key] = text
	_sync()


## True, wenn der Eintrag zum Filter passt. `item_value` ist ein Text oder eine Liste (Tags).
func accepts(key: String, item_value: Variant) -> bool:
	var wanted: String = _values.get(key, "")
	if wanted.is_empty():
		return true
	if item_value is Array:
		return wanted in item_value
	return String(item_value) == wanted


func clear() -> void:
	for key: String in _values:
		_values[key] = ""
	_sync()
	changed.emit()


func _sync() -> void:
	var any := false
	for key: String in _buttons:
		var button: OptionButton = _buttons[key]
		any = any or not String(_values[key]).is_empty()
		for i in button.item_count:
			if String(button.get_item_metadata(i)) == _values[key]:
				button.select(i)
	_reset.visible = any
