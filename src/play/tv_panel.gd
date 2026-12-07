class_name TvPanel
extends VBoxContainer
## Einstellungen der Spieleranzeige: Bildschirm, Vollbild, Lautstärke und die Kalibrierung.
## Fährt aus der TV-Schaltfläche in der Titelleiste heraus.
##
## Kalibrierung: Auf dem TV erscheint ein weißes Quadrat mit bekannter Kantenlänge in Pixeln. Der
## DM misst es mit dem Lineal und trägt die Länge ein. Daraus ergibt sich, wie viele Pixel ein
## Millimeter auf diesem TV hat – und damit der Zoom, bei dem ein 5-ft-Feld die gewünschte
## physische Größe hat.

const DEFAULT_SQUARE_PX := 500.0

## Der Arbeitsbereich „Spiel leiten" (ihm gehört das TV-Fenster).
var play: Workspace

var _open_button: Button
var _state: Label
var _screen_option: OptionButton
var _fullscreen_check: CheckBox
var _volume: HSlider
var _square_spin: SpinBox
var _show_button: Button
var _measured_spin: SpinBox
var _cell_spin: SpinBox
var _result: Label
var _scale_button: Button
var _reset_button: Button
var _filling := false


func _init(p_play: Workspace) -> void:
	play = p_play
	add_theme_constant_override("separation", 7)
	_build()


func _ready() -> void:
	Library.settings_changed.connect(refresh)
	_player().closed.connect(func() -> void:
		_show_button.set_pressed_no_signal(false)
		refresh())
	refresh()


func screen() -> int:
	return _screen_option.get_selected_id()


func fullscreen() -> bool:
	return _fullscreen_check.button_pressed


## Nimmt das Prüfquadrat vom TV (z. B. wenn die Leiste wieder einfährt).
func hide_square() -> void:
	if _show_button.button_pressed:
		_show_button.button_pressed = false


func refresh_screens() -> void:
	var own_screen := play.get_window().current_screen
	var count := DisplayServer.get_screen_count()
	_screen_option.clear()
	for i in count:
		var screen_size := DisplayServer.screen_get_size(i)
		var suffix := "  (DM)" if i == own_screen else ""
		_screen_option.add_item("Bildschirm %d – %d×%d%s" % [i + 1, screen_size.x, screen_size.y, suffix], i)
	for i in count:
		if i != own_screen:
			_screen_option.select(i)
			break
	# Mit nur einem Bildschirm ist ein normales Fenster zum Testen praktischer.
	_fullscreen_check.button_pressed = count > 1


func refresh() -> void:
	var player := _player()
	_filling = true
	_square_spin.value = float(Library.get_setting("tv_square_px", DEFAULT_SQUARE_PX))
	_cell_spin.value = float(Library.get_setting("tv_cell_mm", PlayerWindow.DEFAULT_CELL_MM))
	var measured := float(Library.get_setting("tv_square_mm", 0.0))
	if measured > 0.0:
		_measured_spin.value = measured
	_volume.set_value_no_signal(float(Library.get_setting("sound_volume", 1.0)))
	_filling = false

	_open_button.text = "Anzeige schließen" if player.visible else "Anzeige öffnen"
	_open_button.theme_type_variation = "" if player.visible else "Primary"
	var state: Array = play.tv_state()
	_state.text = state[0]
	_state.add_theme_color_override("font_color", Look.c(state[1]))

	var calibrated := PlayerWindow.is_calibrated()
	_reset_button.disabled = not calibrated
	_scale_button.disabled = not calibrated
	if calibrated:
		var px_per_mm := float(Library.get_setting("tv_px_per_mm", 0.0))
		_result.text = "Kalibriert: %.3f Pixel pro mm (%.1f PPI). Ein Feld ist auf dem TV %.1f Pixel groß." % [
			px_per_mm, px_per_mm * 25.4, PlayerWindow.calibrated_cell_px()]
	else:
		_result.text = "Noch nicht kalibriert."


func _player() -> PlayerWindow:
	return play.player


func _toggle_open() -> void:
	if _player().visible:
		_player().close()
	else:
		play.open_player()
	refresh()


func _toggle_square(on: bool) -> void:
	var player := _player()
	if not on:
		player.hide_calibration()
		return
	if not player.visible:
		play.open_player()
	player.show_calibration(_square_spin.value)
	refresh()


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


func _build() -> void:
	var head := Ui.hbox(8)
	var title := Ui.label("Spieleranzeige", "Head")
	title.uppercase = true
	head.add_child(title)
	head.add_child(Ui.spacer())
	_state = Ui.label("", "Hint")
	head.add_child(_state)
	add_child(head)

	_open_button = Ui.button("Anzeige öffnen", _toggle_open, "tv", "Primary")
	add_child(_open_button)
	var screen_row := Ui.hbox(4)
	_screen_option = OptionButton.new()
	_screen_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen_option.clip_text = true
	screen_row.add_child(_screen_option)
	screen_row.add_child(Ui.icon_button("refresh", "Bildschirme neu einlesen", refresh_screens))
	add_child(Ui.row("Bildschirm", screen_row, 96.0))
	_fullscreen_check = Ui.check("Vollbild auf diesem Bildschirm")
	add_child(_fullscreen_check)
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.value_changed.connect(func(value: float) -> void: Library.set_setting("sound_volume", value))
	add_child(Ui.row("Lautstärke", _volume, 96.0))

	add_child(Ui.section("Kalibrierung"))
	add_child(Ui.hint("Damit ein Kartenfeld auf dem TV eine feste echte Größe hat, muss die App wissen, wie groß ein Pixel auf deinem TV ist. Kalibriere im Vollbild, so wie später gespielt wird."))

	add_child(_step("1  Prüfquadrat zeigen"))
	_square_spin = Ui.spin(100.0, 4000.0, 10.0, " px", _on_square_size_changed)
	add_child(Ui.row("Kantenlänge", _square_spin, 150.0))
	_show_button = Ui.button("Prüfquadrat auf dem TV zeigen", Callable(), "measure")
	_show_button.toggle_mode = true
	_show_button.toggled.connect(_toggle_square)
	add_child(_show_button)

	add_child(_step("2  Quadrat messen"))
	_measured_spin = Ui.spin(0.0, 3000.0, 0.5, " mm")
	add_child(Ui.row("Gemessene Kante", _measured_spin, 150.0))
	add_child(Ui.button("Kalibrierung übernehmen", _apply_measurement, "check"))

	add_child(_step("3  Größe eines Feldes"))
	_cell_spin = Ui.spin(5.0, 200.0, 0.1, " mm", func(value: float) -> void:
		if not _filling:
			Library.set_setting("tv_cell_mm", value))
	_cell_spin.tooltip_text = "25,4 mm entsprechen 1 Zoll und passen zu üblichen Miniaturen."
	add_child(Ui.row("Ein 5-ft-Feld misst", _cell_spin, 150.0))

	_result = Ui.wrap("", "Dim")
	add_child(_result)
	var buttons := Ui.hbox(6)
	_scale_button = Ui.button("Maßstab anwenden", func() -> void: _player().use_calibrated_scale(), "measure")
	_scale_button.tooltip_text = "Maßstabsgetreu: ein Feld hat auf dem TV die kalibrierte echte Größe"
	_scale_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(_scale_button)
	_reset_button = Ui.button("Zurücksetzen", func() -> void: Library.set_setting("tv_px_per_mm", 0.0))
	buttons.add_child(_reset_button)
	add_child(buttons)
	add_child(Ui.hint("Die Kalibrierung gilt für diesen TV in dieser Auflösung. Nach einem Wechsel von TV oder Auflösung neu messen."))


func _step(text: String) -> Label:
	var label := Ui.label(text)
	label.add_theme_color_override("font_color", Look.c("accent"))
	label.custom_minimum_size.y = 26
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label
