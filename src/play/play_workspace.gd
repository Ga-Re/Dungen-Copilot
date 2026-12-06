extends Workspace
## Arbeitsbereich „Spiel leiten": DM-Ansicht in der Mitte, Werkzeuge im Ribbon, alles Weitere
## in Panels (Szenen, Bestiarium, Assets, Eigenschaften, Spieleranzeige, Initiative, Würfel).
##
## Gespielt wird immer die aktive Session aus der Library. Vorschau (was der DM sieht) und
## Live-Szene (was der TV zeigt) sind bewusst getrennt: Der DM kann eine Szene vorbereiten,
## während die Spieler noch eine andere sehen. Szenen werden erst beim ersten Öffnen aufgebaut.

const PalettePanel := preload("res://src/play/panels/palette_panel.gd")
const DicePanel := preload("res://src/play/panels/dice_panel.gd")
const LogPanel := preload("res://src/play/panels/log_panel.gd")
const InitiativePanel := preload("res://src/play/panels/initiative_panel.gd")
const PropertiesPanel := preload("res://src/play/panels/properties_panel.gd")

const TOOLS := {
	"select": MapView.Tool.SELECT, "select_b": MapView.Tool.SELECT, "reveal": MapView.Tool.REVEAL,
	"hide": MapView.Tool.HIDE, "ping": MapView.Tool.PING, "measure": MapView.Tool.MEASURE,
	"wall": MapView.Tool.WALL, "cliff": MapView.Tool.CLIFF, "door": MapView.Tool.DOOR,
	"erase": MapView.Tool.BARRIER_ERASE,
}
const TOOL_HINTS := {
	MapView.Tool.SELECT: "Auswählen: Figuren und Objekte ziehen · Klick auf eine Tür öffnet oder schließt sie · leere Fläche ziehen verschiebt die Ansicht",
	MapView.Tool.REVEAL: "Nebel aufdecken: mit gedrückter Maustaste malen · Pinselgröße im Panel „Werkzeug“",
	MapView.Tool.HIDE: "Nebel verhüllen: mit gedrückter Maustaste malen",
	MapView.Tool.PING: "Ping: Klick zeigt allen eine Stelle – auch auf dem TV",
	MapView.Tool.MEASURE: "Messen: von Feld zu Feld ziehen",
	MapView.Tool.WALL: "Wand: Klick setzt Punkte · Doppelklick oder Enter beendet · Esc verwirft · Alt setzt frei",
	MapView.Tool.CLIFF: "Klippe: Oberkante zeichnen wie eine Wand, die Striche zeigen bergab · Klick auf eine Klippe dreht sie um",
	MapView.Tool.DOOR: "Tür: zwei Klicks setzen Anfang und Ende · Klick auf eine Tür öffnet oder schließt sie",
	MapView.Tool.BARRIER_ERASE: "Löschen: Klick auf eine Wand, Klippe oder Tür entfernt sie",
	MapView.Tool.PLACE: "Platzieren: Klick setzt den gewählten Eintrag auf die Karte · Esc oder „Auswählen“ beendet",
}

var player: PlayerWindow

var _preview: SceneData
var _live: SceneData
## Szenen-ID -> MapScene (nur bereits geöffnete Szenen)
var _loaded: Dictionary = {}

var _runtime: Node
var _view: MapView
var _hint: Label
var _hint_panel: Control
var _scene_list: ItemList
var _session_label: Label
var _screen_option: OptionButton
var _fullscreen_check: CheckBox
var _calibration_label: Label
var _properties: Control
var _initiative: Control
var _dice: Control
var _palettes: Array = []
var _grid_button: Button
var _snap_button: Button
var _brush: HSlider
var _cliff_spin: SpinBox


func ws_id() -> String:
	return "play"


func ws_title() -> String:
	return "Spiel leiten"


func ws_description() -> String:
	return "Szenen zeigen, Figuren führen, Nebel, Kampf und Würfel"


func ws_icon() -> String:
	return "sword"


func ribbon_tabs() -> Array:
	return [
		{"label": "Leiten", "groups": [
			{"label": "Werkzeug", "buttons": [
				{"id": "select", "icon": "cursor", "label": "Auswählen", "radio": "tool", "pressed": true, "tip": TOOL_HINTS[MapView.Tool.SELECT]},
				{"id": "ping", "icon": "ping", "label": "Ping", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.PING]},
				{"id": "measure", "icon": "ruler", "label": "Messen", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.MEASURE]},
			]},
			{"label": "Nebel", "buttons": [
				{"id": "reveal", "icon": "eye", "label": "Aufdecken", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.REVEAL]},
				{"id": "hide", "icon": "eye_off", "label": "Verhüllen", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.HIDE]},
				{"id": "fog_clear", "icon": "sun", "label": "Alles aufdecken", "tip": "Den Nebel der ganzen Szene entfernen"},
				{"id": "fog_fill", "icon": "cloud", "label": "Alles verhüllen", "tip": "Die ganze Szene verhüllen. Was die Gruppe gerade sieht, wird sofort wieder aufgedeckt."},
			]},
			{"label": "Figuren", "buttons": [
				{"id": "add_pc", "icon": "user", "label": "Spielerfigur", "tip": "Eine Spielerfigur in der Bildmitte platzieren"},
				{"id": "add_foe", "icon": "skull", "label": "Gegner", "tip": "Einen einfachen Gegner in der Bildmitte platzieren"},
				{"id": "bestiary", "icon": "dragon", "label": "Bestiarium", "tip": "Kreatur aus dem Bestiarium wählen und auf die Karte setzen"},
				{"id": "party", "icon": "users", "label": "Gruppe", "tip": "Alle Spielercharaktere der Kampagne in der Bildmitte aufstellen"},
			]},
			{"label": "Spieler-TV", "buttons": [
				{"id": "tv_show", "icon": "play", "label": "Szene zeigen", "tip": "Die Szene aus der DM-Ansicht auf dem TV zeigen (öffnet die Anzeige, falls nötig)"},
				{"id": "tv_blackout", "icon": "moon", "label": "Blackout", "toggle": true, "accent": true, "tip": "TV schwarz schalten – die Szene bleibt geladen"},
			]},
			{"label": "Kampf", "buttons": [
				{"id": "ini_roll", "icon": "dice", "label": "Initiative", "tip": "Initiative für alle Figuren würfeln und Runde 1 beginnen"},
				{"id": "ini_next", "icon": "next", "label": "Nächster Zug"},
			]},
		]},
		{"label": "Spieler-TV", "groups": [
			{"label": "Anzeige", "buttons": [
				{"id": "tv_open", "icon": "tv", "label": "Anzeige", "toggle": true, "accent": true, "tip": "Spieleranzeige öffnen oder schließen (Bildschirm im Panel „Spieleranzeige“ wählen)"},
				{"id": "tv_show", "icon": "play", "label": "Szene zeigen", "tip": "Die Szene aus der DM-Ansicht auf dem TV zeigen"},
				{"id": "tv_standby", "icon": "standby", "label": "Standby", "tip": "Den TV leeren, ohne die Anzeige zu schließen"},
				{"id": "tv_blackout", "icon": "moon", "label": "Blackout", "toggle": true, "accent": true, "tip": "TV schwarz schalten – die Szene bleibt geladen"},
			]},
			{"label": "TV-Ausschnitt", "buttons": [
				{"id": "tv_zoom_in", "icon": "zoom_in", "label": "Größer"},
				{"id": "tv_zoom_out", "icon": "zoom_out", "label": "Kleiner"},
				{"id": "tv_fit", "icon": "fit", "label": "Einpassen", "tip": "Die ganze Karte auf dem TV zeigen"},
				{"id": "tv_rotate", "icon": "rotate", "label": "Drehen", "tip": "TV-Bild um 90° drehen"},
				{"id": "tv_center", "icon": "crosshair", "label": "Zentrieren", "tip": "TV auf die Mitte der DM-Ansicht zentrieren"},
				{"id": "tv_scale", "icon": "measure", "label": "Maßstab", "tip": "Maßstabsgetreu: ein Feld hat auf dem TV die kalibrierte echte Größe"},
			]},
		]},
		{"label": "Aufbau", "groups": [
			{"label": "Werkzeug", "buttons": [
				{"id": "select_b", "icon": "cursor", "label": "Auswählen", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.SELECT]},
			]},
			{"label": "Sichtlinien", "buttons": [
				{"id": "wall", "icon": "wall", "label": "Wand", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.WALL]},
				{"id": "cliff", "icon": "cliff", "label": "Klippe", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.CLIFF]},
				{"id": "door", "icon": "door", "label": "Tür", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.DOOR]},
				{"id": "erase", "icon": "eraser", "label": "Löschen", "radio": "tool", "tip": TOOL_HINTS[MapView.Tool.BARRIER_ERASE]},
			]},
			{"label": "Objekte", "buttons": [
				{"id": "assets", "icon": "box", "label": "Asset setzen", "tip": "Asset aus der Bibliothek wählen und auf die Karte setzen"},
				{"id": "delete", "icon": "trash", "label": "Entfernen", "tip": "Die gewählte Figur oder das gewählte Objekt löschen (Entf)"},
			]},
			{"label": "Szene", "buttons": [
				{"id": "vision", "icon": "eye", "label": "Dynamische Sicht", "toggle": true, "tip": "Spielerfiguren sehen entlang von Sichtlinien. Gegner außerhalb ihrer Sicht verschwinden vom TV, Erkundetes bleibt abgedunkelt sichtbar."},
				{"id": "darkness", "icon": "moon", "label": "Dunkelheit", "toggle": true, "tip": "Dunkle Szene: Die Gruppe sieht nur, was beleuchtet ist oder in ihrer Dunkelsicht liegt."},
			]},
			{"label": "Wetter", "buttons": [
				{"id": "weather_", "icon": "sun", "label": "Keines", "radio": "weather", "pressed": true},
				{"id": "weather_rain", "icon": "rain", "label": "Regen", "radio": "weather"},
				{"id": "weather_snow", "icon": "snow", "label": "Schnee", "radio": "weather"},
				{"id": "weather_embers", "icon": "flame", "label": "Glut", "radio": "weather"},
				{"id": "weather_mist", "icon": "cloud", "label": "Schwaden", "radio": "weather"},
			]},
		]},
	]


func _ready() -> void:
	name = "PlayWorkspace"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Ein schlichter Node als Elternteil entkoppelt Szenen-Hosts und TV-Fenster von der
	# Sichtbarkeit dieses Arbeitsbereichs – der TV läuft weiter, wenn der DM woanders arbeitet.
	_runtime = Node.new()
	add_child(_runtime)
	player = PlayerWindow.new()
	player.closed.connect(_sync_tv_buttons)
	_runtime.add_child(player)

	_view = MapView.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.tv_frame_provider = _tv_frame
	_view.selection_changed.connect(_on_selection_changed)
	add_child(_view)
	_build_canvas_overlays()


func build_panels() -> Array:
	_properties = PropertiesPanel.new(self)
	_initiative = InitiativePanel.new(self)
	_dice = DicePanel.new(self)
	var specs := [
		{"id": "scenes", "title": "Szenen", "icon": "scene", "zone": "left", "control": _build_scene_panel()},
	]
	for entry: Array in [["creature", "Bestiarium", "dragon"], ["character", "Charaktere", "users"], ["asset", "Assets", "box"]]:
		var palette := PalettePanel.new(entry[0])
		palette.picked.connect(begin_place)
		_palettes.append(palette)
		specs.append({"id": "palette_" + entry[0], "title": entry[1], "icon": entry[2], "zone": "left",
				"control": palette, "collapsed": entry[0] != "creature"})
	specs.append_array([
		{"id": "properties", "title": "Eigenschaften", "icon": "list", "zone": "right", "control": _properties, "stretch": 2.0},
		{"id": "tool", "title": "Werkzeug", "icon": "brush", "zone": "right", "control": _build_tool_panel(), "stretch": 0.6},
		{"id": "tv", "title": "Spieleranzeige", "icon": "tv", "zone": "right", "control": _build_tv_panel(), "collapsed": true},
		{"id": "initiative", "title": "Initiative", "icon": "sword", "zone": "bottom", "control": _initiative, "stretch": 1.4},
		{"id": "dice", "title": "Würfel", "icon": "dice", "zone": "bottom", "control": _dice},
		{"id": "log", "title": "Protokoll", "icon": "note", "zone": "bottom", "control": LogPanel.new(shell), "stretch": 0.8},
	])
	return specs


func ws_ready() -> void:
	_refresh_screens()
	Library.campaigns_changed.connect(_sync_with_library)
	Library.active_session_changed.connect(_sync_with_library)
	Library.quitting.connect(_flush_fog)
	Library.map_changed.connect(_on_map_changed)
	Library.map_deleted.connect(_on_map_deleted)
	Library.settings_changed.connect(_sync_calibration)
	Library.assets.item_changed.connect(_on_asset_changed)
	get_window().files_dropped.connect(_on_files_dropped)
	_sync_with_library()
	_sync_calibration()
	_sync_tv_buttons()
	_set_tool(MapView.Tool.SELECT)


func status_items() -> Array[String]:
	var items: Array[String] = []
	items.append("Vorschau: " + (_preview.name if _preview else "–"))
	var scene := preview_scene()
	if scene:
		items.append("Feld %d px" % roundi(scene.cell_px))
		items.append("Zoom %d %%" % roundi(_view.camera.zoom.x * 100.0))
	return items


## Für die Titelleiste: [Text, Farb-Token]
func tv_state() -> Array:
	if not player.visible:
		return ["TV aus", "fg_faint"]
	if player.blackout:
		return ["TV: Blackout", "warn"]
	if _live:
		return ["TV: " + _live.name, "ok"]
	return ["TV: Standby", "fg_dim"]


func can_undo() -> bool:
	return preview_scene() != null and preview_scene().can_undo()


func can_redo() -> bool:
	return preview_scene() != null and preview_scene().can_redo()


func undo() -> void:
	if can_undo():
		preview_scene().undo()
		say("Rückgängig gemacht.")


func redo() -> void:
	if can_redo():
		preview_scene().redo()
		say("Wiederholt.")


# --- Ribbon ---------------------------------------------------------------------------------

func on_tool(id: String, pressed: bool) -> void:
	if TOOLS.has(id):
		_set_tool(TOOLS[id])
		return
	var scene := preview_scene()
	if id.begins_with("weather_"):
		if scene:
			scene.set_weather(id.trim_prefix("weather_"), scene.data.weather_strength)
			_properties.call("refresh")
		return
	match id:
		"fog_clear":
			if scene:
				scene.fog.fill(true)
				say("Der Nebel der Szene ist aufgedeckt.")
		"fog_fill":
			if scene:
				scene.reset_fog()
				say("Die Szene ist wieder verhüllt.")
		"add_pc":
			_add_token(true)
		"add_foe":
			_add_token(false)
		"bestiary":
			dock.reveal("palette_creature")
		"party":
			_place_party()
		"assets":
			dock.reveal("palette_asset")
		"delete":
			delete_selection()
		"tv_open":
			if pressed:
				open_player()
			else:
				player.close()
		"tv_show":
			if _preview:
				if not player.visible:
					open_player()
				go_live(_preview)
		"tv_standby":
			go_live(null)
		"tv_blackout":
			player.set_blackout(pressed)
		"tv_zoom_in":
			player.zoom_by(1.15)
		"tv_zoom_out":
			player.zoom_by(1.0 / 1.15)
		"tv_fit":
			player.fit_map()
		"tv_rotate":
			player.rotate_cw()
		"tv_center":
			if _live != null and _live == _preview:
				player.center_on(_view.view_center())
			else:
				say("Zentrieren geht nur, wenn die Szene der DM-Ansicht auch auf dem TV läuft.")
		"tv_scale":
			if not player.use_calibrated_scale():
				say("Der TV ist noch nicht kalibriert. Miss unter Einstellungen › TV-Kalibrierung das Prüfquadrat aus.")
		"ini_roll":
			dock.reveal("initiative")
			_initiative.call("roll_all")
		"ini_next":
			_initiative.call("step", 1)
		"vision":
			if scene:
				scene.set_auto_reveal(pressed)
		"darkness":
			if scene:
				scene.set_darkness(pressed)


func _set_tool(tool: MapView.Tool) -> void:
	_view.tool = tool
	_hint.text = TOOL_HINTS.get(tool, "")
	if tool != MapView.Tool.PLACE:
		for palette: Control in _palettes:
			palette.call("clear_selection")
	if tool == MapView.Tool.SELECT and ribbon:
		ribbon.set_pressed("select", true)


## Schaltet auf „Platzieren" mit dem gewählten Eintrag einer Liste.
func begin_place(kind: String, data: Dictionary) -> void:
	if preview_scene() == null:
		say("Erst eine Szene öffnen, dann lässt sich etwas platzieren.")
		return
	_view.place_payload = {"kind": kind, "data": data}
	for id: String in TOOLS:
		ribbon.clear_radio(id)
	_set_tool(MapView.Tool.PLACE)


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed():
		return
	if (event as InputEventKey).keycode == KEY_ESCAPE and _view.tool == MapView.Tool.PLACE:
		_set_tool(MapView.Tool.SELECT)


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
	map_scene.changed.connect(_on_scene_changed.bind(map_scene))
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


## Ein Asset wurde im Asset-Editor geändert: Szenen, die es verwenden, bauen ihre Objekte neu.
func _on_asset_changed(_asset_id: String) -> void:
	for map_scene: MapScene in _loaded.values():
		if not map_scene.data.objects.is_empty():
			map_scene.refresh_map()


func _flush_fog() -> void:
	for map_scene: MapScene in _loaded.values():
		map_scene.fog.flush()


func preview_scene() -> MapScene:
	return _loaded.get(_preview.id) if _preview else null


func selected_token() -> Token:
	return _view.selected_token()


func select_token(token: Token) -> void:
	_view.select(token)


func delete_selection() -> void:
	_view.delete_selection()


func _set_preview(data: SceneData) -> void:
	_preview = data
	var map_scene := _runtime_scene(data)
	_view.set_scene(map_scene)
	_refresh_scene_list()
	_sync_scene_buttons()
	_properties.call("show_target", null)
	_initiative.call("refresh")


func go_live(data: SceneData) -> void:
	_live = data
	player.set_scene(_runtime_scene(data))
	_refresh_scene_list()
	say("Der TV zeigt jetzt „%s“." % data.name if data else "Der TV ist auf Standby.")


func _refresh_scene_list() -> void:
	for map_scene: MapScene in _loaded.values():
		map_scene.set_active(map_scene.data == _preview or map_scene.data == _live)
		map_scene.audible = map_scene.data == _live and player.visible
	_scene_list.clear()
	for data in _session_scenes():
		var index := _scene_list.add_item(data.name, Icons.get_icon("tv" if data == _live else "scene"))
		_scene_list.set_item_icon_modulate(index, Look.c("ok") if data == _live else Look.c("fg_faint"))
		if data == _live:
			_scene_list.set_item_tooltip(index, "Diese Szene läuft gerade auf dem TV.")
		if data == _preview:
			_scene_list.select(index)


func _sync_scene_buttons() -> void:
	var scene := preview_scene()
	if ribbon == null:
		return
	ribbon.set_pressed("vision", scene != null and scene.data.auto_reveal)
	ribbon.set_pressed("darkness", scene != null and scene.data.darkness)
	ribbon.set_pressed("weather_" + (scene.data.weather if scene else ""), true)
	_grid_button.set_pressed_no_signal(scene != null and scene.data.grid_visible)


func _on_scene_changed(map_scene: MapScene) -> void:
	if map_scene != preview_scene():
		return
	_sync_scene_buttons()
	_properties.call("refresh")
	_initiative.call("refresh")


func _on_selection_changed() -> void:
	_properties.call("show_target", _view.selection())
	if _view.selection():
		dock.reveal("properties")


func _tv_frame() -> PackedVector2Array:
	if player.visible and _live != null and _live == _preview:
		return player.get_view_polygon()
	return PackedVector2Array()


func _add_token(is_pc: bool) -> void:
	var map_scene := preview_scene()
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
	_view.select(map_scene.add_token(token))


## Stellt alle Spielercharaktere (der aktiven Kampagne oder ohne Kampagne) in der Bildmitte auf.
func _place_party() -> void:
	var map_scene := preview_scene()
	if map_scene == null:
		return
	var placed := 0
	for character: Dictionary in Library.characters.sorted():
		var campaign_id := String(character.get("campaign_id", ""))
		if not campaign_id.is_empty() and Library.active_campaign and campaign_id != Library.active_campaign.id:
			continue
		var offset := Vector2(placed % 3 - 1, placed / 3) * map_scene.cell_px
		map_scene.add_character_token(character, _view.view_center() + offset)
		placed += 1
	if placed == 0:
		say("Es gibt noch keine Spielercharaktere. Lege sie im Arbeitsbereich „Spieler“ an.")
	else:
		say("%d Spielercharaktere stehen auf der Karte." % placed)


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
		say("Die Datei ließ sich nicht als Karte importieren.")
		return
	var data := Library.create_scene(Library.active_campaign, Library.active_session, map, map.name)
	_set_preview(data)
	say("Karte „%s“ importiert und als Szene angelegt." % map.name)


# --- Spieler-TV -----------------------------------------------------------------------------

func open_player() -> void:
	player.open(_screen_option.get_selected_id(), _fullscreen_check.button_pressed)
	get_window().grab_focus()
	_sync_tv_buttons()


func _sync_tv_buttons() -> void:
	if ribbon:
		ribbon.set_pressed("tv_open", player.visible)
		ribbon.set_pressed("tv_blackout", player.blackout)
	_refresh_scene_list()


func _sync_calibration() -> void:
	if PlayerWindow.is_calibrated():
		var cell_mm := float(Library.get_setting("tv_cell_mm", PlayerWindow.DEFAULT_CELL_MM))
		_calibration_label.text = "Kalibriert: Mit „Maßstab“ ist ein Feld auf dem TV %s mm groß." % str(snappedf(cell_mm, 0.1))
	else:
		_calibration_label.text = "Noch nicht kalibriert. Unter Einstellungen › TV-Kalibrierung das Prüfquadrat ausmessen."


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


# --- Aufbau ---------------------------------------------------------------------------------

## Über der Arbeitsfläche liegt nur wenig: der Hinweis zum Werkzeug oben links und eine kleine
## Leiste unten in der Mitte.
func _build_canvas_overlays() -> void:
	_hint_panel = PanelContainer.new()
	_hint_panel.add_theme_stylebox_override("panel", Look.box(Look.c("overlay"), Color.TRANSPARENT, 4, 0, 6))
	_hint_panel.position = Vector2(10, 10)
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint_panel)
	_hint = Ui.label("", "Hint")
	_hint.add_theme_color_override("font_color", Look.c("fg_dim"))
	_hint_panel.add_child(_hint)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Look.box(Look.c("overlay"), Look.c("line_soft"), 5, 1, 3))
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_bottom = -10
	add_child(bar)
	var row := Ui.hbox(2)
	bar.add_child(row)
	_grid_button = Ui.icon_button("grid", "Raster ein- oder ausblenden", func(on: bool) -> void:
		if preview_scene():
			preview_scene().set_grid_visible(on), true)
	row.add_child(_grid_button)
	_snap_button = Ui.icon_button("target", "Am Raster einrasten (Alt kehrt es für einen Klick um)", func(on: bool) -> void:
		_view.snap_enabled = on, true)
	_snap_button.set_pressed_no_signal(true)
	row.add_child(_snap_button)
	row.add_child(Ui.icon_button("fit", "Karte einpassen", func() -> void: _view.fit_map()))
	row.add_child(Ui.icon_button("zoom_in", "Vergrößern", func() -> void: _view.zoom_at(_view.size * 0.5, 1.25)))
	row.add_child(Ui.icon_button("zoom_out", "Verkleinern", func() -> void: _view.zoom_at(_view.size * 0.5, 0.8)))


func _build_scene_panel() -> Control:
	var box := Ui.vbox(4)
	_session_label = Ui.wrap("", "Dim")
	box.add_child(Ui.padded(_session_label, 6))
	_scene_list = ItemList.new()
	_scene_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scene_list.custom_minimum_size.y = 90
	_scene_list.fixed_icon_size = Vector2i(16, 16)
	_scene_list.item_selected.connect(func(index: int) -> void: _set_preview(_session_scenes()[index]))
	_scene_list.item_activated.connect(func(index: int) -> void: on_tool("tv_show", true))
	_scene_list.tooltip_text = "Klick öffnet die Szene in der DM-Ansicht, Doppelklick zeigt sie auf dem TV."
	box.add_child(_scene_list)
	box.add_child(Ui.padded(Ui.hint("Bild oder Video ins Fenster ziehen legt eine neue Szene an."), 6))
	return box


func _build_tool_panel() -> Control:
	var parts := Ui.scroll_box()
	var box: VBoxContainer = parts[1]
	_brush = HSlider.new()
	_brush.min_value = 0.5
	_brush.max_value = 8.0
	_brush.step = 0.5
	_brush.value = 2.0
	_brush.tooltip_text = "Größe des Nebelpinsels in Feldern"
	_brush.value_changed.connect(func(value: float) -> void: _view.brush_cells = value)
	box.add_child(Ui.row("Nebelpinsel", _brush))
	_cliff_spin = Ui.spin(0.5, 100, 0.5, " Felder", func(value: float) -> void: _view.cliff_height_cells = value)
	_cliff_spin.value = 2.0
	_cliff_spin.tooltip_text = "Höhe der Klippen, die du als Nächstes zeichnest. 1 Feld = 5 ft.\nJe höher die Klippe, desto näher muss man an die Kante, um hinabzusehen."
	box.add_child(Ui.row("Klippenhöhe", _cliff_spin))
	return parts[0]


func _build_tv_panel() -> Control:
	var parts := Ui.scroll_box()
	var box: VBoxContainer = parts[1]
	var screen_row := Ui.hbox(4)
	_screen_option = OptionButton.new()
	_screen_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen_option.clip_text = true
	screen_row.add_child(_screen_option)
	screen_row.add_child(Ui.icon_button("refresh", "Bildschirme neu einlesen", _refresh_screens))
	box.add_child(screen_row)
	_fullscreen_check = Ui.check("Vollbild auf diesem Bildschirm")
	box.add_child(_fullscreen_check)
	_calibration_label = Ui.hint("")
	box.add_child(_calibration_label)
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = float(Library.get_setting("sound_volume", 1.0))
	volume.value_changed.connect(func(value: float) -> void: Library.set_setting("sound_volume", value))
	box.add_child(Ui.row("Lautstärke", volume))
	box.add_child(Ui.hint("Öffnen, Szene zeigen, Blackout und den Ausschnitt steuerst du im Ribbon."))
	return parts[0]
