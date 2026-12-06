extends ScrollContainer
## Arbeitsbereich „Einstellungen": TV-Kalibrierung über ein Prüfquadrat und Video-Dekodierung.
##
## Ablauf: Auf dem TV erscheint ein weißes Quadrat mit bekannter Kantenlänge in Pixeln. Der DM
## misst es mit dem Lineal und trägt die Länge ein. Daraus ergibt sich, wie viele Pixel ein
## Millimeter auf diesem TV hat – und damit der Zoom, bei dem ein 5-ft-Feld die gewünschte
## physische Größe hat.

const DEFAULT_SQUARE_PX := 500.0

## Der Arbeitsbereich „Spiel leiten" (ihm gehört das TV-Fenster). Wird von main.gd gesetzt.
var play_workspace: Control

var _square_spin: SpinBox
var _show_button: Button
var _measured_spin: SpinBox
var _cell_spin: SpinBox
var _result: Label
var _reset_button: Button
var _hw_check: CheckBox
var _filling := false


func _ready() -> void:
	name = "SettingsWorkspace"
	_build_ui()
	Library.settings_changed.connect(_refresh)
	visibility_changed.connect(_on_visibility_changed)
	_player().closed.connect(func() -> void: _show_button.set_pressed_no_signal(false))
	_refresh()


func _player() -> PlayerWindow:
	return play_workspace.player


func _toggle_square(on: bool) -> void:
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
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 620
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var title := Label.new()
	title.text = "TV-Kalibrierung"
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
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


	var video_title := Label.new()
	video_title.text = "Animierte Karten"
	video_title.add_theme_font_size_override("font_size", 24)
	video_title.custom_minimum_size.y = 64
	video_title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	box.add_child(video_title)
	_hw_check = CheckBox.new()
	_hw_check.text = "Hardware-Dekodierung verwenden (VideoToolbox)"
	_hw_check.toggled.connect(func(on: bool) -> void:
		Library.set_setting("video_hw_decode", on)
		Library.apply_video_settings())
	box.add_child(_hw_check)
	box.add_child(_text("Spart Rechenleistung bei großen Videokarten. Falls eine animierte Karte flackert, falsche Farben zeigt oder gar nicht läuft, hier abschalten. Die Änderung gilt für Karten, die danach geöffnet werden."))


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
	label.add_theme_color_override("font_color", Color(0.88, 0.72, 0.38))
	label.custom_minimum_size.y = 34
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color(1, 1, 1, 0.6)
	return label
