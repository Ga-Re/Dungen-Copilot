class_name MapScene
extends Node2D
## Laufzeit-Darstellung einer Szene: Karte, Raster, Objekte, Wände, Türen, Figuren, Licht, Sicht,
## Nebel, Wetter und Klang – aufgebaut aus SceneData.
##
## Jede Szene lebt in einem eigenen (nicht rendernden) SubViewport und damit in einer eigenen
## World2D. DM-Ansicht und Spieler-Fenster hängen sich nur an diese World2D – die Szene existiert
## also genau einmal und wird von beliebig vielen Ansichten mit eigener Kamera gerendert.
## Änderungen schreibt sie direkt in ihre SceneData zurück und meldet sie der Library.

## Inhalt der Szene hat sich geändert (Panels aktualisieren sich).
signal changed
## Figuren und Objekte wurden neu aufgebaut (z. B. nach Rückgängig) – alte Auswahl ist ungültig.
signal rebuilt

## Sichtbarkeits-Layer: Was welcher Viewport rendert, entscheidet dessen canvas_cull_mask.
const LAYER_SHARED := 1
const LAYER_DM := 2
const LAYER_PLAYERS := 4

const WALL_COLOR := Color(1.0, 0.55, 0.15, 0.95)
const CLIFF_COLOR := Color(0.35, 0.85, 1.0, 0.95)
const DOOR_COLOR := Color(0.75, 0.5, 0.25)
const DOOR_OPEN_COLOR := Color(0.45, 0.85, 0.45)
const MAX_UNDO := 60
const WEATHER_KINDS := {"": 0, "rain": 1, "snow": 2, "embers": 3, "mist": 4}
const SIZE_CELLS := {"Tiny": 0.5, "Small": 1.0, "Medium": 1.0, "Large": 2.0, "Huge": 3.0, "Gargantuan": 4.0}

var campaign: CampaignData
var data: SceneData
var cell_px := 70.0
var map_size := Vector2(2800, 2100)

var backdrop: MapBackdrop
var fog: FogLayer
var vision: VisionLayer
var tokens: Node2D
var objects_below: Node2D
var objects_above: Node2D

## Klänge der Szene sind nur zu hören, solange sie auf dem TV läuft.
var audible := false:
	set(value):
		audible = value
		_audio_timer = 0.0
		if not value:
			_silence()

var _grid_offset := Vector2.ZERO
var _barriers: _BarrierDrawer
var _token_material: ShaderMaterial
var _light_materials: Array[ShaderMaterial] = []
var _weather: ColorRect
var _weather_material: ShaderMaterial
var _vision_frames := 2
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _players: Dictionary = {}  # Schlüssel der Klangquelle -> AudioStreamPlayer
var _audio_timer := 0.0
var _active := false


func build(p_campaign: CampaignData, p_data: SceneData) -> void:
	campaign = p_campaign
	data = p_data

	backdrop = MapBackdrop.new()
	backdrop.grid_visible = data.grid_visible
	backdrop.build(Library.get_map(data.map_id))
	add_child(backdrop)
	map_size = backdrop.map_size
	if backdrop.map:
		cell_px = backdrop.map.cell_px
		_grid_offset = backdrop.map.grid_offset

	vision = VisionLayer.new()
	vision.setup(map_size)
	add_child(vision)

	_token_material = ShaderMaterial.new()
	_token_material.shader = preload("res://src/shaders/token_vision.gdshader")
	_token_material.set_shader_parameter("vision", vision.texture)
	_token_material.set_shader_parameter("map_size", map_size)

	objects_below = Node2D.new()
	add_child(objects_below)

	# Licht und Dunkelheit: der DM sieht dunkle Szenen aufgehellt, die Spieler in voller Dunkelheit.
	# Liegt unter den Figuren, damit die Gruppe ihre eigenen Figuren auch im Dunkeln findet;
	# Dunkelsicht hellt für die Spieler auf, was die Sichtmaske freigibt.
	for target: Array in [[LAYER_DM, 0.5, 0.0], [LAYER_PLAYERS, 0.1, 0.55]]:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://src/shaders/darkness.gdshader")
		mat.set_shader_parameter("illumination", vision.illumination)
		mat.set_shader_parameter("ambient", target[1])
		mat.set_shader_parameter("vision", vision.texture)
		mat.set_shader_parameter("vision_boost", target[2])
		var rect := ColorRect.new()
		rect.size = map_size
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.material = mat
		rect.visibility_layer = target[0]
		add_child(rect)
		_light_materials.append(mat)

	_barriers = _BarrierDrawer.new()
	_barriers.scene = self
	_barriers.visibility_layer = LAYER_DM
	add_child(_barriers)

	tokens = Node2D.new()
	add_child(tokens)
	objects_above = Node2D.new()
	add_child(objects_above)

	fog = FogLayer.new()
	fog.setup(map_size, Library.fog_path(campaign, data))
	fog.set_vision(vision)
	add_child(fog)

	_weather_material = ShaderMaterial.new()
	_weather_material.shader = preload("res://src/shaders/weather.gdshader")
	_weather_material.set_shader_parameter("world_size", map_size)
	_weather = ColorRect.new()
	_weather.size = map_size
	_weather.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather.material = _weather_material
	add_child(_weather)

	_rebuild_content()


func _process(delta: float) -> void:
	if _vision_frames > 0:
		_vision_frames -= 1
		_update_vision()
	if audible:
		_audio_timer -= delta
		if _audio_timer <= 0.0:
			_audio_timer = 0.15
			_update_audio()


## Nur aktive Szenen (Vorschau oder live) spielen ihre animierte Karte und ihre Videos ab.
func set_active(on: bool) -> void:
	_active = on
	backdrop.active = on
	for object in all_objects():
		object.visual.set_active(on)


# --- Rückgängig -----------------------------------------------------------------------------

## Vor jeder Änderung am Inhalt aufrufen: merkt sich den Stand für „Rückgängig".
func checkpoint() -> void:
	_undo.append(data.to_dict())
	if _undo.size() > MAX_UNDO:
		_undo.remove_at(0)
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(data.to_dict())
	_restore(_undo.pop_back())


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(data.to_dict())
	_restore(_redo.pop_back())


func _restore(snapshot: Dictionary) -> void:
	var scene_name := data.name
	data.apply_dict(snapshot)
	data.name = scene_name
	backdrop.grid_visible = data.grid_visible
	_rebuild_content()
	touch()
	rebuilt.emit()


## Meldet eine Änderung: speichern, Panels aktualisieren.
func touch() -> void:
	Library.touch_scene(campaign, data)
	changed.emit()


func _rebuild_content() -> void:
	for group: Node2D in [tokens, objects_below, objects_above]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	for placed in data.objects:
		_spawn_object(placed)
	for token_data in data.tokens:
		_spawn(token_data)
	_rebuild_walls()
	_apply_vision_mode()
	_apply_weather()
	refresh_turn_marker()


# --- Figuren --------------------------------------------------------------------------------

func add_token(token_data: TokenData) -> Token:
	checkpoint()
	data.tokens.append(token_data)
	var token := _spawn(token_data)
	_vision_dirty()
	touch()
	return token


## Legt eine Figur aus einem Bestiariums-Eintrag an (eigene TP, durchnummerierter Name).
func add_creature_token(creature: Dictionary, world_pos: Vector2) -> Token:
	var token := TokenData.new()
	token.id = Library.new_id()
	token.name = _numbered(creature.get("name", "Kreatur"))
	token.color = DemoContent.FOE_COLOR
	token.ref_kind = "creature"
	token.ref_id = creature.get("id", "")
	token.size_cells = SIZE_CELLS.get(creature.get("size", "Medium"), 1.0)
	token.hp_max = int(creature.get("hp", 0))
	token.hp = token.hp_max
	token.ac = int(creature.get("ac", 0))
	token.initiative_bonus = Rules.modifier(int(creature.get("dex", 10)))
	token.darkvision_cells = float(creature.get("darkvision", 0))
	token.image = creature.get("image", "")
	token.position = snap(world_pos)
	return add_token(token)


## Legt die Figur eines Spielercharakters an (oder liefert die vorhandene).
func add_character_token(character: Dictionary, world_pos: Vector2) -> Token:
	for token: Token in tokens.get_children():
		if token.data.ref_kind == "character" and token.data.ref_id == character.get("id", ""):
			return token
	var token_data := TokenData.new()
	token_data.id = Library.new_id()
	token_data.name = character.get("name", "Charakter")
	token_data.is_pc = true
	token_data.color = Color.from_string(character.get("color", ""), DemoContent.PC_COLORS[data.tokens.size() % DemoContent.PC_COLORS.size()])
	token_data.ref_kind = "character"
	token_data.ref_id = character.get("id", "")
	token_data.hp_max = int(character.get("hp_max", 0))
	token_data.hp = int(character.get("hp", token_data.hp_max))
	token_data.ac = int(character.get("ac", 0))
	token_data.initiative_bonus = Rules.modifier(int(character.get("dex", 10))) + int(character.get("initiative_misc", 0))
	token_data.darkvision_cells = float(character.get("darkvision", 0)) / 5.0
	token_data.image = character.get("image", "")
	token_data.position = snap(world_pos)
	return add_token(token_data)


func _numbered(base: String) -> String:
	var taken := {}
	for token in data.tokens:
		taken[token.name] = true
	if not taken.has(base):
		return base
	var n := 2
	while taken.has("%s %d" % [base, n]):
		n += 1
	return "%s %d" % [base, n]


func remove_token(token: Token) -> void:
	checkpoint()
	data.tokens.erase(token.data)
	var order: Array = data.initiative.get("order", [])
	for i in range(order.size() - 1, -1, -1):
		if order[i].get("token", "") == token.data.id:
			order.remove_at(i)
	tokens.remove_child(token)
	token.queue_free()
	_vision_dirty()
	touch()


func token_at(world_pos: Vector2) -> Token:
	for i in range(tokens.get_child_count() - 1, -1, -1):
		var token: Token = tokens.get_child(i)
		if token.position.distance_to(world_pos) <= token.radius:
			return token
	return null


func token_by_id(token_id: String) -> Token:
	for token: Token in tokens.get_children():
		if token.data.id == token_id:
			return token
	return null


## Übernimmt die Position in die Daten und lässt die Sicht neu berechnen.
func notify_token_moved(token: Token) -> void:
	token.data.position = token.position
	Library.touch_scene(campaign, data)
	if token.data.is_pc or token.data.light_cells > 0.0:
		_vision_dirty()


## Nach Änderungen an den Werten einer Figur (Eigenschaften-Panel, Initiative).
func token_changed(token: Token) -> void:
	token.refresh()
	_vision_dirty()
	touch()


## Markiert die Figur, die gerade am Zug ist.
func refresh_turn_marker() -> void:
	var order: Array = data.initiative.get("order", [])
	var turn := int(data.initiative.get("turn", -1))
	var active_id: String = order[turn].get("token", "") if turn >= 0 and turn < order.size() else ""
	for token: Token in tokens.get_children():
		token.active_turn = token.data.id == active_id


# --- Objekte --------------------------------------------------------------------------------

func add_object(asset: Dictionary, world_pos: Vector2) -> PlacedObject:
	checkpoint()
	var placed := SceneData.Placed.new()
	placed.id = Library.new_id()
	placed.asset_id = asset.get("id", "")
	placed.width_cells = asset.get("width_cells", 1.0)
	placed.position = world_pos
	data.objects.append(placed)
	var object := _spawn_object(placed)
	_vision_dirty()
	touch()
	return object


func remove_object(object: PlacedObject) -> void:
	checkpoint()
	data.objects.erase(object.data)
	object.get_parent().remove_child(object)
	object.queue_free()
	_vision_dirty()
	touch()


func all_objects() -> Array[PlacedObject]:
	var list: Array[PlacedObject] = []
	for group: Node2D in [objects_below, objects_above]:
		for child in group.get_children():
			list.append(child)
	return list


func object_at(world_pos: Vector2) -> PlacedObject:
	var list := all_objects()
	for i in range(list.size() - 1, -1, -1):
		if list[i].contains(world_pos):
			return list[i]
	return null


## Nach Änderungen an Lage, Größe oder Ebene eines Objekts.
func object_changed(object: PlacedObject, save := true) -> void:
	var wanted := objects_above if object.data.above_tokens else objects_below
	if object.get_parent() != wanted:
		object.reparent(wanted, false)
	object.refresh()
	_vision_dirty()
	if save:
		touch()


func _spawn_object(placed: SceneData.Placed) -> PlacedObject:
	var object := PlacedObject.new()
	object.setup(placed, cell_px)
	(objects_above if placed.above_tokens else objects_below).add_child(object)
	object.visual.set_active(_active)
	return object


# --- Raster ---------------------------------------------------------------------------------

## Übernimmt ein in der Kartenbibliothek geändertes Raster, ohne die Szene neu aufzubauen.
func refresh_map() -> void:
	if backdrop.map == null:
		return
	cell_px = backdrop.map.cell_px
	_grid_offset = backdrop.map.grid_offset
	backdrop.apply_grid()
	_rebuild_content()
	rebuilt.emit()


func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * cell_px + _grid_offset


## Rastet auf die Mitte des Feldes ein (für Figuren).
func snap(world_pos: Vector2) -> Vector2:
	return cell_center(Vector2i(((world_pos - _grid_offset) / cell_px).floor()))


## Rastet auf Ecken und Kantenmitten der Felder ein (für Wände, Türen und Objekte).
func snap_to_lines(world_pos: Vector2) -> Vector2:
	var half := cell_px * 0.5
	return ((world_pos - _grid_offset) / half).round() * half + _grid_offset


func set_grid_visible(on: bool) -> void:
	backdrop.grid_visible = on
	data.grid_visible = on
	touch()


# --- Wände, Klippen, Türen ----------------------------------------------------------------------

func add_wall(points: PackedVector2Array) -> void:
	if points.size() < 2:
		return
	checkpoint()
	data.walls.append(points)
	_walls_changed()


func add_cliff(points: PackedVector2Array, height_cells: float) -> void:
	if points.size() < 2:
		return
	checkpoint()
	var cliff := SceneData.Cliff.new()
	cliff.points = points
	cliff.height_cells = height_cells
	data.cliffs.append(cliff)
	_walls_changed()


func add_door(a: Vector2, b: Vector2) -> void:
	if a.distance_to(b) < 1.0:
		return
	checkpoint()
	var door := SceneData.Door.new()
	door.a = a
	door.b = b
	data.doors.append(door)
	_walls_changed()


func door_at(world_pos: Vector2, tolerance: float) -> SceneData.Door:
	var best: SceneData.Door = null
	var best_distance := tolerance
	for door in data.doors:
		var distance := Geometry2D.get_closest_point_to_segment(world_pos, door.a, door.b).distance_to(world_pos)
		if distance <= best_distance:
			best_distance = distance
			best = door
	return best


## Öffnet oder schließt die Tür bei `world_pos`. Liefert false, wenn dort keine ist.
func toggle_door_at(world_pos: Vector2, tolerance: float) -> bool:
	var door := door_at(world_pos, tolerance)
	if door == null:
		return false
	checkpoint()
	door.open = not door.open
	_walls_changed()
	return true


## Dreht die Klippe bei `world_pos` um (oben und unten tauschen). Liefert false, wenn dort keine ist.
func flip_cliff_at(world_pos: Vector2, tolerance: float) -> bool:
	var best := -1
	var best_distance := tolerance
	for i in data.cliffs.size():
		var distance := _distance_to_polyline(world_pos, data.cliffs[i].points)
		if distance <= best_distance:
			best_distance = distance
			best = i
	if best < 0:
		return false
	checkpoint()
	data.cliffs[best].points.reverse()
	_walls_changed()
	return true


## Entfernt die Wand, Klippe oder Tür, die `world_pos` am nächsten liegt (innerhalb von `tolerance`).
func remove_barrier_at(world_pos: Vector2, tolerance: float) -> bool:
	var best := -1
	var best_kind := ""
	var best_distance := tolerance
	for i in data.walls.size():
		var distance := _distance_to_polyline(world_pos, data.walls[i])
		if distance <= best_distance:
			best_distance = distance
			best = i
			best_kind = "wall"
	for i in data.cliffs.size():
		var distance := _distance_to_polyline(world_pos, data.cliffs[i].points)
		if distance <= best_distance:
			best_distance = distance
			best = i
			best_kind = "cliff"
	for i in data.doors.size():
		var door := data.doors[i]
		var distance := Geometry2D.get_closest_point_to_segment(world_pos, door.a, door.b).distance_to(world_pos)
		if distance <= best_distance:
			best_distance = distance
			best = i
			best_kind = "door"
	if best < 0:
		return false
	checkpoint()
	match best_kind:
		"wall":
			data.walls.remove_at(best)
		"cliff":
			data.cliffs.remove_at(best)
		"door":
			data.doors.remove_at(best)
	_walls_changed()
	return true


static func _distance_to_polyline(point: Vector2, points: PackedVector2Array) -> float:
	var best := INF
	for i in points.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1])
		best = minf(best, closest.distance_to(point))
	return best


# --- Sicht, Licht, Wetter -------------------------------------------------------------------------

## Schaltet die dynamische Sicht (Sichtlinien, Erinnerung, Ausblenden ungesehener Figuren).
func set_auto_reveal(on: bool) -> void:
	data.auto_reveal = on
	_apply_vision_mode()
	touch()


func set_vision_cells(cells: float) -> void:
	data.vision_cells = cells
	_vision_dirty()
	touch()


func set_darkness(on: bool) -> void:
	data.darkness = on
	_apply_vision_mode()
	touch()


func set_weather(kind: String, strength: float) -> void:
	data.weather = kind
	data.weather_strength = strength
	_apply_weather()
	touch()


## Verhüllt alles; was die Gruppe gerade sieht, wird sofort wieder aufgedeckt.
func reset_fog() -> void:
	fog.fill(false)
	_vision_dirty()


func ping(world_pos: Vector2) -> void:
	var p := _Ping.new()
	p.position = world_pos
	p.size = cell_px
	add_child(p)


func _vision_dirty() -> void:
	# Zwei Bilder: Die Sichtmaske liest das Lichtbild, das im selben Bild erst entsteht.
	_vision_frames = 2


func _update_vision() -> void:
	var viewers: Array = []
	var lights: Array = []
	for token: Token in tokens.get_children():
		if token.is_queued_for_deletion() or token.data.dm_only:
			continue
		var d := token.data
		if d.is_pc:
			var radius := (d.vision_cells if d.vision_cells > 0.0 else data.vision_cells) * cell_px
			viewers.append({"pos": token.position, "radius": radius, "dark_radius": d.darkvision_cells * cell_px})
		if d.light_cells > 0.0:
			lights.append({"pos": token.position, "radius": d.light_cells * cell_px, "color": d.light_color, "flicker": 0.25})
	for object in all_objects():
		lights.append_array(object.light_sources())
	vision.set_lights(lights)
	vision.set_viewers(viewers)
	fog.accumulate()


func _walls_changed() -> void:
	_rebuild_walls()
	touch()


func _rebuild_walls() -> void:
	var blockers: Array[PackedVector2Array] = data.walls.duplicate()
	for door in data.doors:
		if not door.open:
			blockers.append(PackedVector2Array([door.a, door.b]))
	vision.set_walls(blockers)
	vision.set_cliffs(data.cliffs)
	_barriers.queue_redraw()
	_vision_dirty()


func _apply_vision_mode() -> void:
	_token_material.set_shader_parameter("enabled", data.auto_reveal)
	fog.set_vision_enabled(data.auto_reveal)
	vision.set_dark(data.darkness)
	for mat in _light_materials:
		mat.set_shader_parameter("dark", data.darkness)
	_vision_dirty()


func _apply_weather() -> void:
	var kind: int = WEATHER_KINDS.get(data.weather, 0)
	_weather.visible = kind != 0
	_weather_material.set_shader_parameter("kind", kind)
	_weather_material.set_shader_parameter("strength", data.weather_strength)
	_weather_material.set_shader_parameter("cell_px", cell_px)


func _spawn(token_data: TokenData) -> Token:
	var token := Token.new()
	token.setup(token_data, cell_px, _token_material)
	tokens.add_child(token)
	return token


# --- Klang ----------------------------------------------------------------------------------

## Lautstärke jeder Klangquelle nach dem Abstand zur nächsten Spielerfigur.
func _update_audio() -> void:
	var listeners := PackedVector2Array()
	for token: Token in tokens.get_children():
		if token.data.is_pc and not token.data.dm_only:
			listeners.append(token.position)
	var master := float(Library.get_setting("sound_volume", 1.0))
	var wanted := {}
	for object in all_objects():
		for source: Dictionary in object.sound_sources():
			var radius := float(source["radius_cells"]) * cell_px
			var gain := 1.0
			if radius > 0.0:
				var nearest := INF
				for listener in listeners:
					nearest = minf(nearest, listener.distance_to(source["pos"]))
				# Voll bis zum halben Radius, dann weich aus bis zum Rand.
				gain = 1.0 - smoothstep(radius * 0.5, radius, nearest)
			wanted[source["key"]] = [source, gain * float(source["volume"]) * master]
	for key: String in _players.keys():
		if not wanted.has(key):
			_players[key].queue_free()
			_players.erase(key)
	for key: String in wanted:
		var source: Dictionary = wanted[key][0]
		var gain: float = wanted[key][1]
		var player: AudioStreamPlayer = _players.get(key)
		if player == null:
			var stream := Library.load_audio(source["asset"])
			if stream == null:
				continue
			if source.get("loop", true):
				stream.set("loop", true)
				if stream is AudioStreamWAV:
					stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			player = AudioStreamPlayer.new()
			player.stream = stream
			add_child(player)
			_players[key] = player
		player.volume_db = linear_to_db(maxf(gain, 0.0001))
		if gain > 0.002 and not player.playing:
			player.play()
		elif gain <= 0.002 and player.playing and source.get("loop", true):
			player.stop()


func _silence() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.queue_free()
	_players.clear()


## Zeichnet Wände, Klippen und Türen für den DM.
class _BarrierDrawer extends Node2D:
	var scene: MapScene

	func _draw() -> void:
		var width := maxf(3.0, scene.cell_px * 0.07)
		for wall in scene.data.walls:
			draw_polyline(wall, MapScene.WALL_COLOR, width, true)
			for point in wall:
				draw_circle(point, width * 0.5, MapScene.WALL_COLOR)
		var tick := scene.cell_px * 0.28
		var spacing := scene.cell_px * 0.5
		for cliff in scene.data.cliffs:
			draw_polyline(cliff.points, MapScene.CLIFF_COLOR, width, true)
			for i in cliff.points.size() - 1:
				var a := cliff.points[i]
				var b := cliff.points[i + 1]
				var length := a.distance_to(b)
				if length < 1.0:
					continue
				var direction := (b - a) / length
				# Rechts der Zeichenrichtung (y zeigt nach unten) liegt bergab.
				var downhill := Vector2(-direction.y, direction.x)
				var count := maxi(1, int(length / spacing))
				for j in count:
					var base := a + direction * (length * (j + 0.5) / count)
					draw_line(base, base + downhill * tick, MapScene.CLIFF_COLOR, width * 0.6, true)
		for door in scene.data.doors:
			if door.open:
				# Offene Tür: aufgeschwenkt um den ersten Punkt, die Öffnung gestrichelt.
				draw_dashed_line(door.a, door.b, MapScene.DOOR_OPEN_COLOR, width * 0.6, width * 2.0)
				var swung := door.a + (door.b - door.a).rotated(-PI * 0.4)
				draw_line(door.a, swung, MapScene.DOOR_OPEN_COLOR, width * 1.4, true)
			else:
				draw_line(door.a, door.b, MapScene.DOOR_COLOR, width * 2.2, true)
				draw_line(door.a, door.b, Color(0.2, 0.12, 0.05), width * 0.5, true)
			draw_circle(door.a, width, MapScene.DOOR_OPEN_COLOR if door.open else MapScene.DOOR_COLOR)
			draw_circle(door.b, width, MapScene.DOOR_OPEN_COLOR if door.open else MapScene.DOOR_COLOR)


class _Ping extends Node2D:
	const DURATION := 1.8
	var size := 70.0
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= DURATION:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		for i in 3:
			var phase := fposmod(_t * 1.4 - i * 0.33, 1.0)
			var fade := (1.0 - phase) * clampf((DURATION - _t) * 2.0, 0.0, 1.0)
			draw_arc(Vector2.ZERO, size * (0.3 + phase * 1.6), 0.0, TAU, 48,
					Color(1.0, 0.82, 0.25, fade), size * 0.08, true)
