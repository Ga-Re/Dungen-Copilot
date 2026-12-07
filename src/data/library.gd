extends Node
## Zentrale Datenhaltung (Autoload „Library"): Kartenbibliothek, Kampagnen, Speichern und Laden.
##
## Ordnerstruktur unter `root_dir`:
##   settings.json
##   maps/<karten-id>/map.json + Kartendatei + thumb.png
##   campaigns/<kampagnen-id>/campaign.json            (Name, Sessions, Szenen-Reihenfolge)
##   campaigns/<kampagnen-id>/scenes/<szenen-id>.json  (Karte, Figuren, Einstellungen)
##   campaigns/<kampagnen-id>/scenes/<szenen-id>.fog.png
##
## Änderungen werden nur als „dirty" markiert und kurz darauf gesammelt geschrieben.
## Niemand muss manuell speichern.

## Karten wurden hinzugefügt oder entfernt.
signal maps_changed
## Name oder Raster einer Karte haben sich geändert.
signal map_changed(map: MapEntry)
signal map_deleted(map_id: String)
## Struktur oder Namen von Kampagnen, Sessions oder Szenen haben sich geändert.
signal campaigns_changed
signal active_session_changed
## Ein Wert aus `get_setting` hat sich geändert.
signal settings_changed
## Die App wird beendet – letzte Gelegenheit, Laufzeitdaten (z. B. Nebel) zu sichern.
signal quitting
## Die mitgelieferten SRD-Daten (Kreaturen, Kompendium) sind fertig geladen.
signal srd_loaded

const SCHEMA_VERSION := 1
const SAVE_DELAY := 1.0
const THUMB_SIZE := 384
const IMAGE_EXTENSIONS: PackedStringArray = ["png", "jpg", "jpeg", "webp"]
const VIDEO_EXTENSIONS: PackedStringArray = ["mp4", "webm", "mov", "m4v", "mkv"]
const AUDIO_EXTENSIONS: PackedStringArray = ["ogg", "mp3", "wav"]
const SRD_DIR := "res://data/srd"
## Klasse aus dem Addon gd-hwvideo. Nur über ClassDB angesprochen, damit das Projekt
## auch ohne das Addon (z. B. auf einer anderen Plattform) startet.
const VIDEO_STREAM_CLASS := "HwVideoStream"

var root_dir := ""
## Karten-ID -> MapEntry
var maps: Dictionary = {}
var campaigns: Array[CampaignData] = []
var active_campaign: CampaignData
var active_session: SessionData
## Sammlungen als Dictionaries (siehe Store): Assets, eigene Kreaturen, Spielercharaktere, Notizen.
var assets: Store
var creatures: Store
var characters: Store
var notes: Store
## Mitgelieferte SRD-Daten (nur lesen). Leer, bis `srd_loaded` gefeuert hat.
var srd_creatures: Array = []
var srd_entries: Array = []
var srd_ready := false

var _settings: Dictionary = {}
var _textures: Dictionary = {}  # Karten-ID -> WeakRef(Texture2D)
var _thumbnails: Dictionary = {}  # Karten-ID -> Texture2D
var _dirty_maps: Dictionary = {}  # MapEntry -> true
var _dirty_campaigns: Dictionary = {}  # CampaignData -> true
var _dirty_scenes: Dictionary = {}  # SceneData -> CampaignData
var _dirty_settings := false
var _save_timer: Timer
var _tasks: Array[int] = []


func _ready() -> void:
	# Für Tests lässt sich der Datenordner umbiegen, ohne echte Daten anzufassen.
	root_dir = OS.get_environment("DUNGEON_COPILOT_DATA")
	if root_dir.is_empty():
		root_dir = OS.get_user_data_dir().path_join("library")
	DirAccess.make_dir_recursive_absolute(_maps_dir())
	DirAccess.make_dir_recursive_absolute(_campaigns_dir())

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DELAY
	_save_timer.timeout.connect(flush)
	add_child(_save_timer)
	set_process(false)
	get_tree().node_added.connect(_on_node_added)

	assets = _open_store("assets", true)
	creatures = _open_store("creatures")
	characters = _open_store("characters")
	notes = _open_store("notes")
	_load_maps()
	_load_campaigns()
	run_async(_load_srd_task)
	if campaigns.is_empty():
		DemoContent.seed(self)
	_restore_active()
	apply_video_settings()

	get_tree().auto_accept_quit = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quitting.emit()
		wait_for_tasks()
		flush()
		get_tree().quit()


func _process(_delta: float) -> void:
	for i in range(_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_tasks[i])
			_tasks.remove_at(i)
	if _tasks.is_empty():
		set_process(false)


static func new_id() -> String:
	return "%08x%08x" % [randi(), randi()]


# --- Hintergrundarbeit ---------------------------------------------------------------------

## Führt `work` in einem Worker-Thread aus. Ergebnisse müssen per call_deferred zurück.
func run_async(work: Callable) -> void:
	_tasks.append(WorkerThreadPool.add_task(work))
	set_process(true)


func wait_for_tasks() -> void:
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()


# --- Karten ----------------------------------------------------------------------------------

func get_map(map_id: String) -> MapEntry:
	return maps.get(map_id)


func add_map(map: MapEntry) -> void:
	if map.id.is_empty():
		map.id = new_id()
	maps[map.id] = map
	save_map(map)
	maps_changed.emit()


func save_map(map: MapEntry) -> void:
	DirAccess.make_dir_recursive_absolute(_map_dir(map.id))
	var data := map.to_dict()
	data["schema"] = SCHEMA_VERSION
	JsonIO.write_atomic(_map_dir(map.id).path_join("map.json"), data)


## Nach Änderungen an Name oder Raster einer Karte aufrufen.
func touch_map(map: MapEntry) -> void:
	_dirty_maps[map] = true
	_save_timer.start()
	map_changed.emit(map)


## Verschiebt die Karte samt Datei in den Papierkorb. Szenen, die sie verwenden, bleiben
## erhalten und zeigen eine leere Fläche.
func delete_map(map: MapEntry) -> void:
	maps.erase(map.id)
	_dirty_maps.erase(map)
	_textures.erase(map.id)
	_thumbnails.erase(map.id)
	_trash(_map_dir(map.id))
	maps_changed.emit()
	map_deleted.emit(map.id)


## Anzahl der Szenen (über alle Kampagnen), die diese Karte verwenden.
func count_scenes_using(map_id: String) -> int:
	var count := 0
	for campaign in campaigns:
		for scene: SceneData in campaign.scenes.values():
			if scene.map_id == map_id:
				count += 1
	return count


## Lädt das Vorschaubild einer Karte. Fehlt es noch, wird es im Hintergrund erzeugt.
func load_thumbnail(map: MapEntry, on_loaded: Callable) -> void:
	if _thumbnails.has(map.id):
		on_loaded.call(_thumbnails[map.id])
		return
	if map.kind == MapEntry.KIND_PROCEDURAL or map.kind == MapEntry.KIND_BLANK:
		_thumbnails[map.id] = _procedural_thumbnail(map)
		on_loaded.call(_thumbnails[map.id])
		return
	if map.kind == MapEntry.KIND_VIDEO and not FileAccess.file_exists(_map_dir(map.id).path_join("thumb.png")):
		if video_supported():
			_make_video_thumbnail(map, on_loaded)
		return
	run_async(_thumbnail_task.bind(map.id, _map_dir(map.id), map.file, on_loaded))


func _thumbnail_task(map_id: String, dir: String, file: String, on_loaded: Callable) -> void:
	var thumb_path := dir.path_join("thumb.png")
	var thumb: Image = null
	if FileAccess.file_exists(thumb_path):
		thumb = Image.load_from_file(thumb_path)
	else:
		var image := Image.load_from_file(dir.path_join(file))
		if image != null and not image.is_empty():
			image.generate_mipmaps()
			thumb = _make_thumbnail(image)
			thumb.save_png(thumb_path)
	_thumbnail_done.call_deferred(map_id, thumb, on_loaded)


func _thumbnail_done(map_id: String, thumb: Image, on_loaded: Callable) -> void:
	if thumb == null or thumb.is_empty() or not maps.has(map_id):
		return
	_thumbnails[map_id] = ImageTexture.create_from_image(thumb)
	if on_loaded.is_valid():
		on_loaded.call(_thumbnails[map_id])


## Erwartet ein Bild mit Mipmaps, damit das Verkleinern sauber und schnell ist.
static func _make_thumbnail(image: Image) -> Image:
	var thumb: Image = image.duplicate()
	var scale := float(THUMB_SIZE) / maxf(thumb.get_width(), thumb.get_height())
	if scale < 1.0:
		thumb.resize(maxi(1, roundi(thumb.get_width() * scale)), maxi(1, roundi(thumb.get_height() * scale)),
				Image.INTERPOLATE_TRILINEAR)
	thumb.clear_mipmaps()
	return thumb


func _procedural_thumbnail(map: MapEntry) -> Texture2D:
	var gradient := Gradient.new()
	if map.kind == MapEntry.KIND_BLANK:
		var base := Color.from_string(map.params.get("color", ""), Color.DIM_GRAY)
		map = MapEntry.new()
		map.size = Vector2(4, 3)
		map.params = {"color_a": base.darkened(0.15).to_html(), "color_b": base.to_html(), "water_color": base.lightened(0.1).to_html()}
	gradient.set_color(0, Color.from_string(map.params.get("color_a", ""), Color.DIM_GRAY))
	gradient.set_color(1, Color.from_string(map.params.get("water_color", ""), Color.GRAY))
	gradient.add_point(0.55, Color.from_string(map.params.get("color_b", ""), Color.GRAY))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 192
	texture.height = roundi(192.0 * map.size.y / map.size.x)
	texture.fill_to = Vector2(1, 1)
	return texture


## Animierte Karten brauchen das Addon gd-hwvideo.
func video_supported() -> bool:
	return ClassDB.class_exists(VIDEO_STREAM_CLASS)


## Dateiendungen, die sich als Karte importieren lassen.
func importable_extensions() -> PackedStringArray:
	return IMAGE_EXTENSIONS + VIDEO_EXTENSIONS if video_supported() else IMAGE_EXTENSIONS


func is_importable(path: String) -> bool:
	return path.get_extension().to_lower() in importable_extensions()


## Filter für Dateidialoge.
func import_filter() -> String:
	var patterns: Array[String] = []
	for extension in importable_extensions():
		patterns.append("*." + extension)
	return ", ".join(patterns) + " ; Karten (Bilder und Videos)"


func map_file_path(map: MapEntry) -> String:
	return _map_dir(map.id).path_join(map.file)


## Reicht die Einstellung zur Hardware-Dekodierung an das Addon weiter (wirkt auf neu geöffnete Videos).
func apply_video_settings() -> void:
	OS.set_environment("GD_HWVIDEO_VT", "1" if get_setting("video_hw_decode", true) else "0")


## Endlos laufender Videostream für eine Datei (nur wenn video_supported()).
func make_video_stream(path: String) -> VideoStream:
	var stream: VideoStream = ClassDB.instantiate(VIDEO_STREAM_CLASS)
	stream.file = path
	stream.set("loop", true)
	return stream


## Kopiert eine Bild- oder Videodatei in die Bibliothek. `on_done` bekommt den neuen MapEntry
## oder null, wenn die Datei nicht gelesen werden konnte.
func import_map(source_path: String, on_done: Callable) -> void:
	if source_path.get_extension().to_lower() in VIDEO_EXTENSIONS:
		if video_supported():
			run_async(_import_video_task.bind(new_id(), source_path, on_done))
		else:
			push_warning("Videos werden ohne das Addon gd-hwvideo nicht unterstützt: " + source_path)
			on_done.call(null)
		return
	run_async(_import_map_task.bind(new_id(), source_path, on_done))


func _import_video_task(map_id: String, source_path: String, on_done: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(_map_dir(map_id))
	var target := _map_dir(map_id).path_join(source_path.get_file())
	var ok := DirAccess.copy_absolute(source_path, target) == OK
	_import_video_done.call_deferred(map_id, target, ok, on_done)


func _import_video_done(map_id: String, target: String, copied: bool, on_done: Callable) -> void:
	var map: MapEntry = null
	var resolution := Vector2i.ZERO
	if copied:
		resolution = make_video_stream(target).call("get_resolution")
	if resolution.x > 0 and resolution.y > 0:
		map = MapEntry.new()
		map.id = map_id
		map.kind = MapEntry.KIND_VIDEO
		map.name = target.get_file().get_basename()
		map.file = target.get_file()
		map.size = Vector2(resolution)
		add_map(map)
	else:
		push_warning("Video konnte nicht importiert werden: " + target.get_file())
		_trash(_map_dir(map_id))
	if on_done.is_valid():
		on_done.call(map)


## Spielt das Video kurz unsichtbar an und speichert ein Bild daraus als Vorschaubild.
func _make_video_thumbnail(map: MapEntry, on_loaded: Callable) -> void:
	var image := await grab_video_frame(map_file_path(map))
	if image == null or not maps.has(map.id):
		return
	image.generate_mipmaps()
	var thumb := _make_thumbnail(image)
	thumb.save_png(_map_dir(map.id).path_join("thumb.png"))
	_thumbnail_done(map.id, thumb, on_loaded)


## Spielt ein Video kurz unsichtbar an und liefert ein Bild daraus (oder null).
func grab_video_frame(path: String) -> Image:
	var holder := SubViewport.new()
	holder.size = Vector2i(2, 2)
	holder.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(holder)
	var player := VideoStreamPlayer.new()
	player.stream = make_video_stream(path)
	player.volume_db = -80.0
	holder.add_child(player)
	player.play()
	await get_tree().create_timer(0.5).timeout
	var texture := player.get_video_texture()
	var image: Image = texture.get_image() if texture else null
	holder.queue_free()
	if image == null or image.is_empty():
		return null
	return image


func _import_map_task(map_id: String, source_path: String, on_done: Callable) -> void:
	var image := Image.load_from_file(source_path)
	var ok := image != null and not image.is_empty()
	if ok:
		DirAccess.make_dir_recursive_absolute(_map_dir(map_id))
		var target := _map_dir(map_id).path_join(source_path.get_file())
		ok = DirAccess.copy_absolute(source_path, target) == OK
	if ok:
		image.generate_mipmaps()
		_make_thumbnail(image).save_png(_map_dir(map_id).path_join("thumb.png"))
	_import_map_done.call_deferred(map_id, source_path, image if ok else null, on_done)


func _import_map_done(map_id: String, source_path: String, image: Image, on_done: Callable) -> void:
	var map: MapEntry = null
	if image:
		map = MapEntry.new()
		map.id = map_id
		map.name = source_path.get_file().get_basename()
		map.file = source_path.get_file()
		map.size = Vector2(image.get_size())
		var texture := ImageTexture.create_from_image(image)
		_textures[map_id] = weakref(texture)
		add_map(map)
		# Die Textur lebt nur, solange jemand sie hält – der Aufrufer bekommt sie per load_map_texture.
		if on_done.is_valid():
			on_done.call(map)
		texture = null
	else:
		push_warning("Karte konnte nicht importiert werden: " + source_path)
		if on_done.is_valid():
			on_done.call(null)


## Lädt die Textur einer Bildkarte im Hintergrund. `on_loaded` bekommt die Textur (oder null).
## Bereits geladene Texturen kommen sofort aus dem Cache.
func load_map_texture(map: MapEntry, on_loaded: Callable) -> void:
	var cached: WeakRef = _textures.get(map.id)
	if cached and cached.get_ref():
		on_loaded.call(cached.get_ref())
		return
	run_async(_load_texture_task.bind(map.id, _map_dir(map.id).path_join(map.file), on_loaded))


func _load_texture_task(map_id: String, path: String, on_loaded: Callable) -> void:
	var image := Image.load_from_file(path)
	if image != null and not image.is_empty():
		image.generate_mipmaps()
	else:
		image = null
	_load_texture_done.call_deferred(map_id, image, on_loaded)


func _load_texture_done(map_id: String, image: Image, on_loaded: Callable) -> void:
	var texture: Texture2D = null
	if image:
		texture = ImageTexture.create_from_image(image)
		_textures[map_id] = weakref(texture)
	if on_loaded.is_valid():
		on_loaded.call(texture)


# --- Kampagnen, Sessions, Szenen ----------------------------------------------------------------

func create_campaign(campaign_name: String) -> CampaignData:
	var campaign := CampaignData.new()
	campaign.id = new_id()
	campaign.name = campaign_name
	campaigns.append(campaign)
	DirAccess.make_dir_recursive_absolute(_scenes_dir(campaign))
	touch_campaign(campaign)
	return campaign


func create_session(campaign: CampaignData, session_name: String) -> SessionData:
	var session := SessionData.new()
	session.id = new_id()
	session.name = session_name
	campaign.sessions.append(session)
	touch_campaign(campaign)
	return session


func create_scene(campaign: CampaignData, session: SessionData, map: MapEntry, scene_name: String) -> SceneData:
	var scene := SceneData.new()
	scene.id = new_id()
	scene.name = scene_name
	scene.map_id = map.id
	campaign.scenes[scene.id] = scene
	session.scene_ids.append(scene.id)
	touch_scene(campaign, scene)
	touch_campaign(campaign)
	return scene


## Nach Änderungen an Name oder Struktur einer Kampagne aufrufen.
func touch_campaign(campaign: CampaignData) -> void:
	_dirty_campaigns[campaign] = true
	_save_timer.start()
	campaigns_changed.emit()


## Nach Änderungen am Inhalt einer Szene aufrufen (Figuren, Einstellungen).
## Mit `renamed` zusätzlich, wenn sich der Name geändert hat.
func touch_scene(campaign: CampaignData, scene: SceneData, renamed := false) -> void:
	_dirty_scenes[scene] = campaign
	_save_timer.start()
	if renamed:
		campaigns_changed.emit()


## Löschen verschiebt die Dateien in den Papierkorb, statt sie endgültig zu entfernen.
func delete_campaign(campaign: CampaignData) -> void:
	campaigns.erase(campaign)
	_dirty_campaigns.erase(campaign)
	for scene: SceneData in campaign.scenes.values():
		_dirty_scenes.erase(scene)
	_trash(_campaign_dir(campaign))
	if active_campaign == campaign:
		set_active(null, null)
	campaigns_changed.emit()


func delete_session(campaign: CampaignData, session: SessionData) -> void:
	campaign.sessions.erase(session)
	for scene_id in session.scene_ids:
		if not campaign.is_scene_referenced(scene_id):
			_remove_scene_files(campaign, scene_id)
	if active_session == session:
		set_active(campaign, null)
	touch_campaign(campaign)


## Entfernt die Szene aus der Session. Verweist danach keine Session mehr darauf, wird sie gelöscht.
func delete_scene(campaign: CampaignData, session: SessionData, scene: SceneData) -> void:
	session.scene_ids.erase(scene.id)
	if not campaign.is_scene_referenced(scene.id):
		_remove_scene_files(campaign, scene.id)
	touch_campaign(campaign)


func set_active(campaign: CampaignData, session: SessionData) -> void:
	if campaign == active_campaign and session == active_session:
		return
	active_campaign = campaign
	active_session = session
	_dirty_settings = true
	_save_timer.start()
	active_session_changed.emit()


# --- Skalierung der Oberfläche -------------------------------------------------------------------

const UI_SCALES := [0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]

## Faktor, mit dem die Oberfläche gezeichnet wird: die Skalierung des Bildschirms (2 auf einem
## Retina-Display) mal der Wahl in den Einstellungen.
func ui_scale() -> float:
	var screen := maxf(1.0, DisplayServer.screen_get_scale(get_window().current_screen))
	return screen * clampf(float(get_setting("ui_scale", 1.0)), 0.5, 3.0)


## Wendet die Skalierung auf alle offenen Fenster an (nach einer Änderung in den Einstellungen).
func apply_ui_scale() -> void:
	var factor := ui_scale()
	var todo: Array[Node] = [get_tree().root]
	while not todo.is_empty():
		var node: Node = todo.pop_back()
		if node is Window and not node is PlayerWindow:
			(node as Window).content_scale_factor = factor
		todo.append_array(node.get_children())


## Jedes neue Fenster (Dialoge, Menüs, Tooltips, gelöste Panels) übernimmt die Skalierung. Eine
## Größe, die vor dem Einhängen gesetzt wurde, wächst mit (die Mindestgröße skaliert Godot selbst).
## Der TV bleibt unskaliert.
func _on_node_added(node: Node) -> void:
	var window := node as Window
	if window == null or window is PlayerWindow or window == get_tree().root:
		return
	var factor := ui_scale()
	if window.has_meta("ui_scaled") or is_equal_approx(factor, 1.0):
		window.content_scale_factor = factor
		return
	window.set_meta("ui_scaled", true)
	window.content_scale_factor = factor
	if not window.wrap_controls and not window is Popup:
		window.size = Vector2i(Vector2(window.size) * factor)


## Geräte- und App-Einstellungen (z. B. die TV-Kalibrierung), gespeichert in settings.json.
func get_setting(key: String, fallback: Variant = null) -> Variant:
	return _settings.get(key, fallback)


func set_setting(key: String, value: Variant) -> void:
	if _settings.get(key) == value:
		return
	_settings[key] = value
	_dirty_settings = true
	_save_timer.start()
	settings_changed.emit()


func fog_path(campaign: CampaignData, scene: SceneData) -> String:
	return _scenes_dir(campaign).path_join(scene.id + ".fog.png")


# --- Speichern ---------------------------------------------------------------------------------

## True, solange Änderungen noch nicht auf der Platte stehen.
func has_pending_changes() -> bool:
	if not _dirty_maps.is_empty() or not _dirty_campaigns.is_empty() or not _dirty_scenes.is_empty() or _dirty_settings:
		return true
	for store: Store in [assets, creatures, characters, notes]:
		if store.has_pending():
			return true
	return false


## Schreibt alle ausstehenden Änderungen sofort.
func flush() -> void:
	_save_timer.stop()
	for store: Store in [assets, creatures, characters, notes]:
		store.flush()
	for map: MapEntry in _dirty_maps:
		save_map(map)
	_dirty_maps.clear()

	for campaign: CampaignData in _dirty_campaigns:
		DirAccess.make_dir_recursive_absolute(_scenes_dir(campaign))
		var data := campaign.to_dict()
		data["schema"] = SCHEMA_VERSION
		JsonIO.write_atomic(_campaign_dir(campaign).path_join("campaign.json"), data)
	_dirty_campaigns.clear()

	for scene: SceneData in _dirty_scenes:
		var campaign: CampaignData = _dirty_scenes[scene]
		var data := scene.to_dict()
		data["schema"] = SCHEMA_VERSION
		JsonIO.write_atomic(_scenes_dir(campaign).path_join(scene.id + ".json"), data)
	_dirty_scenes.clear()

	if _dirty_settings:
		_dirty_settings = false
		JsonIO.write_atomic(root_dir.path_join("settings.json"), {
			"schema": SCHEMA_VERSION,
			"active_campaign": active_campaign.id if active_campaign else "",
			"active_session": active_session.id if active_session else "",
			"values": _settings,
		})


# --- Laden ---------------------------------------------------------------------------------------

func _load_maps() -> void:
	for dir_name in DirAccess.get_directories_at(_maps_dir()):
		var data := JsonIO.read(_maps_dir().path_join(dir_name).path_join("map.json"))
		if data.is_empty():
			continue
		var map := MapEntry.from_dict(data)
		maps[map.id] = map


func _load_campaigns() -> void:
	for dir_name in DirAccess.get_directories_at(_campaigns_dir()):
		var dir := _campaigns_dir().path_join(dir_name)
		var data := JsonIO.read(dir.path_join("campaign.json"))
		if data.is_empty():
			continue
		var campaign := CampaignData.from_dict(data)
		var scenes_dir := dir.path_join("scenes")
		for file_name in DirAccess.get_files_at(scenes_dir):
			if file_name.get_extension() != "json":
				continue
			var scene_dict := JsonIO.read(scenes_dir.path_join(file_name))
			if not scene_dict.is_empty():
				var scene := SceneData.from_dict(scene_dict)
				campaign.scenes[scene.id] = scene
		campaigns.append(campaign)
	campaigns.sort_custom(func(a: CampaignData, b: CampaignData) -> bool:
		return a.name.naturalnocasecmp_to(b.name) < 0)


func _restore_active() -> void:
	var settings := JsonIO.read(root_dir.path_join("settings.json"))
	if settings.get("values") is Dictionary:
		_settings = settings["values"]
	for campaign in campaigns:
		if campaign.id == settings.get("active_campaign", ""):
			active_campaign = campaign
			active_session = campaign.find_session(settings.get("active_session", ""))
	if active_campaign == null and not campaigns.is_empty():
		active_campaign = campaigns[0]
	if active_campaign and active_session == null and not active_campaign.sessions.is_empty():
		active_session = active_campaign.sessions[0]


# --- Pfade ---------------------------------------------------------------------------------------

func _maps_dir() -> String:
	return root_dir.path_join("maps")


func _map_dir(map_id: String) -> String:
	return _maps_dir().path_join(map_id)


func _campaigns_dir() -> String:
	return root_dir.path_join("campaigns")


func _campaign_dir(campaign: CampaignData) -> String:
	return _campaigns_dir().path_join(campaign.id)


func _scenes_dir(campaign: CampaignData) -> String:
	return _campaign_dir(campaign).path_join("scenes")


func _remove_scene_files(campaign: CampaignData, scene_id: String) -> void:
	var scene: SceneData = campaign.scenes.get(scene_id)
	if scene == null:
		return
	campaign.scenes.erase(scene_id)
	_dirty_scenes.erase(scene)
	_trash(_scenes_dir(campaign).path_join(scene_id + ".json"))
	_trash(fog_path(campaign, scene))


func _trash(path: String) -> void:
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		OS.move_to_trash(path)


# --- Leere Karten ---------------------------------------------------------------------------------

## Legt eine leere Karte an (einfarbiger Grund), auf der sich eine Szene von Grund auf bauen lässt.
func create_blank_map(map_name: String, cells: Vector2i, color: Color) -> MapEntry:
	var map := MapEntry.new()
	map.kind = MapEntry.KIND_BLANK
	map.name = map_name
	map.cell_px = 70.0
	map.size = Vector2(cells) * map.cell_px
	map.params = {"color": color.to_html()}
	add_map(map)
	return map


# --- Sammlungen -----------------------------------------------------------------------------------

func _open_store(folder: String, with_folder := false) -> Store:
	var store := Store.new(root_dir.path_join(folder), with_folder)
	store.on_dirty = func() -> void: _save_timer.start()
	return store


## Kreatur aus dem SRD oder aus den eigenen (leeres Dictionary, wenn unbekannt).
func creature(id: String) -> Dictionary:
	if creatures.has(id):
		return creatures.get_item(id)
	return _srd_index.get(id, {})


var _srd_index: Dictionary = {}


## Alles Durchsuchbare einer Kreatur als ein klein geschriebener Text.
static func creature_search_text(c: Dictionary) -> String:
	var parts: Array[String] = [c.get("name", ""), c.get("type", ""), c.get("size", ""), c.get("alignment", ""),
			c.get("languages", ""), c.get("senses", ""), c.get("role", ""), c.get("notes", "")]
	for key: String in ["traits", "actions", "reactions", "legendary"]:
		for block: Dictionary in c.get(key, []):
			parts.append(block.get("name", ""))
			parts.append(block.get("desc", ""))
	return " ".join(parts).to_lower()


## Regelwerk-Ausgaben, die mitgeliefert werden: ID -> Anzeigename.
const EDITIONS := {"2024": "D&D 2024 (SRD 5.2)", "2014": "D&D 2014 (SRD 5.1)"}


## Die in den Einstellungen gewählte Ausgabe des Regelwerks.
func rules_edition() -> String:
	var edition := String(get_setting("rules_edition", "2024"))
	return edition if EDITIONS.has(edition) else "2024"


## Wechselt das Regelwerk und lädt Bestiarium und Kompendium neu (`srd_loaded` feuert danach).
func set_rules_edition(edition: String) -> void:
	if not EDITIONS.has(edition) or edition == rules_edition():
		return
	set_setting("rules_edition", edition)
	run_async(_load_srd_task)


func _load_srd_task() -> void:
	var edition := rules_edition()
	var loaded_entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(SRD_DIR.path_join(edition).path_join("compendium.json")))
	if not loaded_entries is Array:
		loaded_entries = []
	# Suchtext einmal im Hintergrund vorbereiten (Schlüssel "_s", klein geschrieben).
	for entry: Dictionary in loaded_entries:
		entry["_s"] = ("%s %s %s" % [entry.get("title", ""), entry.get("sub", ""), entry.get("text", "")]).to_lower()
	# Kreaturen beider Ausgaben laden: Figuren in alten Szenen verweisen weiter auf ihre Vorlage.
	# Aufgelistet wird nur die gewählte Ausgabe.
	var listed: Array = []
	var index := {}
	for id: String in EDITIONS:
		var loaded: Variant = JSON.parse_string(FileAccess.get_file_as_string(SRD_DIR.path_join(id).path_join("creatures.json")))
		if not loaded is Array:
			continue
		for entry: Dictionary in loaded:
			index[entry["id"]] = entry
			if id == edition:
				entry["_s"] = creature_search_text(entry)
				listed.append(entry)
	_srd_done.call_deferred(listed, loaded_entries, index)


func _srd_done(loaded_creatures: Array, loaded_entries: Array, index: Dictionary) -> void:
	srd_creatures = loaded_creatures
	srd_entries = loaded_entries
	_srd_index = index
	srd_ready = true
	srd_loaded.emit()


# --- Assets ---------------------------------------------------------------------------------------

func asset_extensions() -> PackedStringArray:
	var list := IMAGE_EXTENSIONS + AUDIO_EXTENSIONS
	if video_supported():
		list += VIDEO_EXTENSIONS
	return list


func asset_filter() -> String:
	var patterns: Array[String] = []
	for extension in asset_extensions():
		patterns.append("*." + extension)
	return ", ".join(patterns) + " ; Assets (Bilder, Videos, Klänge)"


func is_asset_file(path: String) -> bool:
	return path.get_extension().to_lower() in asset_extensions()


## Vorgabewerte eines Assets; `import_asset` und der Asset-Editor bauen darauf auf.
static func new_asset(kind: String, asset_name: String) -> Dictionary:
	return {
		"id": "", "name": asset_name, "kind": kind, "file": "", "w": 0, "h": 0,
		"category": {"sound": "Klang", "composite": "Baugruppe"}.get(kind, "Objekt"),
		"tags": [], "width_cells": 1.0,
		"light": {"on": false, "radius_cells": 4.0, "color": "#ffd28c", "flicker": 0.3},
		"sound": {"asset_id": "", "radius_cells": 6.0, "volume": 0.8, "loop": true},
		"parts": [],
	}


func asset_file(asset: Dictionary) -> String:
	return assets.item_dir(asset.get("id", "")).path_join(asset.get("file", ""))


## Kopiert eine Bild-, Video- oder Klangdatei in die Asset-Bibliothek.
## `on_done` bekommt das neue Asset (oder ein leeres Dictionary).
func import_asset(source_path: String, on_done: Callable) -> void:
	var extension := source_path.get_extension().to_lower()
	var kind := "image"
	if extension in AUDIO_EXTENSIONS:
		kind = "sound"
	elif extension in VIDEO_EXTENSIONS:
		kind = "video"
		if not video_supported():
			on_done.call({})
			return
	var asset := new_asset(kind, source_path.get_file().get_basename())
	asset["id"] = new_id()
	asset["file"] = source_path.get_file()
	run_async(_import_asset_task.bind(asset, source_path, assets.item_dir(asset["id"]), on_done))


func _import_asset_task(asset: Dictionary, source_path: String, dir: String, on_done: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var ok := DirAccess.copy_absolute(source_path, dir.path_join(asset["file"])) == OK
	if ok and asset["kind"] == "image":
		var image := Image.load_from_file(source_path)
		ok = image != null and not image.is_empty()
		if ok:
			asset["w"] = image.get_width()
			asset["h"] = image.get_height()
			image.generate_mipmaps()
			_make_thumbnail(image).save_png(dir.path_join("thumb.png"))
	_import_asset_done.call_deferred(asset, ok, on_done)


func _import_asset_done(asset: Dictionary, ok: bool, on_done: Callable) -> void:
	if ok and asset["kind"] == "video":
		var resolution: Vector2i = make_video_stream(asset_file(asset)).call("get_resolution")
		asset["w"] = resolution.x
		asset["h"] = resolution.y
		ok = resolution.x > 0
	if not ok:
		_trash(assets.item_dir(asset["id"]))
		push_warning("Asset konnte nicht importiert werden: " + String(asset["file"]))
		if on_done.is_valid():
			on_done.call({})
		return
	assets.add(asset)
	if on_done.is_valid():
		on_done.call(asset)


## Lädt die Textur eines Bild-Assets im Hintergrund (Cache wie bei Karten).
func load_asset_texture(asset: Dictionary, on_loaded: Callable) -> void:
	var key := "asset:" + String(asset.get("id", ""))
	var cached: WeakRef = _textures.get(key)
	if cached and cached.get_ref():
		on_loaded.call(cached.get_ref())
		return
	run_async(_load_texture_task.bind(key, asset_file(asset), on_loaded))


## Vorschaubild eines Assets (Bilder und Videos); andere Arten liefern nichts.
func load_asset_thumbnail(asset: Dictionary, on_loaded: Callable) -> void:
	var id: String = asset.get("id", "")
	var key := "asset:" + id
	if _thumbnails.has(key):
		on_loaded.call(_thumbnails[key])
		return
	var thumb_path := assets.item_dir(id).path_join("thumb.png")
	if asset.get("kind") == "video" and not FileAccess.file_exists(thumb_path):
		var frame := await grab_video_frame(asset_file(asset))
		if frame == null:
			return
		frame.generate_mipmaps()
		_make_thumbnail(frame).save_png(thumb_path)
	if not FileAccess.file_exists(thumb_path):
		return
	var image := Image.load_from_file(thumb_path)
	if image == null or image.is_empty():
		return
	_thumbnails[key] = ImageTexture.create_from_image(image)
	on_loaded.call(_thumbnails[key])


## Lädt den Klang eines Klang-Assets (oder null). Bereits geladene Klänge kommen aus dem Cache.
func load_audio(asset: Dictionary) -> AudioStream:
	var key := "audio:" + String(asset.get("id", ""))
	var cached: WeakRef = _textures.get(key)
	if cached and cached.get_ref():
		return cached.get_ref()
	var path := asset_file(asset)
	var stream: AudioStream = null
	match path.get_extension().to_lower():
		"ogg":
			stream = AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			stream = AudioStreamMP3.load_from_file(path)
		"wav":
			stream = AudioStreamWAV.load_from_file(path)
	if stream:
		_textures[key] = weakref(stream)
	return stream
