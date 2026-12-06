class_name CreatureText
extends RefCounted
## Setzt den Wertekasten einer Kreatur als BBCode für RichTextLabel.


static func subtitle(c: Dictionary) -> String:
	var parts: Array[String] = []
	var kind := ("%s %s" % [c.get("size", ""), c.get("type", "")]).strip_edges()
	if not kind.is_empty():
		parts.append(kind)
	if not String(c.get("alignment", "")).is_empty():
		parts.append(c["alignment"])
	return ", ".join(parts)


static func bbcode(c: Dictionary) -> String:
	if c.is_empty():
		return ""
	var accent := Look.c("accent").to_html(false)
	var lines: Array[String] = []
	lines.append("[font_size=22][b]%s[/b][/font_size]" % c.get("name", ""))
	lines.append("[i]%s[/i]" % subtitle(c))
	lines.append("")
	var ac := str(int(c.get("ac", 10)))
	if not String(c.get("ac_note", "")).is_empty():
		ac += " (%s)" % c["ac_note"]
	lines.append("[b]Rüstungsklasse[/b] " + ac)
	var hp := str(int(c.get("hp", 1)))
	if not String(c.get("hit_dice", "")).is_empty():
		hp += " (%s)" % c["hit_dice"]
	lines.append("[b]Trefferpunkte[/b] " + hp)
	lines.append("[b]Bewegung[/b] " + String(c.get("speed", "")))
	lines.append("")
	var cells: Array[String] = []
	for ability: String in Rules.ABILITIES:
		var score := int(c.get(ability, 10))
		cells.append("[cell][center][b]%s[/b]\n%d (%s)[/center][/cell]" % [Rules.ABILITY_SHORT[ability], score, Rules.signed(Rules.modifier(score))])
	lines.append("[table=6]%s[/table]" % "".join(cells))
	lines.append("")
	for row: Array in [["Rettungswürfe", "saves"], ["Fertigkeiten", "skills"], ["Anfälligkeiten", "vulnerabilities"],
			["Resistenzen", "resistances"], ["Immunitäten", "immunities"], ["Zustandsimmunitäten", "condition_immunities"],
			["Sinne", "senses"], ["Sprachen", "languages"]]:
		var value := String(c.get(row[1], ""))
		if not value.is_empty():
			lines.append("[b]%s[/b] %s" % [row[0], value])
	var cr := "[b]Herausforderung[/b] %s" % Rules.cr_text(float(c.get("cr", 0)))
	if int(c.get("xp", 0)) > 0:
		cr += " (%d EP)" % int(c["xp"])
	lines.append(cr)
	for section: Array in [["", "traits"], ["Aktionen", "actions"], ["Reaktionen", "reactions"], ["Legendäre Aktionen", "legendary"]]:
		var entries: Array = c.get(section[1], [])
		if entries.is_empty():
			continue
		lines.append("")
		if not String(section[0]).is_empty():
			lines.append("[color=#%s][font_size=17][b]%s[/b][/font_size][/color]" % [accent, section[0]])
		for entry: Dictionary in entries:
			lines.append("[b][i]%s.[/i][/b] %s" % [entry.get("name", ""), String(entry.get("desc", "")).replace("[", "[lb]")])
			lines.append("")
	if not String(c.get("notes", "")).is_empty():
		lines.append("[color=#%s][font_size=17][b]Notizen[/b][/font_size][/color]" % accent)
		lines.append(String(c["notes"]).replace("[", "[lb]"))
	lines.append("")
	lines.append("[color=#%s][font_size=12]Quelle: %s[/font_size][/color]" % [Look.c("fg_faint").to_html(false), c.get("source", "Eigene")])
	return "\n".join(lines)


## Alle Kreaturen (eigene zuerst, dann SRD), nach Name sortiert.
static func all_creatures() -> Array:
	var list: Array = Library.creatures.sorted()
	list.append_array(Library.srd_creatures)
	return list


## Öffnet den Wertekasten in einem eigenen Fenster.
static func open_window(parent: Node, c: Dictionary) -> void:
	var window := Window.new()
	window.title = c.get("name", "Kreatur")
	window.theme = Look.theme
	window.size = Vector2i(520, 720)
	window.close_requested.connect(window.queue_free)
	var background := PanelContainer.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	window.add_child(background)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.selection_enabled = true
	text.text = bbcode(c)
	background.add_child(Ui.padded(text, 14))
	parent.add_child(window)
	window.popup_centered()
