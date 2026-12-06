class_name FogLayer
extends Node2D
## Nebel des Krieges für eine Szene.
##
## Die Maske liegt komplett auf der GPU: ein kleines Render-Target, das nie geleert wird.
## Pinselstriche werden als Kreise hineingezeichnet und akkumulieren dort. Zwei Rechtecke
## mit demselben Shader zeigen die Maske an – halbtransparent für den DM, deckend für die Spieler.
## Zum Speichern wird die Maske als kleines Graustufen-PNG neben die Szene gelegt.

## Ein Masken-Texel deckt so viele Karten-Pixel ab. Bewusst unabhängig von der Rastergröße,
## damit ein neu ausgerichtetes Raster den gespeicherten Nebel nicht verwirft.
const WORLD_PX_PER_TEXEL := 8.0
const MAX_MASK_SIZE := 2048.0
const DM_OPACITY := 0.55
const SAVE_DELAY := 2.0

## True, wenn beim Aufbau ein gespeicherter Nebel geladen wurde.
var restored := false

var _mask_vp: SubViewport
var _painter: _Painter
var _pending: Array = []
var _world_to_mask := 1.0
var _save_path := ""
var _dirty := false
var _save_timer: Timer
var _materials: Array[ShaderMaterial] = []
var _vision_sprite: Sprite2D
var _vision_enabled := false
var _ops_drawn := false
var _accumulate_frames := 0


func setup(map_size: Vector2, save_path: String) -> void:
	_save_path = save_path
	var mask_size := map_size / WORLD_PX_PER_TEXEL
	var shrink := minf(1.0, MAX_MASK_SIZE / maxf(mask_size.x, mask_size.y))
	mask_size = (mask_size * shrink).ceil().max(Vector2(16, 16))
	_world_to_mask = mask_size.x / map_size.x

	_mask_vp = SubViewport.new()
	_mask_vp.size = Vector2i(mask_size)
	_mask_vp.disable_3d = true
	_mask_vp.gui_disable_input = true
	_mask_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_mask_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mask_vp)

	_painter = _Painter.new()
	_mask_vp.add_child(_painter)

	# Addiert die aktuelle Sicht auf die Erkundet-Maske (siehe set_vision).
	_vision_sprite = Sprite2D.new()
	_vision_sprite.centered = false
	_vision_sprite.visible = false
	var add_material := CanvasItemMaterial.new()
	add_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_vision_sprite.material = add_material
	_mask_vp.add_child(_vision_sprite)

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DELAY
	_save_timer.timeout.connect(_save_async)
	add_child(_save_timer)

	var shader: Shader = preload("res://src/shaders/fog.gdshader")
	for target in [[MapScene.LAYER_PLAYERS, 1.0], [MapScene.LAYER_DM, DM_OPACITY]]:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("mask", _mask_vp.get_texture())
		mat.set_shader_parameter("mask_texel", Vector2.ONE / mask_size)
		mat.set_shader_parameter("world_size", map_size)
		mat.set_shader_parameter("opacity", target[1])
		var rect := ColorRect.new()
		rect.size = map_size
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.material = mat
		_materials.append(mat)
		rect.visibility_layer = target[0]
		add_child(rect)

	var saved: Image = null
	if FileAccess.file_exists(_save_path):
		saved = Image.load_from_file(_save_path)
	if saved != null and not saved.is_empty():
		restored = true
		_pending.append([Vector2.ZERO, -1.0, Color.WHITE, ImageTexture.create_from_image(saved)])
	else:
		fill(false)


## Verbindet den Nebel mit der dynamischen Sicht der Szene.
func set_vision(vision: VisionLayer) -> void:
	_vision_sprite.texture = vision.texture
	_vision_sprite.scale = Vector2(_mask_vp.size) * vision.texel
	for mat in _materials:
		mat.set_shader_parameter("vision", vision.texture)
		mat.set_shader_parameter("vision_texel", vision.texel)


func set_vision_enabled(on: bool) -> void:
	_vision_enabled = on
	_vision_sprite.visible = on
	for mat in _materials:
		mat.set_shader_parameter("use_vision", on)
	accumulate()


## Übernimmt, was die Spielerfiguren gerade sehen, dauerhaft in die Erkundet-Maske.
func accumulate() -> void:
	if not _vision_enabled:
		return
	# Zwei Frames, damit die frisch gerenderte Sichtmaske sicher angekommen ist.
	_accumulate_frames = 2
	_dirty = true
	if is_inside_tree():
		_save_timer.start()


func reveal_circle(world_pos: Vector2, world_radius: float) -> void:
	_queue([world_pos * _world_to_mask, world_radius * _world_to_mask, Color.WHITE, null])


func hide_circle(world_pos: Vector2, world_radius: float) -> void:
	_queue([world_pos * _world_to_mask, world_radius * _world_to_mask, Color.BLACK, null])


func fill(revealed: bool) -> void:
	_pending.clear()
	_queue([Vector2.ZERO, -1.0, Color.WHITE if revealed else Color.BLACK, null])


## Schreibt einen noch nicht gespeicherten Nebel sofort (beim Entladen der Szene und beim Beenden).
func flush() -> void:
	if not _dirty:
		return
	_save_timer.stop()
	Library.wait_for_tasks()
	_write_png(_grab_mask(), _save_path)
	_dirty = false


func _queue(op: Array) -> void:
	_pending.append(op)
	_dirty = true
	if _vision_enabled:
		_accumulate_frames = 2
	if is_inside_tree():
		_save_timer.start()


func _ready() -> void:
	# Änderungen aus dem Aufbau (vor dem Einhängen in den Baum) ebenfalls speichern.
	if _dirty:
		_save_timer.start()


func _process(_delta: float) -> void:
	var render := false
	if not _pending.is_empty():
		_painter.ops = _pending
		_pending = []
		_painter.queue_redraw()
		_ops_drawn = true
		render = true
	elif _ops_drawn:
		# Pinselstriche nur einmal zeichnen: Die Maske wird nie geleert, spätere
		# Durchläufe würden sie sonst erneut auftragen.
		_painter.ops = []
		_painter.queue_redraw()
		_ops_drawn = false
	if _accumulate_frames > 0:
		_accumulate_frames -= 1
		render = true
	if render:
		_mask_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _save_async() -> void:
	if not _dirty:
		return
	_dirty = false
	# Das Auslesen von der GPU passiert hier, das PNG-Kodieren im Worker-Thread.
	Library.run_async(_write_png.bind(_grab_mask(), _save_path))


func _grab_mask() -> Image:
	var image := _mask_vp.get_texture().get_image()
	image.convert(Image.FORMAT_L8)
	return image


static func _write_png(image: Image, path: String) -> void:
	var tmp := path + ".tmp"
	if image.save_png(tmp) == OK:
		DirAccess.rename_absolute(tmp, path)


class _Painter extends Node2D:
	var ops: Array = []

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, get_viewport_rect().size)
		for op in ops:
			if op[3] != null:
				draw_texture_rect(op[3], full, false)
			elif op[1] < 0.0:
				draw_rect(full, op[2])
			else:
				draw_circle(op[0], op[1], op[2])
