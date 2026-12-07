class_name PanZoomView
extends Control
## Ansicht auf eine 2D-Welt mit Verschieben und Zoomen (Maus und Trackpad).
## Basis für die DM-Ansicht und die Kartenvorschau.

const ZOOM_MIN := 0.05
const ZOOM_MAX := 8.0

## Wenn true, verschiebt auch Ziehen mit der linken Maustaste die Ansicht.
var drag_pans := false
var camera: Camera2D
var viewport: SubViewport
## Letzte Mausposition in dieser Ansicht, (-1, -1) wenn die Maus außerhalb ist.
var mouse_pos := Vector2(-1, -1)

var _panning := false
var _fit_size := Vector2.ZERO
var _needs_fit := false
var _empty_world := World2D.new()
var _screen: TextureRect
var _pixel_scale := 0.0


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK

	# Die Welt wird in voller Pixelauflösung gezeichnet, auch wenn die Oberfläche skaliert ist:
	# Der SubViewport rechnet in den Einheiten dieser Ansicht, hat aber so viele Pixel wie der
	# Bildschirm an dieser Stelle (siehe _sync_viewport).
	viewport = SubViewport.new()
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.size_2d_override_stretch = true
	add_child(viewport)
	_screen = TextureRect.new()
	_screen.texture = viewport.get_texture()
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)

	camera = Camera2D.new()
	viewport.add_child(camera)

	resized.connect(_on_resized)
	mouse_exited.connect(func() -> void: mouse_pos = Vector2(-1, -1))


## Zeigt eine fremde World2D an (null = leer).
func set_world(world: World2D) -> void:
	viewport.world_2d = world if world else _empty_world
	camera.make_current()


## Stellt die Kamera so ein, dass ein Inhalt dieser Größe (ab dem Ursprung) ganz sichtbar ist.
func fit(content_size: Vector2) -> void:
	_fit_size = content_size
	if size.x < 8.0 or size.y < 8.0:
		_needs_fit = true
		return
	_needs_fit = false
	camera.position = content_size * 0.5
	camera.zoom = Vector2.ONE * minf(size.x / content_size.x, size.y / content_size.y) * 0.96


func screen_to_world(screen_pos: Vector2) -> Vector2:
	return camera.position + (screen_pos - size * 0.5) / camera.zoom.x


func world_to_screen(world_pos: Vector2) -> Vector2:
	return (world_pos - camera.position) * camera.zoom.x + size * 0.5


func view_center() -> Vector2:
	return camera.position


func zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := screen_to_world(screen_pos)
	camera.zoom = Vector2.ONE * clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.position += before - screen_to_world(screen_pos)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse_pos = event.position
		if _panning:
			camera.position -= event.relative / camera.zoom.x
			return
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom_at(event.position, 1.12)
				return
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_at(event.position, 1.0 / 1.12)
				return
			MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				_panning = event.pressed
				return
			MOUSE_BUTTON_LEFT:
				if drag_pans:
					_panning = event.pressed
					return
	elif event is InputEventPanGesture:
		camera.position += event.delta * 14.0 / camera.zoom.x
		return
	elif event is InputEventMagnifyGesture:
		zoom_at(event.position, event.factor)
		return
	_view_input(event)


## Für Unterklassen: alle Eingaben, die nicht der Navigation dienen.
func _view_input(_event: InputEvent) -> void:
	pass


func _process(_delta: float) -> void:
	if is_visible_in_tree() and get_window().content_scale_factor != _pixel_scale:
		_sync_viewport()


func _sync_viewport() -> void:
	if not is_inside_tree() or size.x < 1.0 or size.y < 1.0:
		return
	_pixel_scale = get_window().content_scale_factor
	viewport.size = Vector2i((size * _pixel_scale).ceil()).max(Vector2i(2, 2))
	viewport.size_2d_override = Vector2i(size.ceil()).max(Vector2i(2, 2))


func _on_resized() -> void:
	_sync_viewport()
	if _needs_fit:
		fit(_fit_size)
