extends Workspace
## Arbeitsbereich „Kompendium": Regeln, Zauber, Gegenstände und Kreaturen nachschlagen.
## Mitte: Suchfeld und Trefferliste. Links die Kategorien, rechts der Artikel.
## Die Volltextsuche läuft in einem Worker-Thread, die Oberfläche bleibt dabei flüssig.

const MAX_RESULTS := 400
const NOTE_CATEGORY := "Eigene Notizen"
const CREATURE_CATEGORY := "Kreaturen"

var _catalog: CatalogView
var _browser: CategoryTree
var _article: RichTextLabel
var _title: Label
var _debounce: Timer
var _search_id := 0
var _selected := ""
## ID -> Eintrag der aktuellen Trefferliste
var _results: Dictionary = {}


func ws_id() -> String:
	return "compendium"


func ws_title() -> String:
	return "Kompendium"


func ws_description() -> String:
	return "Regeln, Zauber, Gegenstände und Kreaturen mit Volltextsuche"


func ws_icon() -> String:
	return "book"


func zone_sizes() -> Dictionary:
	return {"right": 560.0, "left": 230.0}


func ribbon_tabs() -> Array:
	return [{"label": "Nachschlagen", "groups": [
		{"label": "Eigene Notizen", "buttons": [
			{"id": "new", "icon": "plus", "label": "Neue Notiz", "tip": "Einen eigenen Eintrag anlegen (Hausregel, Ort, Gerücht …)"},
			{"id": "edit", "icon": "pencil", "label": "Bearbeiten", "tip": "Die gewählte eigene Notiz bearbeiten"},
			{"id": "delete", "icon": "trash", "label": "Löschen", "tip": "Die gewählte eigene Notiz in den Papierkorb verschieben"},
		]},
		{"label": "Artikel", "buttons": [
			{"id": "copy", "icon": "copy", "label": "Kopieren", "tip": "Den Text des Artikels in die Zwischenablage kopieren"},
		]},
	]}]


func _ready() -> void:
	name = "CompendiumWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog = CatalogView.new(true, "Volltextsuche: z. B. „fire damage“, „grappled“, „potion“ …")
	_catalog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catalog.search.custom_minimum_size.x = 420
	_catalog.set_empty_text("Keine Treffer.")
	_catalog.query_changed.connect(func(_text: String) -> void: _debounce.start())
	_catalog.selected.connect(_show)
	add_child(_catalog)
	_debounce = Timer.new()
	_debounce.one_shot = true
	_debounce.wait_time = 0.12
	_debounce.timeout.connect(_search)
	add_child(_debounce)


func build_panels() -> Array:
	_browser = CategoryTree.new()
	_browser.picked.connect(func(_id: String) -> void: _search())
	var box := Ui.vbox(6)
	_title = Ui.wrap("", "Title")
	box.add_child(_title)
	_article = RichTextLabel.new()
	_article.bbcode_enabled = true
	_article.selection_enabled = true
	_article.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_article)
	return [
		{"id": "browser", "title": "Kategorien", "icon": "folder", "zone": "left", "control": _browser},
		{"id": "article", "title": "Artikel", "icon": "scroll", "zone": "right", "control": Ui.padded(box, 14)},
	]


func ws_ready() -> void:
	Library.srd_loaded.connect(_search)
	Library.notes.changed.connect(_search)
	Library.creatures.changed.connect(_search)
	_search()
	_show("")


func ws_activated() -> void:
	_catalog.search.grab_focus.call_deferred()


func status_items() -> Array[String]:
	return ["%d Einträge" % (Library.srd_entries.size() + Library.srd_creatures.size() + Library.notes.items.size() + Library.creatures.items.size())]


func on_tool(id: String, _pressed: bool) -> void:
	match id:
		"new":
			_edit_note({})
		"edit":
			if Library.notes.has(_selected):
				_edit_note(Library.notes.get_item(_selected))
			else:
				say("Nur eigene Notizen lassen sich bearbeiten. SRD-Einträge sind fest.")
		"delete":
			if Library.notes.has(_selected):
				var note := Library.notes.get_item(_selected)
				Ui.confirm(self, "Notiz löschen", "Notiz „%s“ löschen? Sie landet im Papierkorb." % note.get("name", ""), "Löschen", func() -> void:
					Library.notes.remove(note["id"])
					_show(""))
		"copy":
			DisplayServer.clipboard_set(_article.get_parsed_text())
			say("Artikeltext in die Zwischenablage kopiert.")


## Springt zu einem Eintrag (z. B. von einem anderen Arbeitsbereich aus).
func open_query(text: String) -> void:
	_catalog.search.text = text
	_browser.current = ""
	_search()


# --- Suche ----------------------------------------------------------------------------------

func _search() -> void:
	_search_id += 1
	var notes: Array = []
	for note: Dictionary in Library.notes.sorted():
		notes.append({"id": note["id"], "cat": NOTE_CATEGORY, "title": note.get("name", ""), "sub": note.get("category", ""),
				"text": note.get("text", ""), "_s": ("%s %s %s" % [note.get("name", ""), note.get("category", ""), note.get("text", "")]).to_lower()})
	var own_creatures: Array = []
	for c: Dictionary in Library.creatures.sorted():
		var copy := c.duplicate()
		copy["_s"] = Library.creature_search_text(c)
		own_creatures.append(copy)
	var terms := _catalog.search.text.to_lower().split(" ", false)
	Library.run_async(_search_task.bind(_search_id, terms, _browser.current, notes, own_creatures,
			Library.srd_entries, Library.srd_creatures))


## Läuft im Worker-Thread: filtert alle Einträge und zählt die Treffer je Kategorie.
func _search_task(id: int, terms: PackedStringArray, category: String, notes: Array, own_creatures: Array,
		srd_entries: Array, srd_creatures: Array) -> void:
	var counts := {}
	var title_hits: Array = []
	var text_hits: Array = []
	var total := 0
	var sources: Array = [notes, srd_entries]
	for source: Array in sources:
		for entry: Dictionary in source:
			var rank := _match(entry, terms, entry.get("title", ""))
			if rank == 0:
				continue
			counts[entry["cat"]] = int(counts.get(entry["cat"], 0)) + 1
			total += 1
			if category.is_empty() or entry["cat"] == category:
				(title_hits if rank == 2 else text_hits).append(entry)
	for source: Array in [own_creatures, srd_creatures]:
		for c: Dictionary in source:
			var rank := _match(c, terms, c.get("name", ""))
			if rank == 0:
				continue
			counts[CREATURE_CATEGORY] = int(counts.get(CREATURE_CATEGORY, 0)) + 1
			total += 1
			if category.is_empty() or category == CREATURE_CATEGORY:
				var entry := {"id": c["id"], "cat": CREATURE_CATEGORY, "title": c.get("name", ""),
						"sub": "HG %s · %s" % [Rules.cr_text(float(c.get("cr", 0))), c.get("type", "")], "creature": c}
				(title_hits if rank == 2 else text_hits).append(entry)
	var by_title := func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["title"]).naturalnocasecmp_to(String(b["title"])) < 0
	title_hits.sort_custom(by_title)
	text_hits.sort_custom(by_title)
	title_hits.append_array(text_hits)
	_search_done.call_deferred(id, title_hits.slice(0, MAX_RESULTS), title_hits.size(), counts, total)


## 0 = kein Treffer, 1 = Treffer im Text, 2 = alle Begriffe im Titel.
static func _match(entry: Dictionary, terms: PackedStringArray, title: String) -> int:
	if terms.is_empty():
		return 2
	var haystack: String = entry.get("_s", "")
	var lower_title := title.to_lower()
	var in_title := true
	for term in terms:
		if not haystack.contains(term):
			return 0
		if not lower_title.contains(term):
			in_title = false
	return 2 if in_title else 1


func _search_done(id: int, hits: Array, hit_count: int, counts: Dictionary, total: int) -> void:
	if id != _search_id:
		return
	_results.clear()
	var icons := {"Zauber": "wand", "Ausrüstung": "backpack", "Magische Gegenstände": "sparkles", "Zustände": "heart",
			"Regeln": "book", CREATURE_CATEGORY: "dragon", NOTE_CATEGORY: "note"}
	var items: Array = []
	for entry: Dictionary in hits:
		_results[entry["id"]] = entry
		items.append({"id": entry["id"], "title": entry["title"], "sub": "%s  ·  %s" % [entry["cat"], entry.get("sub", "")],
				"icon": icons.get(entry["cat"], "scroll")})
	_catalog.set_items(items, _selected)
	if hit_count > hits.size():
		_catalog.count_label.text = "%d Treffer, die ersten %d angezeigt – Suche verfeinern" % [hit_count, hits.size()]
	elif not Library.srd_ready:
		_catalog.count_label.text = "Kompendium wird geladen …"
	else:
		_catalog.count_label.text = "%d Treffer" % hit_count

	var categories: Array = [{"id": "", "label": "Alles", "icon": "book", "count": total}]
	var names: Array = counts.keys()
	names.sort()
	for cat: String in names:
		categories.append({"id": cat, "label": cat, "icon": icons.get(cat, "scroll"), "count": counts[cat]})
	_browser.set_categories(categories)


func _show(id: String) -> void:
	_selected = id
	var entry: Dictionary = _results.get(id, {})
	if ribbon:
		ribbon.set_disabled("edit", not Library.notes.has(id))
		ribbon.set_disabled("delete", not Library.notes.has(id))
		ribbon.set_disabled("copy", entry.is_empty())
	if entry.is_empty():
		_title.text = "Kompendium"
		_article.text = "[color=#%s]Suche oben nach einem Begriff oder wähle links eine Kategorie. Die Suche durchsucht Titel und den ganzen Text.\n\nDie mitgelieferten Inhalte stammen aus dem SRD (Ausgabe wählbar unter Einstellungen › Regelwerk) und sind englisch. Eigene Notizen legst du im Ribbon an.[/color]" % Look.c("fg_dim").to_html(false)
		return
	if entry.has("creature"):
		_title.text = ""
		_title.visible = false
		_article.text = CreatureText.bbcode(entry["creature"])
	else:
		_title.visible = true
		_title.text = entry["title"]
		var text: String = entry.get("text", "")
		if entry["cat"] == NOTE_CATEGORY:
			text = text.replace("[", "[lb]")
		_article.text = "[color=#%s][i]%s[/i][/color]\n\n%s" % [Look.c("fg_dim").to_html(false), entry.get("sub", ""), text]
	_article.scroll_to_line(0)


# --- Eigene Notizen ---------------------------------------------------------------------------

func _edit_note(note: Dictionary) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Notiz bearbeiten" if not note.is_empty() else "Neue Notiz"
	dialog.ok_button_text = "Speichern"
	dialog.cancel_button_text = "Abbrechen"
	dialog.min_size = Vector2i(620, 520)
	var box := Ui.vbox(8)
	dialog.add_child(box)
	var name_edit := Ui.line_edit("Titel")
	name_edit.text = note.get("name", "")
	box.add_child(Ui.row("Titel", name_edit))
	var category := Ui.line_edit("z. B. Hausregel, Ort, Fraktion")
	category.text = note.get("category", "")
	box.add_child(Ui.row("Schlagwort", category))
	var text := TextEdit.new()
	text.text = note.get("text", "")
	text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.custom_minimum_size.y = 340
	box.add_child(text)
	dialog.confirmed.connect(func() -> void:
		var title := name_edit.text.strip_edges()
		if title.is_empty():
			title = "Ohne Titel"
		if note.is_empty():
			_selected = Library.notes.add({"id": "", "name": title, "category": category.text.strip_edges(), "text": text.text})
		else:
			note["name"] = title
			note["category"] = category.text.strip_edges()
			note["text"] = text.text
			Library.notes.touch(note["id"])
		_search()
		_show.call_deferred(_selected)
		say("Notiz „%s“ gespeichert." % title))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
	name_edit.grab_focus()
