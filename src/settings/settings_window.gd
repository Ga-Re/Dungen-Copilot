class_name SettingsWindow
extends Window
## Einstellungen als eigenes Fenster: links die Bereiche, rechts der gewählte Bereich als
## Gruppen aus Zeilen (Beschriftung links, Feld rechts).
##
## Was den TV betrifft (Bildschirm, Kalibrierung), steht nicht hier, sondern unter der
## TV-Schaltfläche der Titelleiste (TvPanel).

## Die Hülle des DM-Fensters (für Meldungen in der Statusleiste).
var shell: Node

var _pages: Dictionary = {}  # ID -> Control
var _entries: Dictionary = {}  # ID -> Button
var _page_title: Label
var _volume: HSlider
var _hw_switch: CheckButton


func _init(p_shell: Node) -> void:
	shell = p_shell
	title = "Einstellungen"
	theme = Look.theme
	visible = false
	transient = true
	size = Vector2i(760, 540)
	min_size = Vector2i(640, 420)
	close_requested.connect(hide)
	_build()
	_show_page("look")


func _ready() -> void:
	Library.settings_changed.connect(_sync)


## Öffnet das Fenster mittig über dem DM-Fenster oder holt es nach vorn.
func open() -> void:
	if not visible:
		var parent := shell.get_window()
		position = parent.position + (parent.size - size) / 2
		position.y = maxi(position.y, parent.position.y)
		show()
	grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and (key.keycode == KEY_ESCAPE or (key.keycode == KEY_W and key.is_command_or_control_pressed())):
		hide()


func _sync() -> void:
	_volume.set_value_no_signal(float(Library.get_setting("sound_volume", 1.0)))
	_hw_switch.set_pressed_no_signal(Library.get_setting("video_hw_decode", true))


func _show_page(id: String) -> void:
	for key: String in _pages:
		(_pages[key] as Control).visible = key == id
		(_entries[key] as Button).button_pressed = key == id
	_page_title.text = (_entries[id] as Button).get_meta("title")


# --- Aufbau -------------------------------------------------------------------------------------

func _build() -> void:
	var background := ColorRect.new()
	background.color = Look.c("panel")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var columns := Ui.hbox(0)
	columns.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(columns)

	var side := PanelContainer.new()
	side.custom_minimum_size.x = 216
	side.add_theme_stylebox_override("panel", Look.box(Look.c("shell"), Color.TRANSPARENT, 0, 0, 10))
	columns.add_child(side)
	var side_box := Ui.vbox(2)
	side.add_child(side_box)
	var line := ColorRect.new()
	line.color = Look.c("edge")
	line.custom_minimum_size.x = 1
	columns.add_child(line)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(scroll)
	var content := Ui.vbox(14)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := Ui.padded(content, 22)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	_page_title = Ui.label("", "Title")
	content.add_child(_page_title)

	for entry: Array in [
		["look", "Darstellung", "sun", "sel", _page_look],
		["video", "Video", "film", "arcane", _page_video],
		["sound", "Klang", "speaker", "crit", _page_sound],
		["rules", "Regelwerk", "book", "accent", _page_rules],
		["data", "Daten", "folder", "ok", _page_data],
		["about", "Info", "info", "fg_faint", _page_about],
	]:
		var id: String = entry[0]
		side_box.add_child(_side_entry(id, entry[1], entry[2], entry[3]))
		var page := Ui.vbox(6)
		page.visible = false
		(entry[4] as Callable).call(page)
		content.add_child(page)
		_pages[id] = page


## Eintrag der Seitenleiste: farbige Plakette mit Symbol, daneben der Name.
func _side_entry(id: String, text: String, icon: String, color: String) -> Button:
	var entry := Button.new()
	entry.toggle_mode = true
	entry.focus_mode = Control.FOCUS_NONE
	entry.custom_minimum_size.y = 34
	entry.set_meta("title", text)
	var normal := Look.box(Color.TRANSPARENT, Color.TRANSPARENT, 7, 0)
	entry.add_theme_stylebox_override("normal", normal)
	entry.add_theme_stylebox_override("hover", Look.box(Look.c("fg", 0.06), Color.TRANSPARENT, 7, 0))
	for state in ["pressed", "hover_pressed"]:
		entry.add_theme_stylebox_override(state, Look.box(Look.c("sel"), Color.TRANSPARENT, 7, 0))
	entry.pressed.connect(_show_page.bind(id))
	_entries[id] = entry

	var row := Ui.hbox(9)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 7
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_child(row)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", Look.box(Look.c(color), Color.TRANSPARENT, 6, 0, 3))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glyph := Icons.rect(icon, 16)
	glyph.modulate = Color.WHITE
	badge.add_child(glyph)
	row.add_child(badge)
	var label := Ui.label(text)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	return entry


func _page_look(page: VBoxContainer) -> void:
	var skin_ids := Look.skin_ids()
	var skin := Ui.option(skin_ids.map(func(id: String) -> String: return Look.skin_label(id)), func(index: int) -> void:
		Library.set_setting("skin", skin_ids[index])
		shell.say("Das Thema wird beim nächsten Start der App übernommen."))
	skin.select(maxi(0, skin_ids.find(Library.get_setting("skin", "dark"))))
	skin.custom_minimum_size.x = 200
	page.add_child(_group([_row("Thema", skin)]))
	page.add_child(_note("Dunkel, Hell oder Pergament. Die Änderung gilt nach einem Neustart der App."))

	var scales: Array = Library.UI_SCALES
	var scale := Ui.option(scales.map(func(value: float) -> String: return "%d %%" % roundi(value * 100.0)), func(index: int) -> void:
		Library.set_setting("ui_scale", scales[index])
		shell.apply_ui_scale())
	var current := float(Library.get_setting("ui_scale", 1.0))
	var nearest := 0
	for i in scales.size():
		if absf(scales[i] - current) < absf(scales[nearest] - current):
			nearest = i
	scale.select(nearest)
	scale.custom_minimum_size.x = 200
	page.add_child(_group([_row("Skalierung", scale)]))
	page.add_child(_note("Größe von Schrift, Symbolen und Bedienelementen in allen Fenstern der App. 100 % entspricht der Skalierung deines Bildschirms. Die Spieleranzeige auf dem TV bleibt davon unberührt."))


func _page_video(page: VBoxContainer) -> void:
	_hw_switch = CheckButton.new()
	_hw_switch.button_pressed = Library.get_setting("video_hw_decode", true)
	_hw_switch.toggled.connect(func(on: bool) -> void:
		Library.set_setting("video_hw_decode", on)
		Library.apply_video_settings())
	page.add_child(_group([_row("Hardware-Dekodierung (VideoToolbox)", _hw_switch)]))
	page.add_child(_note("Spart Rechenleistung bei großen animierten Karten. Falls eine Karte flackert, falsche Farben zeigt oder gar nicht läuft, hier abschalten. Die Änderung gilt für Karten, die danach geöffnet werden."))


func _page_sound(page: VBoxContainer) -> void:
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.value = float(Library.get_setting("sound_volume", 1.0))
	_volume.custom_minimum_size.x = 240
	_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume.value_changed.connect(func(value: float) -> void: Library.set_setting("sound_volume", value))
	page.add_child(_group([_row("Gesamtlautstärke", _volume)]))
	page.add_child(_note("Klänge von Assets sind zu hören, solange ihre Szene auf dem TV läuft. Ihre Lautstärke richtet sich nach dem Abstand zur nächsten Spielerfigur."))


func _page_rules(page: VBoxContainer) -> void:
	var edition_ids: Array = Library.EDITIONS.keys()
	var edition := Ui.option(edition_ids.map(func(id: String) -> String: return Library.EDITIONS[id]), func(index: int) -> void:
		Library.set_rules_edition(edition_ids[index])
		shell.say("Bestiarium und Kompendium zeigen jetzt „%s“." % Library.EDITIONS[edition_ids[index]]))
	edition.select(maxi(0, edition_ids.find(Library.rules_edition())))
	edition.custom_minimum_size.x = 220
	page.add_child(_group([_row("Ausgabe", edition)]))
	page.add_child(_note("Bestimmt, welche Regeln das Kompendium und welche Kreaturen das Bestiarium zeigen. Der Wechsel gilt sofort. Figuren, die schon auf einer Karte stehen, behalten ihre Werte. Eigene NSCs und Notizen sind davon unabhängig."))


func _page_data(page: VBoxContainer) -> void:
	var path := Ui.label(Library.root_dir, "Dim")
	path.clip_text = true
	path.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	path.custom_minimum_size.x = 300
	path.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	path.tooltip_text = Library.root_dir
	path.mouse_filter = Control.MOUSE_FILTER_PASS
	var open_button := Ui.button("Im Finder zeigen", func() -> void: OS.shell_open(Library.root_dir), "folder")
	page.add_child(_group([_row("Datenordner", path), _row("Ordner öffnen", open_button)]))
	page.add_child(_note("Hier liegen Kampagnen, Karten, Assets, Kreaturen und diese Einstellungen. Für eine Sicherung reicht es, diesen Ordner zu kopieren."))
	var reset := Ui.button("Zurücksetzen", func() -> void:
		shell.current_workspace().dock.reset_layout()
		shell.say("Panels des Arbeitsbereichs „%s“ zurückgesetzt." % shell.current_workspace().ws_title()))
	page.add_child(_group([_row("Panel-Anordnung des aktuellen Arbeitsbereichs", reset)]))


func _page_about(page: VBoxContainer) -> void:
	page.add_child(_group([
		_row("Dungeon Copilot", Ui.label("Werkzeug für den Spielleiter am Tisch-TV", "Dim")),
		_row("Regeltexte", Ui.label("SRD 5.1 und 5.2, CC BY 4.0", "Dim")),
		_row("Videowiedergabe", Ui.label("gd-hwvideo (MIT) mit FFmpeg (LGPL)", "Dim")),
	]))
	page.add_child(_note("Bestiarium und Kompendium enthalten Material aus dem System Reference Document 5.1 und 5.2 (© Wizards of the Coast LLC), lizenziert unter Creative Commons Attribution 4.0. Die Texte sind englisch. Maschinenlesbare Fassung: 5e-bits/5e-database (MIT)."))


## Abgerundete Gruppe aus Zeilen, dazwischen feine Linien.
func _group(rows: Array) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Look.box(Look.c("panel2"), Look.c("line_soft"), 9, 1, 0))
	var box := Ui.vbox(0)
	card.add_child(box)
	for i in rows.size():
		if i > 0:
			var line := ColorRect.new()
			line.color = Look.c("line_soft")
			line.custom_minimum_size.y = 1
			var inset := MarginContainer.new()
			inset.add_theme_constant_override("margin_left", 14)
			inset.add_child(line)
			box.add_child(inset)
		box.add_child(rows[i])
	return card


func _row(text: String, field: Control) -> Control:
	var row := Ui.hbox(12)
	row.custom_minimum_size.y = 30
	var label := Ui.label(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(field)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	margin.add_child(row)
	return margin


## Erklärtext unter einer Gruppe.
func _note(text: String) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.add_child(Ui.hint(text))
	return margin
