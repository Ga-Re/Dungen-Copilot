class_name VisionLayer
extends Node
## Berechnet auf der GPU, was die Spielerfiguren gerade sehen und was beleuchtet ist.
##
## Zwei kleine Render-Targets:
##  - `illumination`: alle Lichtquellen der Szene als farbige 2D-Lichter mit Schattenwurf.
##  - `texture` (Sicht): pro Spielerfigur ein 2D-Licht mit Schatten; weiß = sichtbar. In dunklen
##    Szenen zählt nur, was beleuchtet ist oder in der Dunkelsicht der Figur liegt.
## Wände und geschlossene Türen sind Schattenwerfer, Klippen rechnet der Shader. Die CPU verschiebt
## nur Lichter.

const WORLD_PX_PER_TEXEL := 4.0
const MAX_MASK_SIZE := 2048.0
const LIGHT_TEXTURE_SIZE := 128
## Muss zu MAX_CLIFF_SEGMENTS im Shader vision_lit passen.
const MAX_CLIFF_SEGMENTS := 128
## Muss zu MAX_VIEWERS im Shader vision_lit passen.
const MAX_VIEWERS := 32
## Augenhöhe der Figuren in Feldern (1 Feld = 5 ft).
const EYE_HEIGHT_CELLS := 1.0

## Sichtmaske (weiß = sichtbar).
var texture: Texture2D
## Beleuchtung der Szene (Farbe und Stärke der Lichtquellen).
var illumination: Texture2D
var texel := Vector2.ONE

var _map_size := Vector2.ONE
var _mask_size := Vector2.ONE
var _viewport: SubViewport
var _light_viewport: SubViewport
var _roots: Array[Node2D] = []
var _occluders: Array[Node2D] = []
var _viewer_lights: Array[PointLight2D] = []
var _source_lights: Array[PointLight2D] = []
var _flicker: PackedFloat32Array = []
var _light_texture: Texture2D
var _lit_material: ShaderMaterial
var _dark := false
var _time := 0.0

static var _shared_light_texture: Texture2D
static var _shared_soft_texture: Texture2D


func setup(map_size: Vector2) -> void:
	_map_size = map_size
	var mask_size := map_size / WORLD_PX_PER_TEXEL
	var shrink := minf(1.0, MAX_MASK_SIZE / maxf(mask_size.x, mask_size.y))
	mask_size = (mask_size * shrink).ceil().max(Vector2(16, 16))
	_mask_size = mask_size
	texel = Vector2.ONE / mask_size

	_lit_material = ShaderMaterial.new()
	_lit_material.shader = preload("res://src/shaders/vision_lit.gdshader")
	_lit_material.set_shader_parameter("world_per_texel", map_size / mask_size)
	_lit_material.set_shader_parameter("mask_size", mask_size)
	var plain := CanvasItemMaterial.new()
	plain.light_mode = CanvasItemMaterial.LIGHT_MODE_LIGHT_ONLY

	_light_viewport = _make_viewport(plain)
	illumination = _light_viewport.get_texture()
	_viewport = _make_viewport(_lit_material)
	texture = _viewport.get_texture()
	_lit_material.set_shader_parameter("illumination", illumination)
	_light_texture = _get_light_texture()
	set_process(false)


func _make_viewport(lit_material: Material) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(_mask_size)
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)

	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = _mask_size
	viewport.add_child(black)

	# Alles darunter rechnet in Kartenkoordinaten.
	var root := Node2D.new()
	root.scale = _mask_size / _map_size
	viewport.add_child(root)
	_roots.append(root)

	var lit := ColorRect.new()
	lit.color = Color.WHITE
	lit.size = _map_size
	lit.material = lit_material
	root.add_child(lit)

	var occluders := Node2D.new()
	root.add_child(occluders)
	_occluders.append(occluders)
	return viewport


## Runde Lichtscheibe, einmal erzeugt und von allen Szenen geteilt. Der Abfall steckt im
## Alphakanal: Im Nur-Licht-Modus bestimmt allein er die Lichtstärke.
static func _make_disc(inner: float, outer: float) -> Texture2D:
	var image := Image.create(LIGHT_TEXTURE_SIZE, LIGHT_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2.ONE * (LIGHT_TEXTURE_SIZE * 0.5)
	for y in LIGHT_TEXTURE_SIZE:
		for x in LIGHT_TEXTURE_SIZE:
			var distance := (Vector2(x + 0.5, y + 0.5) - center).length() / (LIGHT_TEXTURE_SIZE * 0.5)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0 - smoothstep(inner, outer, distance)))
	return ImageTexture.create_from_image(image)


static func _get_light_texture() -> Texture2D:
	if _shared_light_texture == null:
		_shared_light_texture = _make_disc(0.86, 0.98)
		_shared_soft_texture = _make_disc(0.35, 0.98)
	return _shared_light_texture


## Sichtblockierende Linienzüge: Wände und geschlossene Türen.
func set_walls(walls: Array[PackedVector2Array]) -> void:
	for occluders in _occluders:
		for child in occluders.get_children():
			child.queue_free()
		for points in walls:
			var polygon := OccluderPolygon2D.new()
			polygon.closed = false
			polygon.cull_mode = OccluderPolygon2D.CULL_DISABLED
			polygon.polygon = points
			var occluder := LightOccluder2D.new()
			occluder.occluder = polygon
			occluders.add_child(occluder)
	refresh()


## Klippen wirken nicht über Schatten, sondern rechnerisch im Shader der beleuchteten Fläche.
func set_cliffs(cliffs: Array[SceneData.Cliff]) -> void:
	var segments: Array[Vector4] = []
	var factors := PackedFloat32Array()
	for cliff in cliffs:
		for i in cliff.points.size() - 1:
			if segments.size() >= MAX_CLIFF_SEGMENTS:
				push_warning("Zu viele Klippen-Segmente in dieser Szene, der Rest wird ignoriert.")
				break
			var a := cliff.points[i]
			var b := cliff.points[i + 1]
			segments.append(Vector4(a.x, a.y, b.x, b.y))
			factors.append(cliff.height_cells / EYE_HEIGHT_CELLS)
	_lit_material.set_shader_parameter("cliff_count", segments.size())
	# Uniform-Arrays haben feste Länge.
	segments.resize(MAX_CLIFF_SEGMENTS)
	factors.resize(MAX_CLIFF_SEGMENTS)
	_lit_material.set_shader_parameter("cliff_segments", segments)
	_lit_material.set_shader_parameter("cliff_factors", factors)
	refresh()


## Dunkle Szene: Figuren sehen nur Beleuchtetes und was in ihrer Dunkelsicht liegt.
func set_dark(on: bool) -> void:
	_dark = on
	_lit_material.set_shader_parameter("dark", on)
	_update_processing()
	refresh()


## Betrachter: [{ "pos": Vector2, "radius": Sichtweite in Karten-Pixeln, "dark_radius": Dunkelsicht }]
func set_viewers(viewers: Array) -> void:
	var far := _map_size.length()
	_lit_material.set_shader_parameter("far_radius", far)
	var dark: Array[Vector3] = []
	dark.resize(MAX_VIEWERS)
	while _viewer_lights.size() < viewers.size():
		_viewer_lights.append(_make_light(_roots[1], _light_texture))
	for i in _viewer_lights.size():
		var light := _viewer_lights[i]
		light.visible = i < viewers.size()
		if not light.visible:
			continue
		var viewer: Dictionary = viewers[i]
		light.position = viewer["pos"]
		light.color = Color.WHITE
		if i < MAX_VIEWERS:
			dark[i] = Vector3(light.position.x, light.position.y, float(viewer.get("dark_radius", 0.0)))
		if _dark:
			light.texture_scale = far * 2.0 / LIGHT_TEXTURE_SIZE
		else:
			light.texture_scale = float(viewer["radius"]) * 2.0 / LIGHT_TEXTURE_SIZE
	_lit_material.set_shader_parameter("viewer_count", mini(viewers.size(), MAX_VIEWERS))
	_lit_material.set_shader_parameter("viewer_dark", dark)
	refresh()


## Lichtquellen: [{ "pos": Vector2, "radius": Karten-Pixel, "color": Color, "flicker": 0..1 }]
func set_lights(lights: Array) -> void:
	while _source_lights.size() < lights.size():
		_source_lights.append(_make_light(_roots[0], _shared_soft_texture))
	_flicker.resize(_source_lights.size())
	for i in _source_lights.size():
		var light := _source_lights[i]
		light.visible = i < lights.size()
		_flicker[i] = 0.0
		if not light.visible:
			continue
		var source: Dictionary = lights[i]
		light.position = source["pos"]
		light.texture_scale = float(source["radius"]) * 2.0 / LIGHT_TEXTURE_SIZE
		light.color = source.get("color", Color.WHITE)
		light.energy = 1.0
		_flicker[i] = source.get("flicker", 0.0)
	_update_processing()
	refresh()


func _make_light(parent: Node, light_texture: Texture2D) -> PointLight2D:
	var light := PointLight2D.new()
	light.texture = light_texture
	light.shadow_enabled = true
	light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	light.shadow_filter_smooth = 1.5
	parent.add_child(light)
	return light


## Flackernde Lichter brauchen jedes Bild ein neues Lichtbild – aber nur, solange es welche gibt.
func _update_processing() -> void:
	var any := false
	for i in _source_lights.size():
		if _source_lights[i].visible and _flicker[i] > 0.0:
			any = true
	set_process(any)


func _process(delta: float) -> void:
	_time += delta
	for i in _source_lights.size():
		if _flicker[i] > 0.0 and _source_lights[i].visible:
			var wobble := sin(_time * 9.0 + i * 2.1) * 0.5 + sin(_time * 23.0 + i * 5.3) * 0.3 + sin(_time * 3.7 + i) * 0.2
			_source_lights[i].energy = 1.0 - _flicker[i] * 0.35 * (0.5 + 0.5 * wobble)
	_light_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func refresh() -> void:
	_light_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
