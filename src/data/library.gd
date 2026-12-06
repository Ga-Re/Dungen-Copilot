extends Node
## Zentrale Datenhaltung (Autoload „Library"): Kartenbibliothek, Kampagnen, Speichern und Laden.
##
## Ordnerstruktur unter `root_dir`:
##   settings.json
##   maps/<karten-id>/map.json + Kartendatei
##   campaigns/<kampagnen-id>/campaign.json            (Name, Sessions, Szenen-Reihenfolge)
##   campaigns/<kampagnen-id>/scenes/<szenen-id>.json  (Karte, Figuren, Einstellungen)
##   campaigns/<kampagnen-id>/scenes/<szenen-id>.fog.png
##
## Änderungen werden nur als „dirty" markiert und kurz darauf gesammelt geschrieben.
## Niemand muss manuell speichern.

signal maps_changed
## Struktur oder Namen von Kampagnen, Sessions oder Szenen haben sich geändert.
signal campaigns_changed
signal active_session_changed
## Die App wird beendet – letzte Gelegenheit, Laufzeitdaten (z. B. Nebel) zu sichern.
signal quitting

const SCHEMA_VERSION := 1
const SAVE_DELAY := 1.0
const IMAGE_EXTENSIONS: PackedStringArray = ["png", "jpg", "jpeg", "webp"]

var root_dir := ""
## Karten-ID -> MapEntry
var maps: Dictionary = {}
var campaigns: Array[CampaignData] = []
var active_campaign: CampaignData
var active_session: SessionData

var _textures: Dictionary = {}  # Karten-ID -> WeakRef(Texture2D)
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

	_load_maps()
	_load_campaigns()
	if campaigns.is_empty():
		DemoContent.seed(self)
	_restore_active()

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


## Kopiert eine Bilddatei in die Bibliothek. `on_done` bekommt den neuen MapEntry
## oder null, wenn die Datei nicht gelesen werden konnte.
func import_map(source_path: String, on_done: Callable) -> void:
	run_async(_import_map_task.bind(new_id(), source_path, on_done))


func _import_map_task(map_id: String, source_path: String, on_done: Callable) -> void:
	var image := Image.load_from_file(source_path)
	var ok := image != null and not image.is_empty()
	if ok:
		DirAccess.make_dir_recursive_absolute(_map_dir(map_id))
		var target := _map_dir(map_id).path_join(source_path.get_file())
		ok = DirAccess.copy_absolute(source_path, target) == OK
	if ok:
		image.generate_mipmaps()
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


func fog_path(campaign: CampaignData, scene: SceneData) -> String:
	return _scenes_dir(campaign).path_join(scene.id + ".fog.png")


# --- Speichern ---------------------------------------------------------------------------------

## Schreibt alle ausstehenden Änderungen sofort.
func flush() -> void:
	_save_timer.stop()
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
