extends Workspace
## Arbeitsbereich „Spieler": Spielercharaktere mit Charakterbogen.
## Mitte: der Bogen des gewählten Charakters. Links die Liste der Charaktere.
## Boni für Rettungswürfe, Fertigkeiten und passive Wahrnehmung rechnet der Bogen selbst.

var _list: ItemList
var _sheet: VBoxContainer
var _scroll: ScrollContainer
var _empty: Label
var _selected := ""
var _ids: Array[String] = []
## Felder, die sich aus anderen ergeben – nach jeder Änderung neu berechnet.
var _derived: Array[Callable] = []


func ws_id() -> String:
	return "players"


func ws_title() -> String:
	return "Spieler"


func ws_description() -> String:
	return "Spielercharaktere mit Charakterbogen und Werten"


func ws_icon() -> String:
	return "users"


func ribbon_tabs() -> Array:
	return [{"label": "Charaktere", "groups": [
		{"label": "Charakter", "buttons": [
			{"id": "new", "icon": "plus", "label": "Neuer Charakter", "tip": "Einen neuen Spielercharakter anlegen"},
			{"id": "duplicate", "icon": "copy", "label": "Duplizieren", "tip": "Den gewählten Charakter kopieren"},
			{"id": "delete", "icon": "trash", "label": "Löschen", "tip": "Den gewählten Charakter in den Papierkorb verschieben"},
		]},
		{"label": "Spiel", "buttons": [
			{"id": "place", "icon": "target", "label": "Auf die Karte", "tip": "Zu „Spiel leiten“ wechseln und die Figur per Klick auf die Karte setzen"},
			{"id": "rest", "icon": "heart", "label": "Lange Rast", "tip": "Trefferpunkte aller Charaktere auf das Maximum setzen"},
		]},
	]}]


func _ready() -> void:
	name = "PlayersWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_sheet = Ui.vbox(10)
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := Ui.padded(_sheet, 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(margin)
	_empty = Ui.wrap("Noch kein Charakter gewählt.\nLege im Ribbon mit „Neuer Charakter“ einen an.", "Hint")
	_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_empty)


func build_panels() -> Array:
	_list = ItemList.new()
	_list.fixed_icon_size = Vector2i(18, 18)
	_list.custom_minimum_size.y = 120
	_list.item_selected.connect(func(index: int) -> void: _show(_ids[index]))
	return [{"id": "characters", "title": "Charaktere", "icon": "users", "zone": "left", "control": _list}]


func ws_ready() -> void:
	Library.characters.changed.connect(_refresh_list)
	Library.campaigns_changed.connect(_refresh_list)
	_refresh_list()
	_show(_ids[0] if not _ids.is_empty() else "")


func status_items() -> Array[String]:
	return ["%d Charaktere" % Library.characters.items.size()]


func on_tool(id: String, _pressed: bool) -> void:
	var character := Library.characters.get_item(_selected)
	match id:
		"new":
			var fresh := _blank()
			if Library.active_campaign:
				fresh["campaign_id"] = Library.active_campaign.id
			_selected = Library.characters.add(fresh)
			_refresh_list()
			_show(_selected)
		"duplicate":
			if not character.is_empty():
				var copy: Dictionary = character.duplicate(true)
				copy["id"] = ""
				copy["name"] = String(character["name"]) + " (Kopie)"
				_selected = Library.characters.add(copy)
				_refresh_list()
				_show(_selected)
		"delete":
			if not character.is_empty():
				Ui.confirm(self, "Charakter löschen", "„%s“ löschen? Der Bogen landet im Papierkorb." % character["name"], "Löschen", func() -> void:
					Library.characters.remove(character["id"])
					_show(_ids[0] if not _ids.is_empty() else ""))
		"place":
			if not character.is_empty():
				shell.show_workspace("play")
				shell.workspace("play").call("begin_place", "character", character)
		"rest":
			for c: Dictionary in Library.characters.items.values():
				c["hp"] = c.get("hp_max", 0)
				c["hp_temp"] = 0
				Library.characters.touch(c["id"])
			_show(_selected)
			say("Lange Rast: Alle Charaktere haben wieder volle Trefferpunkte.")


func select_id(id: String) -> void:
	_show(id)
	_refresh_list()


static func _blank() -> Dictionary:
	return {"id": "", "name": "Neuer Charakter", "player": "", "class": "Kämpfer", "level": 1, "race": "Mensch",
		"background": "", "alignment": "", "campaign_id": "", "color": "#4d8fe0", "image": "",
		"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10,
		"save_prof": [], "skill_prof": [], "skill_expert": [],
		"ac": 10, "hp_max": 10, "hp": 10, "hp_temp": 0, "speed": 30, "initiative_misc": 0, "darkvision": 0,
		"hit_dice": "1d10", "attacks": "", "spells": "", "features": "", "equipment": "", "notes": "",
		"gold": 0}


func _refresh_list() -> void:
	_list.clear()
	_ids.clear()
	for c: Dictionary in Library.characters.sorted():
		var index := _list.add_item("%s   ·   %s %d" % [c.get("name", ""), c.get("class", ""), int(c.get("level", 1))], Icons.get_icon("user"))
		_list.set_item_icon_modulate(index, Color.from_string(c.get("color", ""), Look.c("sel")))
		_ids.append(c["id"])
		if c["id"] == _selected:
			_list.select(index)


# --- Bogen ----------------------------------------------------------------------------------

func _show(id: String) -> void:
	_selected = id if Library.characters.has(id) else ""
	var c := Library.characters.get_item(_selected)
	for child in _sheet.get_children():
		_sheet.remove_child(child)
		child.queue_free()
	_derived.clear()
	_empty.visible = c.is_empty()
	_scroll.visible = not c.is_empty()
	if ribbon:
		for tool: String in ["duplicate", "delete", "place"]:
			ribbon.set_disabled(tool, c.is_empty())
	if c.is_empty():
		return

	# Kopf
	var head := Ui.hbox(16)
	_sheet.add_child(head)
	var identity := Ui.vbox(6)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.size_flags_stretch_ratio = 1.4
	head.add_child(identity)
	var name_edit := _text(c, "name")
	name_edit.add_theme_font_size_override("font_size", 22)
	name_edit.add_theme_font_override("font", Look.font_head)
	identity.add_child(name_edit)
	var line := Ui.hbox(8)
	identity.add_child(line)
	for entry: Array in [["class", "Klasse"], ["race", "Volk"], ["background", "Hintergrund"], ["player", "Spieler"]]:
		var edit := _text(c, entry[0])
		edit.placeholder_text = entry[1]
		edit.tooltip_text = entry[1]
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(edit)
	var meta := Ui.hbox(8)
	identity.add_child(meta)
	var level := _number(c, "level", 1, 20)
	level.prefix = "Stufe"
	meta.add_child(level)
	var campaigns: Array = [{"id": "", "name": "Keine Kampagne"}]
	for campaign in Library.campaigns:
		campaigns.append({"id": campaign.id, "name": campaign.name})
	var campaign_option := Ui.option(campaigns.map(func(e: Dictionary) -> String: return e["name"]), func(index: int) -> void:
		c["campaign_id"] = campaigns[index]["id"]
		_changed(c))
	for i in campaigns.size():
		if campaigns[i]["id"] == c.get("campaign_id", ""):
			campaign_option.select(i)
	campaign_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.add_child(campaign_option)
	var color := ColorPickerButton.new()
	color.color = Color.from_string(c.get("color", ""), Look.c("sel"))
	color.edit_alpha = false
	color.custom_minimum_size = Vector2(60, 28)
	color.tooltip_text = "Farbe der Figur auf der Karte"
	color.popup_closed.connect(func() -> void:
		c["color"] = "#" + color.color.to_html(false)
		_changed(c)
		_refresh_list())
	meta.add_child(color)

	var vitals := GridContainer.new()
	vitals.columns = 4
	vitals.add_theme_constant_override("h_separation", 8)
	vitals.add_theme_constant_override("v_separation", 6)
	vitals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(vitals)
	for entry: Array in [["ac", "Rüstungsklasse", 0, 40], ["hp", "Trefferpunkte", 0, 999], ["hp_max", "TP maximal", 1, 999],
			["hp_temp", "Temporäre TP", 0, 999], ["speed", "Bewegung (ft)", 0, 200], ["initiative_misc", "Initiative ±", -10, 20],
			["darkvision", "Dunkelsicht (ft)", 0, 300], ["gold", "Gold", 0, 9999999]]:
		vitals.add_child(_stat_box(entry[1], _number(c, entry[0], entry[2], entry[3])))

	var derived_row := Ui.hbox(8)
	_sheet.add_child(derived_row)
	var prof_label := _fact(derived_row, "Übungsbonus")
	var ini_label := _fact(derived_row, "Initiative")
	var passive_label := _fact(derived_row, "Passive Wahrnehmung")
	var hit_dice := _text(c, "hit_dice")
	hit_dice.placeholder_text = "Trefferwürfel"
	hit_dice.tooltip_text = "Trefferwürfel"
	hit_dice.custom_minimum_size.x = 120
	derived_row.add_child(Ui.spacer())
	derived_row.add_child(Ui.label("Trefferwürfel", "Dim"))
	derived_row.add_child(hit_dice)
	_derived.append(func() -> void:
		var prof := Rules.proficiency(int(c.get("level", 1)))
		prof_label.text = Rules.signed(prof)
		ini_label.text = Rules.signed(Rules.modifier(int(c.get("dex", 10))) + int(c.get("initiative_misc", 0)))
		var perception := Rules.modifier(int(c.get("wis", 10)))
		if "Wahrnehmung" in c.get("skill_prof", []):
			perception += prof * (2 if "Wahrnehmung" in c.get("skill_expert", []) else 1)
		passive_label.text = str(10 + perception))

	# Drei Spalten: Attribute und Rettungswürfe · Fertigkeiten · Texte
	var columns := Ui.hbox(18)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sheet.add_child(columns)

	var left := Ui.vbox(6)
	left.custom_minimum_size.x = 250
	columns.add_child(left)
	left.add_child(Ui.section("Attribute und Rettungswürfe"))
	for ability: String in Rules.ABILITIES:
		var row := Ui.hbox(8)
		left.add_child(row)
		var caption := Ui.label(Rules.ABILITY_NAMES[ability])
		caption.custom_minimum_size.x = 92
		row.add_child(caption)
		var score := _number(c, ability, 1, 30)
		score.custom_minimum_size.x = 74
		row.add_child(score)
		var mod := Ui.label("", "Mono")
		mod.custom_minimum_size.x = 30
		mod.tooltip_text = "Modifikator"
		row.add_child(mod)
		var save := Ui.check("")
		save.tooltip_text = "Im Rettungswurf geübt"
		save.set_pressed_no_signal(ability in c.get("save_prof", []))
		save.toggled.connect(func(on: bool) -> void:
			_toggle(c, "save_prof", ability, on))
		row.add_child(save)
		var save_value := Ui.label("", "Mono")
		save_value.tooltip_text = "Rettungswurf"
		row.add_child(save_value)
		_derived.append(func() -> void:
			var value := Rules.modifier(int(c.get(ability, 10)))
			mod.text = Rules.signed(value)
			if ability in c.get("save_prof", []):
				value += Rules.proficiency(int(c.get("level", 1)))
			save_value.text = "RW " + Rules.signed(value))

	var middle := Ui.vbox(2)
	middle.custom_minimum_size.x = 270
	columns.add_child(middle)
	middle.add_child(Ui.section("Fertigkeiten"))
	middle.add_child(Ui.hint("Erstes Häkchen: geübt. Zweites: Expertise."))
	for skill: String in Rules.SKILLS:
		var ability: String = Rules.SKILLS[skill]
		var row := Ui.hbox(4)
		middle.add_child(row)
		var prof := Ui.check("")
		prof.tooltip_text = "Geübt"
		prof.set_pressed_no_signal(skill in c.get("skill_prof", []))
		prof.toggled.connect(func(on: bool) -> void: _toggle(c, "skill_prof", skill, on))
		row.add_child(prof)
		var expert := Ui.check("")
		expert.tooltip_text = "Expertise (doppelter Übungsbonus)"
		expert.set_pressed_no_signal(skill in c.get("skill_expert", []))
		expert.toggled.connect(func(on: bool) -> void: _toggle(c, "skill_expert", skill, on))
		row.add_child(expert)
		var value := Ui.label("", "Mono")
		value.custom_minimum_size.x = 30
		row.add_child(value)
		row.add_child(Ui.label(skill))
		row.add_child(Ui.label("(%s)" % Rules.ABILITY_SHORT[ability], "Hint"))
		_derived.append(func() -> void:
			var bonus := Rules.modifier(int(c.get(ability, 10)))
			if skill in c.get("skill_prof", []):
				bonus += Rules.proficiency(int(c.get("level", 1))) * (2 if skill in c.get("skill_expert", []) else 1)
			value.text = Rules.signed(bonus))

	var right := Ui.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	for entry: Array in [["attacks", "Angriffe", "z. B. Langschwert +5, 1d8+3 Hieb", 90], ["spells", "Zauber", "Zauberplätze, vorbereitete Zauber, Rettungswurf-SG", 110],
			["features", "Merkmale und Talente", "", 110], ["equipment", "Ausrüstung", "", 110], ["notes", "Notizen", "Hintergrund, Bindungen, Ziele", 110]]:
		right.add_child(Ui.section(entry[1]))
		var edit := TextEdit.new()
		edit.text = c.get(entry[0], "")
		edit.placeholder_text = entry[2]
		edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		edit.custom_minimum_size.y = entry[3]
		var key: String = entry[0]
		edit.focus_exited.connect(func() -> void:
			if edit.text != c.get(key, ""):
				c[key] = edit.text
				_changed(c))
		right.add_child(edit)
	_recalculate()


func _recalculate() -> void:
	for update in _derived:
		update.call()


func _changed(c: Dictionary) -> void:
	Library.characters.touch(c["id"])
	_recalculate()


func _toggle(c: Dictionary, key: String, value: String, on: bool) -> void:
	var list: Array = c.get(key, [])
	if on and value not in list:
		list.append(value)
	elif not on:
		list.erase(value)
	c[key] = list
	_changed(c)


func _text(c: Dictionary, key: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = str(c.get(key, ""))
	var commit := func() -> void:
		if edit.text != str(c.get(key, "")):
			c[key] = edit.text.strip_edges()
			_changed(c)
			if key in ["name", "class"]:
				_refresh_list()
	edit.text_submitted.connect(func(_t: String) -> void: commit.call())
	edit.focus_exited.connect(commit)
	return edit


func _number(c: Dictionary, key: String, minimum: float, maximum: float) -> SpinBox:
	var spin := Ui.spin(minimum, maximum, 1)
	spin.set_value_no_signal(float(c.get(key, 0)))
	spin.value_changed.connect(func(value: float) -> void:
		c[key] = int(value)
		_changed(c)
		if key == "level":
			_refresh_list())
	return spin


func _stat_box(caption: String, field: Control) -> Control:
	var box := Ui.vbox(2)
	var label := Ui.label(caption, "Head")
	label.uppercase = true
	box.add_child(label)
	field.custom_minimum_size.x = 110
	box.add_child(field)
	return box


func _fact(parent: Control, caption: String) -> Label:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Look.box(Look.c("panel"), Look.c("line_soft"), 4, 1, 8))
	var row := Ui.hbox(8)
	panel.add_child(row)
	row.add_child(Ui.label(caption, "Dim"))
	var value := Ui.label("", "Mono")
	value.add_theme_font_size_override("font_size", 16)
	row.add_child(value)
	parent.add_child(panel)
	return value
