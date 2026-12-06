class_name MapScene
extends Node2D
## Laufzeit-Darstellung einer Szene: Karte, Raster, Figuren und Nebel, aufgebaut aus SceneData.
##
## Jede Szene lebt in einem eigenen (nicht rendernden) SubViewport und damit in einer eigenen
## World2D. DM-Ansicht und Spieler-Fenster hängen sich nur an diese World2D – die Szene existiert
## also genau einmal und wird von beliebig vielen Ansichten mit eigener Kamera gerendert.
## Änderungen schreibt sie direkt in ihre SceneData zurück und meldet sie der Library.

## Sichtbarkeits-Layer: Was welcher Viewport rendert, entscheidet dessen canvas_cull_mask.
const LAYER_SHARED := 1
const LAYER_DM := 2
const LAYER_PLAYERS := 4

const VISION_CELLS := 4.5

var campaign: CampaignData
var data: SceneData
var cell_px := 70.0
var map_size := Vector2(2800, 2100)

var fog: FogLayer
var tokens: Node2D
var backdrop: MapBackdrop
var _grid_offset := Vector2.ZERO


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

	tokens = Node2D.new()
	add_child(tokens)

	fog = FogLayer.new()
	fog.setup(map_size, Library.fog_path(campaign, data))
	add_child(fog)

	for token_data in data.tokens:
		_spawn(token_data)
	if not fog.restored:
		reveal_around_pcs()


## Nur aktive Szenen (Vorschau oder live) spielen ihre animierte Karte ab.
func set_active(on: bool) -> void:
	backdrop.active = on


func add_token(token_data: TokenData) -> Token:
	data.tokens.append(token_data)
	var token := _spawn(token_data)
	notify_token_moved(token)
	return token


func remove_token(token: Token) -> void:
	data.tokens.erase(token.data)
	token.queue_free()
	Library.touch_scene(campaign, data)


## Übernimmt ein in der Kartenbibliothek geändertes Raster, ohne die Szene neu aufzubauen.
func refresh_map() -> void:
	if backdrop.map == null:
		return
	cell_px = backdrop.map.cell_px
	_grid_offset = backdrop.map.grid_offset
	backdrop.apply_grid()
	for token: Token in tokens.get_children():
		token.set_cell_px(cell_px)


func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * cell_px + _grid_offset


func snap(world_pos: Vector2) -> Vector2:
	return cell_center(Vector2i(((world_pos - _grid_offset) / cell_px).floor()))


func token_at(world_pos: Vector2) -> Token:
	for i in range(tokens.get_child_count() - 1, -1, -1):
		var token: Token = tokens.get_child(i)
		if token.position.distance_to(world_pos) <= token.radius:
			return token
	return null


## Übernimmt die Position in die Daten. Spielerfiguren decken dabei den Nebel um sich herum auf.
func notify_token_moved(token: Token) -> void:
	token.data.position = token.position
	Library.touch_scene(campaign, data)
	_reveal_around(token)


func reveal_around_pcs() -> void:
	for token: Token in tokens.get_children():
		_reveal_around(token)


func ping(world_pos: Vector2) -> void:
	var p := _Ping.new()
	p.position = world_pos
	p.size = cell_px
	add_child(p)


func set_grid_visible(on: bool) -> void:
	backdrop.grid_visible = on
	data.grid_visible = on
	Library.touch_scene(campaign, data)


func set_auto_reveal(on: bool) -> void:
	data.auto_reveal = on
	Library.touch_scene(campaign, data)


func _spawn(token_data: TokenData) -> Token:
	var token := Token.new()
	token.setup(token_data, cell_px)
	tokens.add_child(token)
	return token


func _reveal_around(token: Token) -> void:
	if data.auto_reveal and token.data.is_pc and not token.data.dm_only:
		fog.reveal_circle(token.position, VISION_CELLS * cell_px)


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
