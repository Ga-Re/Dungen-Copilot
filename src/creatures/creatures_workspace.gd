extends Workspace
## Arbeitsbereich „Kreaturen": Bestiarium (SRD der gewählten Ausgabe) und eigene NSCs – Händler, Dorfbewohner,
## Gegner, Monster. Mitte: Suchfeld und Liste. Links der Browser, rechts der Wertekasten.
## SRD-Einträge sind fest; „Duplizieren" macht daraus eine eigene, bearbeitbare Kreatur.

const ROLES := ["Gegner", "Monster", "Händler", "Dorfbewohner", "Verbündeter", "Auftraggeber", "Sonstiges"]
const SIZES := ["Tiny", "Small", "Medium", "Large", "Huge", "Gargantuan"]
const BLOCKS := [["traits", "Merkmale"], ["actions", "Aktionen"], ["reactions", "Reaktionen"], ["legendary", "Legendäre Aktionen"]]

var _catalog: CatalogView
var _browser: CategoryTree
var _sheet: RichTextLabel
var _selected := ""


func ws_id() -> String:
	return "creatures"


func ws_title() -> String:
	return "Kreaturen"


func ws_description() -> String:
	return "Bestiarium und eigene NSCs: Händler, Dorfbewohner, Gegner, Monster"


func ws_icon() -> String:
	return "dragon"


func zone_sizes() -> Dictionary:
	return {"right": 520.0, "left": 230.0}


func ribbon_tabs() -> Array:
	return [{"label": "Bestiarium", "groups": [
		{"label": "Eigene", "buttons": [
			{"id": "new", "icon": "plus", "label": "Neuer NSC", "tip": "Eine eigene Kreatur oder einen NSC von Grund auf anlegen"},
			{"id": "duplicate", "icon": "copy", "label": "Duplizieren", "tip": "Die gewählte Kreatur als eigene, bearbeitbare Kopie anlegen"},
			{"id": "edit", "icon": "pencil", "label": "Bearbeiten", "tip": "Die gewählte eigene Kreatur bearbeiten"},
			{"id": "delete", "icon": "trash", "label": "Löschen", "tip": "Die gewählte eigene Kreatur in den Papierkorb verschieben"},
		]},
		{"label": "Spiel", "buttons": [
			{"id": "place", "icon": "target", "label": "Auf die Karte", "tip": "Zu „Spiel leiten“ wechseln und die Kreatur per Klick auf die Karte setzen"},
			{"id": "window", "icon": "detach", "label": "Eigenes Fenster", "tip": "Den Wertekasten in einem eigenen Fenster öffnen"},
		]},
	]}]


func _ready() -> void:
	name = "CreaturesWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog = CatalogView.new(true, "Kreatur suchen (Name, Art, Fähigkeit) …")
	_catalog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog.search.custom_minimum_size.x = 360
	_catalog.set_empty_text("Keine Kreatur gefunden.")
	_catalog.query_changed.connect(func(_text: String) -> void: _refresh())
	_catalog.selected.connect(_show)
	_catalog.activated.connect(func(_id: String) -> void: on_tool("place", true))
	add_child(_catalog)


func build_panels() -> Array:
	_browser = CategoryTree.new()
	_browser.picked.connect(func(_id: String) -> void: _refresh())
	_sheet = RichTextLabel.new()
	_sheet.bbcode_enabled = true
	_sheet.selection_enabled = true
	return [
		{"id": "browser", "title": "Browser", "icon": "folder", "zone": "left", "control": _browser},
		{"id": "sheet", "title": "Wertekasten", "icon": "scroll", "zone": "right", "control": Ui.padded(_sheet, 14)},
	]


func ws_ready() -> void:
	Library.srd_loaded.connect(_refresh)
	Library.creatures.changed.connect(_refresh)
	_refresh()
	_show("")


func status_items() -> Array[String]:
	return ["%d eigene · %d aus dem SRD" % [Library.creatures.items.size(), Library.srd_creatures.size()]]


func on_tool(id: String, _pressed: bool) -> void:
	var creature := Library.creature(_selected)
	match id:
		"new":
			_edit(_blank(), true)
		"duplicate":
			if not creature.is_empty():
				var copy: Dictionary = creature.duplicate(true)
				copy.erase("_s")
				copy["id"] = ""
				copy["source"] = "Eigene"
				copy["name"] = String(creature.get("name", "")) + " (Kopie)"
				copy["role"] = copy.get("role", "Gegner")
				_edit(copy, true)
		"edit":
			if Library.creatures.has(_selected):
				_edit(creature, false)
			else:
				say("SRD-Kreaturen sind fest. Mit „Duplizieren“ legst du eine bearbeitbare Kopie an.")
		"delete":
			if Library.creatures.has(_selected):
				Ui.confirm(self, "Kreatur löschen", "„%s“ löschen? Figuren in Szenen bleiben erhalten, verlieren aber den Wertekasten." % creature.get("name", ""), "Löschen", func() -> void:
					Library.creatures.remove(creature["id"])
					_show(""))
		"place":
			if not creature.is_empty():
				shell.show_workspace("play")
				shell.workspace("play").call("begin_place", "creature", creature)
		"window":
			if not creature.is_empty():
				CreatureText.open_window(self, creature)


static func _blank() -> Dictionary:
	return {"id": "", "name": "Neuer NSC", "source": "Eigene", "role": "Dorfbewohner", "size": "Medium", "type": "humanoid",
		"alignment": "neutral", "ac": 10, "ac_note": "", "hp": 4, "hit_dice": "1d8", "speed": "30 ft.",
		"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10, "saves": "", "skills": "",
		"vulnerabilities": "", "resistances": "", "immunities": "", "condition_immunities": "",
		"senses": "passive Perception 10", "darkvision": 0, "languages": "Common", "cr": 0, "xp": 10,
		"traits": [], "actions": [], "reactions": [], "legendary": [], "notes": "", "image": ""}


# --- Liste ----------------------------------------------------------------------------------

func _refresh() -> void:
	var filter := _catalog.search.text.strip_edges().to_lower()
	var terms := filter.split(" ", false)
	var pick := _browser.current
	var items: Array = []
	var by_type := {}
	var by_role := {}
	var all := CreatureText.all_creatures()
	for c: Dictionary in all:
		var own := Library.creatures.has(c["id"])
		var type := String(c.get("type", "")).split(" (")[0]
		by_type[type] = int(by_type.get(type, 0)) + 1
		if own:
			var role := String(c.get("role", "Sonstiges"))
			by_role[role] = int(by_role.get(role, 0)) + 1
		if pick == "own" and not own:
			continue
		if pick == "srd" and own:
			continue
		if pick.begins_with("type:") and type != pick.trim_prefix("type:"):
			continue
		if pick.begins_with("role:") and (not own or String(c.get("role", "Sonstiges")) != pick.trim_prefix("role:")):
			continue
		if not terms.is_empty():
			var haystack: String = c.get("_s", "") if c.has("_s") else Library.creature_search_text(c)
			var hit := true
			for term in terms:
				if not haystack.contains(term):
					hit = false
			if not hit:
				continue
		items.append({"id": c["id"], "title": c.get("name", ""), "icon": "user" if own else "dragon",
				"sub": "HG %s  ·  %s  ·  RK %s  ·  %s TP" % [Rules.cr_text(float(c.get("cr", 0))), CreatureText.subtitle(c).split(",")[0], str(int(c.get("ac", 0))), str(int(c.get("hp", 0)))]})
	_catalog.set_items(items, _selected)
	if not Library.srd_ready:
		_catalog.count_label.text = "Bestiarium wird geladen …"

	var roles: Array = []
	for role: String in ROLES:
		if by_role.has(role):
			roles.append({"id": "role:" + role, "label": role, "icon": "user", "count": by_role[role]})
	var types: Array = []
	var type_names: Array = by_type.keys()
	type_names.sort()
	for type: String in type_names:
		types.append({"id": "type:" + type, "label": type.capitalize(), "icon": "dragon", "count": by_type[type]})
	_browser.set_categories([
		{"id": "", "label": "Alle", "icon": "book", "count": all.size()},
		{"id": "own", "label": "Eigene NSCs", "icon": "user", "count": Library.creatures.items.size(), "children": roles},
		{"id": "srd", "label": "SRD 5.2" if Library.rules_edition() == "2024" else "SRD 5.1", "icon": "dragon", "count": Library.srd_creatures.size(), "children": types},
	])


func _show(id: String) -> void:
	_selected = id
	var creature := Library.creature(id)
	var own := Library.creatures.has(id)
	if ribbon:
		ribbon.set_disabled("edit", not own)
		ribbon.set_disabled("delete", not own)
		for tool: String in ["duplicate", "place", "window"]:
			ribbon.set_disabled(tool, creature.is_empty())
	if creature.is_empty():
		_sheet.text = "[color=#%s]Wähle eine Kreatur. Ein Doppelklick wechselt zu „Spiel leiten“ und setzt sie auf die Karte.\n\nDie SRD-Wertekästen sind englisch. Eigene NSCs legst du mit „Neuer NSC“ an oder duplizierst einen vorhandenen Eintrag.[/color]" % Look.c("fg_dim").to_html(false)
	else:
		_sheet.text = CreatureText.bbcode(creature)
		_sheet.scroll_to_line(0)


## Springt zu einer Kreatur (von anderen Arbeitsbereichen aus).
func select_id(id: String) -> void:
	_browser.current = ""
	_catalog.search.text = ""
	_refresh()
	_catalog.select_id(id)
	_show(id)


# --- Bearbeiten -------------------------------------------------------------------------------

## Formular für eine eigene Kreatur. Merkmale und Aktionen stehen als Text: ein Absatz je Eintrag,
## „Name. Beschreibung".
func _edit(creature: Dictionary, is_new: bool) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Neue Kreatur" if is_new else "Kreatur bearbeiten"
	dialog.ok_button_text = "Speichern"
	dialog.cancel_button_text = "Abbrechen"
	dialog.min_size = Vector2i(760, 720)
	var parts := Ui.scroll_box(6)
	var box: VBoxContainer = parts[1]
	(parts[0] as Control).custom_minimum_size = Vector2(740, 640)
	dialog.add_child(parts[0])

	var fields := {}
	var add_text := func(key: String, label: String, placeholder := "") -> void:
		var edit := Ui.line_edit(placeholder)
		edit.text = str(creature.get(key, ""))
		fields[key] = edit
		box.add_child(Ui.row(label, edit, 150))
	var add_number := func(key: String, label: String, minimum: float, maximum: float, step := 1.0) -> void:
		var spin := Ui.spin(minimum, maximum, step)
		spin.value = float(creature.get(key, 0))
		fields[key] = spin
		box.add_child(Ui.row(label, spin, 150))

	box.add_child(Ui.section("Allgemein"))
	add_text.call("name", "Name")
	var role := Ui.option(ROLES)
	role.select(maxi(0, ROLES.find(creature.get("role", "Gegner"))))
	box.add_child(Ui.row("Rolle", role, 150))
	var size := Ui.option(SIZES)
	size.select(maxi(0, SIZES.find(creature.get("size", "Medium"))))
	box.add_child(Ui.row("Größe", size, 150))
	add_text.call("type", "Art", "z. B. humanoid, beast, undead")
	add_text.call("alignment", "Gesinnung")

	box.add_child(Ui.section("Kampfwerte"))
	add_number.call("ac", "Rüstungsklasse", 0, 40)
	add_text.call("ac_note", "RK-Hinweis", "z. B. Kettenhemd, Schild")
	add_number.call("hp", "Trefferpunkte", 1, 2000)
	add_text.call("hit_dice", "Trefferwürfel", "z. B. 3d8+6")
	add_text.call("speed", "Bewegung", "z. B. 30 ft., fly 60 ft.")
	add_number.call("cr", "Herausforderungsgrad", 0, 30, 0.125)
	add_number.call("xp", "Erfahrungspunkte", 0, 200000)

	box.add_child(Ui.section("Attribute"))
	var ability_row := Ui.hbox(6)
	box.add_child(ability_row)
	for ability: String in Rules.ABILITIES:
		var column := Ui.vbox(2)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var caption := Ui.label(Rules.ABILITY_SHORT[ability], "Head")
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		var spin := Ui.spin(1, 30, 1)
		spin.value = float(creature.get(ability, 10))
		spin.alignment = HORIZONTAL_ALIGNMENT_CENTER
		fields[ability] = spin
		column.add_child(spin)
		ability_row.add_child(column)

	box.add_child(Ui.section("Weitere Angaben"))
	add_text.call("saves", "Rettungswürfe", "z. B. DEX +5, WIS +3")
	add_text.call("skills", "Fertigkeiten", "z. B. Stealth +6, Perception +3")
	add_text.call("resistances", "Resistenzen")
	add_text.call("immunities", "Immunitäten")
	add_text.call("vulnerabilities", "Anfälligkeiten")
	add_text.call("condition_immunities", "Zustandsimmunitäten")
	add_text.call("senses", "Sinne")
	add_number.call("darkvision", "Dunkelsicht (Felder)", 0, 60)
	add_text.call("languages", "Sprachen")

	var block_edits := {}
	for block: Array in BLOCKS:
		box.add_child(Ui.section(block[1]))
		var edit := TextEdit.new()
		var lines: Array[String] = []
		for entry: Dictionary in creature.get(block[0], []):
			lines.append("%s. %s" % [entry.get("name", ""), String(entry.get("desc", "")).replace("\n", " ")])
		edit.text = "\n".join(lines)
		edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		edit.custom_minimum_size.y = 90 if block[0] != "actions" else 130
		edit.placeholder_text = "Ein Absatz je Eintrag: „Name. Beschreibung“"
		block_edits[block[0]] = edit
		box.add_child(edit)

	box.add_child(Ui.section("Notizen"))
	var notes := TextEdit.new()
	notes.text = creature.get("notes", "")
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.custom_minimum_size.y = 90
	notes.placeholder_text = "Auftreten, Motive, Geheimnisse, Waren und Preise …"
	box.add_child(notes)

	dialog.confirmed.connect(func() -> void:
		for key: String in fields:
			var field: Control = fields[key]
			creature[key] = (field as SpinBox).value if field is SpinBox else (field as LineEdit).text.strip_edges()
		for key: String in ["ac", "hp", "xp", "darkvision", "str", "dex", "con", "int", "wis", "cha"]:
			creature[key] = int(creature[key])
		creature["role"] = ROLES[role.selected]
		creature["size"] = SIZES[size.selected]
		creature["notes"] = notes.text
		creature["source"] = "Eigene"
		for key: String in block_edits:
			var list: Array = []
			for line: String in (block_edits[key] as TextEdit).text.split("\n", false):
				var cut := line.find(". ")
				if cut < 0:
					list.append({"name": line.strip_edges().trim_suffix("."), "desc": ""})
				else:
					list.append({"name": line.left(cut).strip_edges(), "desc": line.substr(cut + 2).strip_edges()})
			creature[key] = list
		if String(creature.get("name", "")).is_empty():
			creature["name"] = "Ohne Namen"
		if is_new:
			_selected = Library.creatures.add(creature)
		else:
			Library.creatures.touch(creature["id"])
		_refresh()
		_catalog.select_id(_selected)
		_show(_selected)
		say("Kreatur „%s“ gespeichert." % creature["name"]))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
