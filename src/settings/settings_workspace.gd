extends Workspace
## Arbeitsbereich „Einstellungen": TV-Kalibrierung über ein Prüfquadrat, Darstellung, Video und Klang.
##
## Ablauf: Auf dem TV erscheint ein weißes Quadrat mit bekannter Kantenlänge in Pixeln. Der DM
## misst es mit dem Lineal und trägt die Länge ein. Daraus ergibt sich, wie viele Pixel ein
## Millimeter auf diesem TV hat – und damit der Zoom, bei dem ein 5-ft-Feld die gewünschte
## physische Größe hat.

const DEFAULT_SQUARE_PX := 500.0

## Der Arbeitsbereich „Spiel leiten" (ihm gehört das TV-Fenster).
var play_workspace: Workspace

var _square_spin: SpinBox
var _show_button: Button
var _measured_spin: SpinBox
var _cell_spin: SpinBox
var _result: Label
var _reset_button: Button
var _hw_check: CheckBox
var _filling := false


func ws_id() -> String:
	return "settings"


func ws_title() -> String:
	return "Einstellungen"


func ws_description() -> String:
	return "TV-Kalibrierung, Darstellung, Video und Klang"


func ws_icon() -> String:
	return "gear"


func ribbon_tabs() -> Array:
	return [{"label": "Einstellungen", "groups": [
		{"label": "TV", "buttons": [
			{"id": "square", "icon": "measure", "label": "Prüfquadrat", "toggle": true, "accent": true, "tip": "Das Prüfquadrat auf dem TV anzeigen (öffnet die Spieleranzeige, falls nötig)"},
		]},
		{"label": "Daten", "buttons": [
			{"id": "folder", "icon": "folder", "label": "Datenordner", "tip": "Den Ordner mit allen gespeicherten Daten im Finder öffnen"},
		]},
	]}]


func on_tool(id: String, pressed: bool) -> void:
	match id:
		"square":
			_show_button.button_pressed = pressed
		"folder":
			OS.shell_open(Library.root_dir)


func _ready() -> void:
	name = "SettingsWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func ws_ready() -> void:
	play_workspace = shell.workspace("play")
	Library.settings_changed.connect(_refresh)
	visibility_changed.connect(_on_visibility_changed)
	_player().closed.connect(func() -> void: _show_button.set_pressed_no_signal(false))
	_refresh()


func _player() -> PlayerWindow:
	return play_workspace.player


func _toggle_square(on: bool) -> void:
	if ribbon:
		ribbon.set_pressed("square", on)
	var player := _player()
	if not on:
		player.hide_calibration()
		return
	if not player.visible:
		play_workspace.open_player()
	player.show_calibration(_square_spin.value)


func _on_square_size_changed(value: float) -> void:
	if _filling:
		return
	Library.set_setting("tv_square_px", value)
	if _show_button.button_pressed:
		_player().show_calibration(value)


## Rechnet die Messung in Pixel pro Millimeter um und speichert sie.
func _apply_measurement() -> void:
	if _measured_spin.value <= 0.0:
		return
	Library.set_setting("tv_square_mm", _measured_spin.value)
	Library.set_setting("tv_px_per_mm", _square_spin.value / _measured_spin.value)


func _on_cell_size_changed(value: float) -> void:
	if not _filling:
		Library.set_setting("tv_cell_mm", value)


func _reset() -> void:
	Library.set_setting("tv_px_per_mm", 0.0)


func _refresh() -> void:
	_filling = true
	_square_spin.value = float(Library.get_setting("tv_square_px", DEFAULT_SQUARE_PX))
	_cell_spin.value = float(Library.get_setting("tv_cell_mm", PlayerWindow.DEFAULT_CELL_MM))
	var measured := float(Library.get_setting("tv_square_mm", 0.0))
	if measured > 0.0:
		_measured_spin.value = measured
	_hw_check.set_pressed_no_signal(Library.get_setting("video_hw_decode", true))
	_filling = false

	var calibrated := PlayerWindow.is_calibrated()
	_reset_button.disabled = not calibrated
	if calibrated:
		var px_per_mm := float(Library.get_setting("tv_px_per_mm", 0.0))
		_result.text = "Kalibriert: %.3f Pixel pro mm (%.1f PPI).\nEin Feld ist auf dem TV %.1f Pixel groß." % [
			px_per_mm, px_per_mm * 25.4, PlayerWindow.calibrated_cell_px()]
	else:
		_result.text = "Noch nicht kalibriert."


## Beim Verlassen der Einstellungen soll das Prüfquadrat nicht auf dem TV stehen bleiben.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and _show_button.button_pressed:
		_show_button.button_pressed = false


# --- UI-Aufbau ------------------------------------------------------------------------------

func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	scroll.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 620
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	box.add_child(Ui.label("TV-Kalibrierung", "Title"))
	box.add_child(_text("Damit ein Kartenfeld auf dem TV eine feste echte Größe hat, muss die App wissen, wie groß ein Pixel auf deinem TV ist. Das Prüfquadrat liefert diesen Wert."))

	box.add_child(_heading("1. Prüfquadrat anzeigen"))
	var square_row := HBoxContainer.new()
	square_row.add_theme_constant_override("separation", 12)
	box.add_child(square_row)
	_square_spin = _spin(square_row, "Kantenlänge", 100.0, 4000.0, 10.0, " px", _on_square_size_changed)
	_show_button = Button.new()
	_show_button.text = "Prüfquadrat auf dem TV anzeigen"
	_show_button.toggle_mode = true
	_show_button.toggled.connect(_toggle_square)
	square_row.add_child(_show_button)
	box.add_child(_text("Die Spieleranzeige wird dafür geöffnet, falls sie noch nicht läuft. Kalibriere im Vollbild auf dem TV, so wie später gespielt wird."))

	box.add_child(_heading("2. Quadrat messen und eintragen"))
	var measure_row := HBoxContainer.new()
	measure_row.add_theme_constant_override("separation", 12)
	box.add_child(measure_row)
	_measured_spin = _spin(measure_row, "Gemessene Kantenlänge", 0.0, 3000.0, 0.5, " mm", Callable())
	var apply := Button.new()
	apply.text = "Kalibrierung übernehmen"
	apply.pressed.connect(_apply_measurement)
	measure_row.add_child(apply)

	box.add_child(_heading("3. Größe eines Feldes"))
	var cell_row := HBoxContainer.new()
	cell_row.add_theme_constant_override("separation", 12)
	box.add_child(cell_row)
	_cell_spin = _spin(cell_row, "Ein 5-ft-Feld ist auf dem TV", 5.0, 200.0, 0.1, " mm", _on_cell_size_changed)
	box.add_child(_text("25,4 mm entsprechen 1 Zoll und passen zu üblichen Miniaturen."))

	box.add_child(_heading("Ergebnis"))
	_result = Label.new()
	box.add_child(_result)
	_reset_button = Button.new()
	_reset_button.text = "Kalibrierung zurücksetzen"
	_reset_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_reset_button.pressed.connect(_reset)
	box.add_child(_reset_button)
	box.add_child(_text("Angewendet wird der Maßstab unter „Spiel leiten“ mit dem Knopf „Maßstabsgetreu“. Die Kalibrierung gilt für diesen TV in dieser Auflösung. Nach einem Wechsel von TV oder Auflösung neu messen."))


	box.add_child(_title("Animierte Karten"))
	_hw_check = CheckBox.new()
	_hw_check.text = "Hardware-Dekodierung verwenden (VideoToolbox)"
	_hw_check.toggled.connect(func(on: bool) -> void:
		Library.set_setting("video_hw_decode", on)
		Library.apply_video_settings())
	box.add_child(_hw_check)
	box.add_child(_text("Spart Rechenleistung bei großen Videokarten. Falls eine animierte Karte flackert, falsche Farben zeigt oder gar nicht läuft, hier abschalten. Die Änderung gilt für Karten, die danach geöffnet werden."))


	box.add_child(_title("Darstellung"))
	var skin_ids := Look.skin_ids()
	var skin := Ui.option(skin_ids.map(func(id: String) -> String: return Look.skin_label(id)), func(index: int) -> void:
		Library.set_setting("skin", skin_ids[index])
		say("Das Thema wird beim nächsten Start der App übernommen."))
	skin.select(maxi(0, skin_ids.find(Library.get_setting("skin", "dark"))))
	skin.custom_minimum_size.x = 220
	var skin_row := HBoxContainer.new()
	skin_row.add_theme_constant_override("separation", 12)
	skin_row.add_child(Ui.label("Thema"))
	skin_row.add_child(skin)
	box.add_child(skin_row)
	box.add_child(_text("Dunkel, Hell oder Pergament. Die Änderung gilt nach einem Neustart der App."))

	var scales := [0.9, 1.0, 1.1, 1.25, 1.4]
	var scale_option := Ui.option(scales.map(func(v: float) -> String: return "%d %%" % roundi(v * 100.0)), func(index: int) -> void:
		Library.set_setting("ui_scale", scales[index])
		shell.call("apply_ui_scale"))
	scale_option.select(maxi(0, scales.find(float(Library.get_setting("ui_scale", 1.0)))))
	scale_option.custom_minimum_size.x = 220
	var scale_row := HBoxContainer.new()
	scale_row.add_theme_constant_override("separation", 12)
	scale_row.add_child(Ui.label("Größe"))
	scale_row.add_child(scale_option)
	box.add_child(scale_row)
	box.add_child(_text("Vergrößert Schrift, Symbole und Abstände der ganzen Oberfläche. Gilt sofort; die Spieleranzeige auf dem TV bleibt unverändert."))

	box.add_child(_title("Klang"))
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = float(Library.get_setting("sound_volume", 1.0))
	volume.custom_minimum_size.x = 260
	volume.value_changed.connect(func(value: float) -> void: Library.set_setting("sound_volume", value))
	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 12)
	volume_row.add_child(Ui.label("Gesamtlautstärke"))
	volume_row.add_child(volume)
	box.add_child(volume_row)
	box.add_child(_text("Klänge von Assets sind zu hören, solange ihre Szene auf dem TV läuft. Ihre Lautstärke richtet sich nach dem Abstand zur nächsten Spielerfigur."))

	box.add_child(_title("Regelwerk"))
	var edition_ids: Array = Library.EDITIONS.keys()
	var edition := Ui.option(edition_ids.map(func(id: String) -> String: return Library.EDITIONS[id]), func(index: int) -> void:
		Library.set_rules_edition(edition_ids[index])
		say("Bestiarium und Kompendium zeigen jetzt „%s“." % Library.EDITIONS[edition_ids[index]]))
	edition.select(maxi(0, edition_ids.find(Library.rules_edition())))
	edition.custom_minimum_size.x = 220
	var edition_row := HBoxContainer.new()
	edition_row.add_theme_constant_override("separation", 12)
	edition_row.add_child(Ui.label("Ausgabe"))
	edition_row.add_child(edition)
	box.add_child(edition_row)
	box.add_child(_text("Bestimmt, welche Regeln das Kompendium und welche Kreaturen das Bestiarium zeigen. Der Wechsel gilt sofort. Figuren, die schon auf einer Karte stehen, behalten ihre Werte. Eigene NSCs und Notizen sind davon unabhängig."))

	box.add_child(_title("Inhalte und Lizenzen"))
	box.add_child(_text("Bestiarium und Kompendium enthalten Material aus dem System Reference Document 5.1 und 5.2 (© Wizards of the Coast LLC), lizenziert unter Creative Commons Attribution 4.0. Die Texte sind englisch. Maschinenlesbare Fassung: 5e-bits/5e-database (MIT). Videowiedergabe: gd-hwvideo (MIT) mit FFmpeg (LGPL)."))


func _title(text: String) -> Label:
	var label := Ui.label(text, "Title")
	label.custom_minimum_size.y = 64
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label


func _spin(parent: Control, text: String, minimum: float, maximum: float, step: float, suffix: String, on_changed: Callable) -> SpinBox:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.suffix = suffix
	spin.custom_minimum_size.x = 140
	if on_changed.is_valid():
		spin.value_changed.connect(on_changed)
	parent.add_child(spin)
	return spin


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Look.c("accent"))
	label.custom_minimum_size.y = 34
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.theme_type_variation = "Dim"
	return label
