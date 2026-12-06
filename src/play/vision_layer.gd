class_name VisionLayer
extends Node
## Berechnet, was die Spielerfiguren gerade sehen – komplett auf der GPU.
##
## In einem eigenen kleinen Render-Target steht für jede Spielerfigur ein 2D-Licht mit Schatten,
## die Wände der Szene sind Schattenwerfer. Das Ergebnis ist eine Maske (weiß = sichtbar), die
## der Nebel-Shader und die Figuren lesen. Die CPU verschiebt nur die Lichter.

const WORLD_PX_PER_TEXEL := 4.0
const MAX_MASK_SIZE := 2048.0
const LIGHT_TEXTURE_SIZE := 128
## Muss zu MAX_CLIFF_SEGMENTS im Shader vision_lit passen.
const MAX_CLIFF_SEGMENTS := 128
## Augenhöhe der Figuren in Feldern (1 Feld = 5 ft).
const EYE_HEIGHT_CELLS := 1.0

var texture: Texture2D
var texel := Vector2.ONE

var _viewport: SubViewport
var _root: Node2D
var _occluders: Node2D
var _lights: Array[PointLight2D] = []
var _light_texture: Texture2D
var _lit_material: ShaderMaterial

static var _shared_light_texture: Texture2D


func setup(map_size: Vector2) -> void:
	var mask_size := map_size / WORLD_PX_PER_TEXEL
	var shrink := minf(1.0, MAX_MASK_SIZE / maxf(mask_size.x, mask_size.y))
	mask_size = (mask_size * shrink).ceil().max(Vector2(16, 16))
	texel = Vector2.ONE / mask_size

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(mask_size)
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	texture = _viewport.get_texture()

	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = mask_size
	_viewport.add_child(black)

	# Alles darunter rechnet in Kartenkoordinaten.
	_root = Node2D.new()
	_root.scale = mask_size / map_size
	_viewport.add_child(_root)

	var lit := ColorRect.new()
	lit.color = Color.WHITE
	lit.size = map_size
	_lit_material = ShaderMaterial.new()
	_lit_material.shader = preload("res://src/shaders/vision_lit.gdshader")
	_lit_material.set_shader_parameter("world_per_texel", map_size / mask_size)
	lit.material = _lit_material
	_root.add_child(lit)

	_occluders = Node2D.new()
	_root.add_child(_occluders)

	_light_texture = _get_light_texture()


## Runde Lichtscheibe mit weichem Rand, einmal erzeugt und von allen Szenen geteilt.
## Der Abfall steckt im Alphakanal: Im Nur-Licht-Modus bestimmt allein er die Lichtstärke,
## eine Textur mit Helligkeitsverlauf und vollem Alpha ergäbe ein weißes Quadrat.
static func _get_light_texture() -> Texture2D:
	if _shared_light_texture == null:
		var image := Image.create(LIGHT_TEXTURE_SIZE, LIGHT_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
		var center := Vector2.ONE * (LIGHT_TEXTURE_SIZE * 0.5)
		for y in LIGHT_TEXTURE_SIZE:
			for x in LIGHT_TEXTURE_SIZE:
				var distance := (Vector2(x + 0.5, y + 0.5) - center).length() / (LIGHT_TEXTURE_SIZE * 0.5)
				var value := 1.0 - smoothstep(0.86, 0.98, distance)
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, value))
		_shared_light_texture = ImageTexture.create_from_image(image)
	return _shared_light_texture


func set_walls(walls: Array[PackedVector2Array]) -> void:
	for child in _occluders.get_children():
		child.queue_free()
	for points in walls:
		var polygon := OccluderPolygon2D.new()
		polygon.closed = false
		polygon.cull_mode = OccluderPolygon2D.CULL_DISABLED
		polygon.polygon = points
		var occluder := LightOccluder2D.new()
		occluder.occluder = polygon
		_occluders.add_child(occluder)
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


## Standpunkte der Spielerfiguren (Kartenkoordinaten) und ihre Sichtweite in Karten-Pixeln.
func set_viewers(points: PackedVector2Array, radius: float) -> void:
	while _lights.size() < points.size():
		var light := PointLight2D.new()
		light.texture = _light_texture
		light.shadow_enabled = true
		light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
		light.shadow_filter_smooth = 1.5
		_root.add_child(light)
		_lights.append(light)
	for i in _lights.size():
		var light := _lights[i]
		light.visible = i < points.size()
		if light.visible:
			light.position = points[i]
			light.texture_scale = radius * 2.0 / LIGHT_TEXTURE_SIZE
	refresh()


func refresh() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
