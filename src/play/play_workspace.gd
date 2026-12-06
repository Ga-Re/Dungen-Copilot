extends HBoxContainer
## Arbeitsbereich „Spiel leiten": DM-Ansicht, Szenenauswahl und Steuerung des Spieler-TVs.
##
## Gespielt wird immer die aktive Session aus der Library. Vorschau (was der DM sieht) und
## Live-Szene (was der TV zeigt) sind bewusst getrennt: Der DM kann eine Szene vorbereiten,
## während die Spieler noch eine andere sehen. Szenen werden erst beim ersten Öffnen aufgebaut.

var player: PlayerWindow

var _preview: SceneData
var _live: SceneData
## Szenen-ID -> MapScene (nur bereits geöffnete Szenen)
var _loaded: Dictionary = {}

var _runtime: Node
var _view: MapView
var _status: Label
var _session_label: Label
var _scene_list: ItemList
var _screen_option: OptionButton
var _fullscreen_check: CheckBox
var _open_button: Button
var _blackout_button: Button
var _grid_check: CheckBox
var _auto_reveal_check: CheckBox
var _vision_spin: SpinBox
var _calibrated_button: Button


func _ready() -> void:
	name = "PlayWorkspace"
	# Ein schlichter Node als Elternteil entkoppelt Szenen-Hosts und TV-Fenster von der
	# Sichtbarkeit dieses Arbeitsbereichs – der TV läuft weiter, wenn der DM woanders arbeitet.
	_runtime = Node.new()
	add_child(_runtime)
	player = PlayerWindow.new()
	player.closed.connect(_sync_player_ui)
	_runtime.add_child(player)

	_build_ui()
	_view.tv_frame_provider = _tv_frame
	_refresh_screens()

	Library.campaigns_changed.connect(_sync_with_library)
	Library.active_session_changed.connect(_sync_with_library)
	Library.quitting.connect(_flush_fog)
	Library.map_changed.connect(_on_map_changed)
	Library.map_deleted.connect(_on_map_deleted)
	_sync_with_library()

	get_window().files_dropped.connect(_on_files_dropped)

	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.autostart = true
	timer.timeout.connect(_update_status)
	add_child(timer)
	_update_status()


# --- Szenen -------------------------------------------------------------------------------

## Gleicht die Ansicht mit der aktiven Session ab: entlädt entfernte Szenen, aktualisiert die Liste.
func _sync_with_library() -> void:
	var session := Library.active_session
	var ids: Array[String] = session.scene_ids if session else ([] as Array[String])

	if _live and _live.id not in ids:
		_live = null
		player.clear()
	for scene_id: String in _loaded.keys():
		if scene_id not in ids:
			_unload(scene_id)

	if session:
		_session_label.text = "%s  ›  %s" % [Library.active_campaign.name, session.name]
	else:
		_session_label.text = "Keine Session aktiv – unter „Kampagnen“ eine öffnen."

	if _preview == null or _preview.id not in ids:
		_set_preview(_scene_by_id(ids[0]) if not ids.is_empty() else null)
	else:
		_refresh_scene_list()
		_update_status()


func _scene_by_id(scene_id: String) -> SceneData:
	return Library.active_campaign.scenes.get(scene_id)


func _session_scenes() -> Array[SceneData]:
	if Library.active_session == null:
		return []
	return Library.active_campaign.scenes_of(Library.active_session)


## Liefert die aufgebaute Szene und baut sie beim ersten Zugriff.
func _runtime_scene(data: SceneData) -> MapScene:
	if data == null:
		return null
	if _loaded.has(data.id):
		return _loaded[data.id]
	var host := SubViewport.new()
	host.size = Vector2i(2, 2)
	host.disable_3d = true
	host.gui_disable_input = true
	host.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var map_scene := MapScene.new()
	map_scene.build(Library.active_campaign, data)
	host.add_child(map_scene)
	_runtime.add_child(host)
	_loaded[data.id] = map_scene
	return map_scene


func _unload(scene_id: String) -> void:
	var map_scene: MapScene = _loaded[scene_id]
	_loaded.erase(scene_id)
	if _view.scene == map_scene:
		_view.set_scene(null)
	map_scene.fog.flush()
	map_scene.get_parent().queue_free()


func _on_map_changed(map: MapEntry) -> void:
	for map_scene: MapScene in _loaded.values():
		if map_scene.data.map_id == map.id:
			map_scene.refresh_map()


## Szenen mit der gelöschten Karte neu aufbauen (sie zeigen dann die Ersatzfläche).
func _on_map_deleted(map_id: String) -> void:
	for scene_id: String in _loaded.keys():
		var data: SceneData = _loaded[scene_id].data
		if data.map_id != map_id:
			continue
		if data == _live:
			_live = null
			player.clear()
		_unload(scene_id)
		if data == _preview:
			_set_preview(data)


func _flush_fog() -> void:
	for map_scene: MapScene in _loaded.values():
		map_scene.fog.flush()


func _preview_scene() -> MapScene:
	return _loaded.get(_preview.id) if _preview else null


func _set_preview(data: SceneData) -> void:
	_preview = data
	var map_scene := _runtime_scene(data)
	_view.set_scene(map_scene)
	_grid_check.set_pressed_no_signal(data.grid_visible if data else false)
	_auto_reveal_check.set_pressed_no_signal(data.auto_reveal if data else false)
	_vision_spin.set_value_no_signal(data.vision_cells if data else 8.0)
	_refresh_scene_list()
	_update_status()


func go_live(data: SceneData) -> void:
	_live = data
	player.set_scene(_runtime_scene(data))
	_refresh_scene_list()
	_update_status()


func _refresh_scene_list() -> void:
	for map_scene: MapScene in _loaded.values():
		map_scene.set_active(map_scene.data == _preview or map_scene.data == _live)
	_scene_list.clear()
	for data in _session_scenes():
		_scene_list.add_item(("● LIVE   " if data == _live else "") + data.name)
		if data == _preview:
			_scene_list.select(_scene_list.item_count - 1)


func _tv_frame() -> PackedVector2Array:
	if player.visible and _live != null and _live == _preview:
		return player.get_view_polygon()
	return PackedVector2Array()


func _add_token(is_pc: bool) -> void:
	var map_scene := _preview_scene()
	if map_scene == null:
		return
	var count := 1
	for existing in _preview.tokens:
		if existing.is_pc == is_pc:
			count += 1
	var token := TokenData.new()
	token.id = Library.new_id()
	token.is_pc = is_pc
	token.name = ("SC %d" if is_pc else "Gegner %d") % count
	token.color = DemoContent.PC_COLORS[(count - 1) % DemoContent.PC_COLORS.size()] if is_pc else DemoContent.FOE_COLOR
	token.position = map_scene.snap(_view.view_center())
	map_scene.add_token(token)


# --- Kartenimport per Drag & Drop --------------------------------------------------------------

## Importiert die Bilder in die Kartenbibliothek und legt je eine Szene in der aktiven Session an.
func _on_files_dropped(files: PackedStringArray) -> void:
	if Library.active_session == null or not is_visible_in_tree():
		return
	for path in files:
		if Library.is_importable(path):
			Library.import_map(path, _on_map_imported)


func _on_map_imported(map: MapEntry) -> void:
	if map == null or Library.active_session == null:
		return
	var data := Library.create_scene(Library.active_campaign, Library.active_session, map, map.name)
	_set_preview(data)


# --- Spieler-TV -----------------------------------------------------------------------------

func open_player() -> void:
	player.open(_screen_option.get_selected_id(), _fullscreen_check.button_pressed)
	get_window().grab_focus()
	_sync_player_ui()


func _toggle_player() -> void:
	if player.visible:
		player.close()
	else:
		open_player()


func _sync_player_ui() -> void:
	_open_button.text = "Spieleranzeige schließen" if player.visible else "Spieleranzeige öffnen"
	_update_status()


func _sync_calibration_ui() -> void:
	var calibrated := PlayerWindow.is_calibrated()
	_calibrated_button.disabled = not calibrated
	if calibrated:
		var cell_mm := float(Library.get_setting("tv_cell_mm", PlayerWindow.DEFAULT_CELL_MM))
		_calibrated_button.text = "Maßstabsgetreu (1 Feld = %s mm)" % str(snappedf(cell_mm, 0.1))
		_calibrated_button.tooltip_text = ""
	else:
		_calibrated_button.text = "Maßstabsgetreu (nicht kalibriert)"
		_calibrated_button.tooltip_text = "Erst unter Einstellungen › TV-Kalibrierung das Prüfquadrat ausmessen."


func _refresh_screens() -> void:
	var own_screen := get_window().current_screen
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


func _update_status() -> void:
	var tv := "aus"
	if player.visible:
		tv = _live.name if _live else "Standby"
		if player.blackout:
			tv += " (Blackout)"
	_status.text = "  %d FPS   ·   Vorschau: %s   ·   TV: %s" % [
		Engine.get_frames_per_second(), _preview.name if _preview else "–", tv]


# --- UI-Aufbau ------------------------------------------------------------------------------

func _build_ui() -> void:
	add_theme_constant_override("separation", 0)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	add_child(left)

	left.add_child(_build_toolbar())

	_view = MapView.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_view)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.modulate = Color(1, 1, 1, 0.7)
	_status.custom_minimum_size.y = 26
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.add_child(_status)

	add_child(_build_side_panel())


func _build_toolbar() -> Control:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	margin.add_child(bar)

	var group := ButtonGroup.new()
	var tools := [
		["Bewegen", MapView.Tool.SELECT],
		["Nebel aufdecken", MapView.Tool.REVEAL],
		["Nebel verhüllen", MapView.Tool.HIDE],
		["Ping", MapView.Tool.PING],
		["Wand", MapView.Tool.WALL],
		["Klippe", MapView.Tool.CLIFF],
		["Wand/Klippe löschen", MapView.Tool.BARRIER_ERASE],
	]
	var tips := {
		MapView.Tool.WALL: "Klicken setzt Punkte (rastet auf Ecken und Kantenmitten, mit Alt frei).\nDoppelklick oder Enter beendet die Wand, Esc verwirft sie.",
		MapView.Tool.CLIFF: "Klippenkante zeichnen wie eine Wand. Die kurzen Striche zeigen bergab:\nVon oben sieht man hinab (je näher an der Kante, desto mehr), von unten nicht hinauf.\nKlick auf eine bestehende Klippe dreht ihre Richtung um.",
		MapView.Tool.BARRIER_ERASE: "Klick auf eine Wand oder Klippe entfernt den ganzen Linienzug.",
	}
	for entry: Array in tools:
		var button := Button.new()
		button.text = entry[0]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = entry[1] == MapView.Tool.SELECT
		button.tooltip_text = tips.get(entry[1], "")
		button.pressed.connect(func() -> void: _view.tool = entry[1])
		bar.add_child(button)

	bar.add_child(VSeparator.new())
	bar.add_child(_label("Pinsel"))
	var brush := HSlider.new()
	brush.min_value = 0.5
	brush.max_value = 8.0
	brush.step = 0.5
	brush.value = 2.0
	brush.custom_minimum_size = Vector2(120, 0)
	brush.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brush.value_changed.connect(func(value: float) -> void: _view.brush_cells = value)
	bar.add_child(brush)

	bar.add_child(VSeparator.new())
	var add_pc := _button("+ Spielerfigur", _add_token.bind(true))
	add_pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_pc.tooltip_text = "Figur in der Bildmitte platzieren. Entf löscht die ausgewählte Figur."
	bar.add_child(add_pc)
	var add_foe := _button("+ Gegner", _add_token.bind(false))
	add_foe.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_foe.tooltip_text = add_pc.tooltip_text
	bar.add_child(add_foe)

	bar.add_child(VSeparator.new())
	_grid_check = CheckBox.new()
	_grid_check.text = "Raster"
	_grid_check.toggled.connect(func(on: bool) -> void:
		if _preview_scene():
			_preview_scene().set_grid_visible(on))
	bar.add_child(_grid_check)

	var fit := _button("Karte einpassen", func() -> void: _view.fit_map())
	fit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.add_child(fit)
	return margin


func _build_side_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 340
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.105, 0.13)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	# Szenen
	box.add_child(_heading("Szenen"))
	_session_label = _label("")
	_session_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_session_label.modulate = Color(1, 1, 1, 0.75)
	box.add_child(_session_label)
	_scene_list = ItemList.new()
	_scene_list.custom_minimum_size.y = 150
	_scene_list.item_selected.connect(func(index: int) -> void: _set_preview(_session_scenes()[index]))
	box.add_child(_scene_list)
	box.add_child(_button("▶  Diese Szene auf dem TV zeigen", func() -> void:
		if _preview:
			go_live(_preview)))
	box.add_child(_button("TV auf Standby", func() -> void: go_live(null)))
	var hint := _label("Tipp: Bild oder Video (PNG, JPG, WebP, MP4, WebM) ins Fenster ziehen, um es als neue Szene zu laden.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(1, 1, 1, 0.5)
	box.add_child(hint)

	# Spieleranzeige
	box.add_child(_heading("Spieleranzeige (TV)"))
	var screen_row := HBoxContainer.new()
	_screen_option = OptionButton.new()
	_screen_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen_option.clip_text = true
	screen_row.add_child(_screen_option)
	var refresh := _button("↻", _refresh_screens)
	refresh.size_flags_horizontal = Control.SIZE_SHRINK_END
	screen_row.add_child(refresh)
	box.add_child(screen_row)
	_fullscreen_check = CheckBox.new()
	_fullscreen_check.text = "Vollbild auf diesem Bildschirm"
	box.add_child(_fullscreen_check)
	_open_button = _button("Spieleranzeige öffnen", _toggle_player)
	box.add_child(_open_button)
	_blackout_button = _button("Blackout", func() -> void:
		player.set_blackout(_blackout_button.button_pressed)
		_update_status())
	_blackout_button.toggle_mode = true
	box.add_child(_blackout_button)

	# TV-Ausschnitt
	box.add_child(_heading("TV-Ausschnitt"))
	var zoom_row := HBoxContainer.new()
	zoom_row.add_child(_button("−", func() -> void: player.zoom_by(1.0 / 1.15)))
	zoom_row.add_child(_button("+", func() -> void: player.zoom_by(1.15)))
	zoom_row.add_child(_button("Einpassen", func() -> void: player.fit_map()))
	zoom_row.add_child(_button("Drehen 90°", func() -> void: player.rotate_cw()))
	box.add_child(zoom_row)
	box.add_child(_button("TV auf DM-Ansicht zentrieren", func() -> void:
		if _live != null and _live == _preview:
			player.center_on(_view.view_center())))
	_calibrated_button = _button("", func() -> void: player.use_calibrated_scale())
	box.add_child(_calibrated_button)
	Library.settings_changed.connect(_sync_calibration_ui)
	_sync_calibration_ui()

	# Nebel
	box.add_child(_heading("Nebel"))
	_auto_reveal_check = CheckBox.new()
	_auto_reveal_check.text = "Dynamische Sicht (Sichtlinien)"
	_auto_reveal_check.tooltip_text = "Spielerfiguren sehen bis zur nächsten Wand. Gegner außerhalb ihrer Sicht\nverschwinden vom TV, bereits Erkundetes bleibt abgedunkelt sichtbar."
	_auto_reveal_check.toggled.connect(func(on: bool) -> void:
		if _preview_scene():
			_preview_scene().set_auto_reveal(on))
	box.add_child(_auto_reveal_check)
	var range_row := HBoxContainer.new()
	range_row.add_child(_label("Sichtweite"))
	_vision_spin = SpinBox.new()
	_vision_spin.min_value = 1
	_vision_spin.max_value = 60
	_vision_spin.step = 0.5
	_vision_spin.suffix = " Felder"
	_vision_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vision_spin.value_changed.connect(func(value: float) -> void:
		if _preview_scene():
			_preview_scene().set_vision_cells(value))
	range_row.add_child(_vision_spin)
	box.add_child(range_row)
	var cliff_row := HBoxContainer.new()
	cliff_row.add_child(_label("Neue Klippen"))
	var cliff_spin := SpinBox.new()
	cliff_spin.min_value = 0.5
	cliff_spin.max_value = 100
	cliff_spin.step = 0.5
	cliff_spin.value = _view.cliff_height_cells
	cliff_spin.suffix = " Felder hoch"
	cliff_spin.tooltip_text = "Höhe der Klippen, die du als Nächstes zeichnest. 1 Feld = 5 ft.\nJe höher die Klippe, desto näher muss man an die Kante, um hinabzusehen."
	cliff_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cliff_spin.value_changed.connect(func(value: float) -> void: _view.cliff_height_cells = value)
	cliff_row.add_child(cliff_spin)
	box.add_child(cliff_row)
	var fog_row := HBoxContainer.new()
	fog_row.add_child(_button("Alles aufdecken", func() -> void:
		if _preview_scene():
			_preview_scene().fog.fill(true)))
	fog_row.add_child(_button("Alles verhüllen", func() -> void:
		if _preview_scene():
			_preview_scene().reset_fog()))
	box.add_child(fog_row)

	return panel


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.88, 0.72, 0.38))
	label.custom_minimum_size.y = 30
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button
