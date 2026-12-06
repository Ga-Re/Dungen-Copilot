class_name MapScene
extends Node2D
## Laufzeit-Darstellung einer Szene: Karte, Raster, Wände, Figuren, Sicht und Nebel,
## aufgebaut aus SceneData.
##
## Jede Szene lebt in einem eigenen (nicht rendernden) SubViewport und damit in einer eigenen
## World2D. DM-Ansicht und Spieler-Fenster hängen sich nur an diese World2D – die Szene existiert
## also genau einmal und wird von beliebig vielen Ansichten mit eigener Kamera gerendert.
## Änderungen schreibt sie direkt in ihre SceneData zurück und meldet sie der Library.

## Sichtbarkeits-Layer: Was welcher Viewport rendert, entscheidet dessen canvas_cull_mask.
const LAYER_SHARED := 1
const LAYER_DM := 2
const LAYER_PLAYERS := 4

const WALL_COLOR := Color(1.0, 0.55, 0.15, 0.95)
const CLIFF_COLOR := Color(0.35, 0.85, 1.0, 0.95)

var campaign: CampaignData
var data: SceneData
var cell_px := 70.0
var map_size := Vector2(2800, 2100)

var backdrop: MapBackdrop
var fog: FogLayer
var vision: VisionLayer
var tokens: Node2D

var _grid_offset := Vector2.ZERO
var _walls: Node2D
var _cliffs: _CliffDrawer
var _token_material: ShaderMaterial
var _vision_dirty := true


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

	_walls = Node2D.new()
	_walls.visibility_layer = LAYER_DM
	add_child(_walls)

	_cliffs = _CliffDrawer.new()
	_cliffs.scene = self
	_cliffs.visibility_layer = LAYER_DM
	add_child(_cliffs)

	tokens = Node2D.new()
	add_child(tokens)

	fog = FogLayer.new()
	fog.setup(map_size, Library.fog_path(campaign, data))
	fog.set_vision(vision)
	add_child(fog)

	for token_data in data.tokens:
		_spawn(token_data)
	_rebuild_walls()
	_apply_vision_mode()


func _process(_delta: float) -> void:
	if not _vision_dirty:
		return
	_vision_dirty = false
	var viewers := PackedVector2Array()
	for token: Token in tokens.get_children():
		if token.data.is_pc and not token.data.dm_only and not token.is_queued_for_deletion():
			viewers.append(token.position)
	vision.set_viewers(viewers, data.vision_cells * cell_px)
	fog.accumulate()


## Nur aktive Szenen (Vorschau oder live) spielen ihre animierte Karte ab.
func set_active(on: bool) -> void:
	backdrop.active = on


# --- Figuren --------------------------------------------------------------------------------

func add_token(token_data: TokenData) -> Token:
	data.tokens.append(token_data)
	var token := _spawn(token_data)
	notify_token_moved(token)
	return token


func remove_token(token: Token) -> void:
	data.tokens.erase(token.data)
	token.queue_free()
	_vision_dirty = true
	Library.touch_scene(campaign, data)


func token_at(world_pos: Vector2) -> Token:
	for i in range(tokens.get_child_count() - 1, -1, -1):
		var token: Token = tokens.get_child(i)
		if token.position.distance_to(world_pos) <= token.radius:
			return token
	return null


## Übernimmt die Position in die Daten und lässt die Sicht neu berechnen.
func notify_token_moved(token: Token) -> void:
	token.data.position = token.position
	Library.touch_scene(campaign, data)
	if token.data.is_pc:
		_vision_dirty = true


# --- Raster ---------------------------------------------------------------------------------

## Übernimmt ein in der Kartenbibliothek geändertes Raster, ohne die Szene neu aufzubauen.
func refresh_map() -> void:
	if backdrop.map == null:
		return
	cell_px = backdrop.map.cell_px
	_grid_offset = backdrop.map.grid_offset
	backdrop.apply_grid()
	for token: Token in tokens.get_children():
		token.set_cell_px(cell_px)
	_rebuild_walls()
	_vision_dirty = true


func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * cell_px + _grid_offset


## Rastet auf die Mitte des Feldes ein (für Figuren).
func snap(world_pos: Vector2) -> Vector2:
	return cell_center(Vector2i(((world_pos - _grid_offset) / cell_px).floor()))


## Rastet auf Ecken und Kantenmitten der Felder ein (für Wände).
func snap_to_lines(world_pos: Vector2) -> Vector2:
	var half := cell_px * 0.5
	return ((world_pos - _grid_offset) / half).round() * half + _grid_offset


func set_grid_visible(on: bool) -> void:
	backdrop.grid_visible = on
	data.grid_visible = on
	Library.touch_scene(campaign, data)


# --- Wände und Sicht --------------------------------------------------------------------------

func add_wall(points: PackedVector2Array) -> void:
	if points.size() < 2:
		return
	data.walls.append(points)
	_walls_changed()


func add_cliff(points: PackedVector2Array, height_cells: float) -> void:
	if points.size() < 2:
		return
	var cliff := SceneData.Cliff.new()
	cliff.points = points
	cliff.height_cells = height_cells
	data.cliffs.append(cliff)
	_walls_changed()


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
	data.cliffs[best].points.reverse()
	_walls_changed()
	return true


## Entfernt die Wand oder Klippe, die `world_pos` am nächsten liegt (innerhalb von `tolerance`).
func remove_barrier_at(world_pos: Vector2, tolerance: float) -> bool:
	var best := -1
	var best_is_cliff := false
	var best_distance := tolerance
	for i in data.walls.size():
		var distance := _distance_to_polyline(world_pos, data.walls[i])
		if distance <= best_distance:
			best_distance = distance
			best = i
	for i in data.cliffs.size():
		var distance := _distance_to_polyline(world_pos, data.cliffs[i].points)
		if distance <= best_distance:
			best_distance = distance
			best = i
			best_is_cliff = true
	if best < 0:
		return false
	if best_is_cliff:
		data.cliffs.remove_at(best)
	else:
		data.walls.remove_at(best)
	_walls_changed()
	return true


static func _distance_to_polyline(point: Vector2, points: PackedVector2Array) -> float:
	var best := INF
	for i in points.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1])
		best = minf(best, closest.distance_to(point))
	return best


## Schaltet die dynamische Sicht (Sichtlinien, Erinnerung, Ausblenden ungesehener Figuren).
func set_auto_reveal(on: bool) -> void:
	data.auto_reveal = on
	Library.touch_scene(campaign, data)
	_apply_vision_mode()


func set_vision_cells(cells: float) -> void:
	data.vision_cells = cells
	Library.touch_scene(campaign, data)
	_vision_dirty = true


## Verhüllt alles; was die Gruppe gerade sieht, wird sofort wieder aufgedeckt.
func reset_fog() -> void:
	fog.fill(false)
	_vision_dirty = true


func ping(world_pos: Vector2) -> void:
	var p := _Ping.new()
	p.position = world_pos
	p.size = cell_px
	add_child(p)


func _walls_changed() -> void:
	Library.touch_scene(campaign, data)
	_rebuild_walls()


func _rebuild_walls() -> void:
	for child in _walls.get_children():
		child.queue_free()
	for wall in data.walls:
		var line := Line2D.new()
		line.points = wall
		line.width = maxf(3.0, cell_px * 0.07)
		line.default_color = WALL_COLOR
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		_walls.add_child(line)
	vision.set_walls(data.walls)
	vision.set_cliffs(data.cliffs)
	_cliffs.queue_redraw()
	_vision_dirty = true


func _apply_vision_mode() -> void:
	_token_material.set_shader_parameter("enabled", data.auto_reveal)
	fog.set_vision_enabled(data.auto_reveal)
	_vision_dirty = true


func _spawn(token_data: TokenData) -> Token:
	var token := Token.new()
	token.setup(token_data, cell_px, _token_material)
	tokens.add_child(token)
	return token


## Zeichnet die Klippen für den DM: die Kante und kurze Striche, die bergab zeigen.
class _CliffDrawer extends Node2D:
	var scene: MapScene

	func _draw() -> void:
		var width := maxf(3.0, scene.cell_px * 0.07)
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
