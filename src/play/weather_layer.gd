class_name WeatherLayer
extends Control
## Wetter über der Karte als GPU-Partikel. Jede Wetterart besteht aus mehreren Schichten:
##  - Regen: schräge Streifen, Aufschlagringe am Boden und ein kühler Schleier
##  - Schnee: nahe große und ferne kleine Flocken, die in Böen treiben
##  - Glut: aufsteigende, glimmende Funken (additiv) und ein warmer Schein
##  - Schwaden: wenige große, weiche Nebelbänke, die langsam ziehen
## Die Partikel leben in Kartenkoordinaten; DM-Ansicht und TV zeigen dieselben. Die Stärke regelt
## den Anteil der aktiven Partikel, ohne die Systeme neu zu starten.

const MAX_PARTICLES := 14000

var _map_size := Vector2.ONE
var _k := 1.0
var _cells := 1.0
var _kind := ""
var _strength := 0.5
var _running := true
var _emitters: Array[GPUParticles2D] = []
var _veil: ColorRect
var _veil_alpha := 0.0

static var _textures: Dictionary = {}


func setup(map_size: Vector2, cell_px: float) -> void:
	_map_size = map_size
	_k = cell_px / 70.0
	_cells = (map_size.x / cell_px) * (map_size.y / cell_px)
	size = map_size
	# Regen beginnt oberhalb der Karte: abschneiden, was über ihren Rand hinausragt.
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil = ColorRect.new()
	_veil.size = map_size
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.visible = false
	add_child(_veil)


func set_weather(kind: String, strength: float) -> void:
	_strength = clampf(strength, 0.0, 1.0)
	if kind != _kind:
		_kind = kind
		_rebuild()
	var ratio := lerpf(0.12, 1.0, _strength)
	for emitter in _emitters:
		emitter.amount_ratio = ratio
		if emitter.has_meta("fade"):
			emitter.modulate.a = lerpf(0.35, 1.0, _strength)
	_veil.color.a = _veil_alpha * _strength
	_veil.visible = not _kind.is_empty()


## Pausiert die Partikel, solange die Szene nirgends zu sehen ist.
func set_running(on: bool) -> void:
	_running = on
	for emitter in _emitters:
		emitter.emitting = on


func _rebuild() -> void:
	for emitter in _emitters:
		emitter.queue_free()
	_emitters.clear()
	_veil_alpha = 0.0
	match _kind:
		"rain":
			_build_rain()
		"snow":
			_build_snow()
		"embers":
			_build_embers()
		"mist":
			_build_mist()


# --- Wetterarten ----------------------------------------------------------------------------

func _build_rain() -> void:
	_veil.color = Color(0.10, 0.14, 0.22)
	_veil_alpha = 0.22
	# Aufschlagringe am Boden.
	var ripple := _material(0.0, 0.0, Vector2.ZERO, 0.0)
	ripple.scale_min = 0.18 * _k
	ripple.scale_max = 0.48 * _k
	ripple.scale_curve = _curve([[0.0, 0.12], [0.35, 0.7], [1.0, 1.0]])
	ripple.color_ramp = _ramp([[0.0, Color(0.85, 0.92, 1.0, 0.0)], [0.12, Color(0.85, 0.92, 1.0, 0.38)], [1.0, Color(0.85, 0.92, 1.0, 0.0)]])
	_emitter(ripple, _tex("ring"), _cells * 1.6, 0.6)
	# Fallende Streifen, leicht schräg im Wind.
	var travel := 900.0 * _k
	var streak := _material(1700.0 * _k, 2300.0 * _k, Vector2(0.24, 1.0), 2.5)
	streak.particle_flag_align_y = true
	streak.scale_min = 0.55 * _k
	streak.scale_max = 1.15 * _k
	streak.color_ramp = _ramp([[0.0, Color(0.80, 0.88, 1.0, 0.0)], [0.2, Color(0.80, 0.88, 1.0, 0.5)], [0.8, Color(0.80, 0.88, 1.0, 0.5)], [1.0, Color(0.80, 0.88, 1.0, 0.0)]])
	var streaks := _emitter(streak, _tex("streak"), _cells * 3.2, 0.42, travel)
	streaks.position -= Vector2(0.24, 1.0) * travel * 0.4


func _build_snow() -> void:
	_veil.color = Color(0.82, 0.88, 1.0)
	_veil_alpha = 0.07
	for layer in 2:
		var near := layer == 1
		var flake := _material(22.0 * _k, 75.0 * _k, Vector2(0.35, 1.0), 28.0)
		flake.scale_min = (0.20 if near else 0.08) * _k
		flake.scale_max = (0.42 if near else 0.20) * _k
		flake.turbulence_enabled = true
		flake.turbulence_noise_strength = 1.6
		flake.turbulence_noise_scale = 2.5
		flake.turbulence_noise_speed = Vector3(0.25, 0.1, 0.0)
		flake.turbulence_influence_min = 0.08
		flake.turbulence_influence_max = 0.28
		var alpha := 0.95 if near else 0.75
		flake.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0.0)], [0.1, Color(1, 1, 1, alpha)], [0.85, Color(1, 1, 1, alpha)], [1.0, Color(1, 1, 1, 0.0)]])
		_emitter(flake, _tex("soft"), _cells * (0.9 if near else 2.2), 9.0, 120.0 * _k)


func _build_embers() -> void:
	_veil.color = Color(1.0, 0.35, 0.08)
	_veil_alpha = 0.07
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	# Weicher Schein um jeden Funken, darüber der helle Kern.
	for layer in 2:
		var core := layer == 1
		var spark := _material(35.0 * _k, 130.0 * _k, Vector2(0.25, -1.0), 38.0)
		spark.gravity = Vector3(0.0, -18.0 * _k, 0.0)
		spark.scale_min = (0.07 if core else 0.35) * _k
		spark.scale_max = (0.20 if core else 0.80) * _k
		spark.scale_curve = _curve([[0.0, 0.4], [0.15, 1.0], [0.7, 0.8], [1.0, 0.0]])
		spark.turbulence_enabled = true
		spark.turbulence_noise_strength = 2.2
		spark.turbulence_noise_scale = 3.5
		spark.turbulence_noise_speed = Vector3(0.1, -0.4, 0.0)
		spark.turbulence_influence_min = 0.15
		spark.turbulence_influence_max = 0.45
		spark.hue_variation_min = -0.03
		spark.hue_variation_max = 0.03
		var peak := 1.0 if core else 0.38
		spark.color_ramp = _ramp([[0.0, Color(1.0, 0.95, 0.7, 0.0)], [0.08, Color(1.0, 0.85, 0.45, peak)],
				[0.5, Color(1.0, 0.45, 0.1, peak * 0.9)], [0.85, Color(0.8, 0.15, 0.03, peak * 0.5)], [1.0, Color(0.5, 0.05, 0.0, 0.0)]])
		var emitter := _emitter(spark, _tex("soft"), _cells * (2.4 if core else 1.2), 4.5 if core else 5.5, 80.0 * _k)
		emitter.material = add
		emitter.set_meta("seed_shift", layer)


func _build_mist() -> void:
	_veil.color = Color(0.78, 0.82, 0.86)
	_veil_alpha = 0.07
	var puff := _material(5.0 * _k, 16.0 * _k, Vector2(1.0, 0.15), 35.0)
	puff.scale_min = 2.6 * _k
	puff.scale_max = 5.5 * _k
	puff.angle_min = 0.0
	puff.angle_max = 360.0
	puff.angular_velocity_min = -1.5
	puff.angular_velocity_max = 1.5
	puff.color_ramp = _ramp([[0.0, Color(0.86, 0.89, 0.93, 0.0)], [0.25, Color(0.86, 0.89, 0.93, 0.26)],
			[0.75, Color(0.86, 0.89, 0.93, 0.26)], [1.0, Color(0.86, 0.89, 0.93, 0.0)]])
	var emitter := _emitter(puff, _tex("cloud"), maxf(14.0, _cells * 0.03), 26.0, 300.0 * _k)
	emitter.set_meta("fade", true)


# --- Bausteine ------------------------------------------------------------------------------

func _material(speed_min: float, speed_max: float, direction: Vector2, spread: float) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.particle_flag_disable_z = true
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.direction = Vector3(direction.x, direction.y, 0.0).normalized() if direction != Vector2.ZERO else Vector3(0, 1, 0)
	mat.spread = spread
	mat.initial_velocity_min = speed_min
	mat.initial_velocity_max = speed_max
	mat.gravity = Vector3.ZERO
	return mat


## Legt einen Emitter über die ganze Karte. `margin` vergrößert die Fläche für Partikel, die
## von außen hereinziehen.
func _emitter(mat: ParticleProcessMaterial, texture: Texture2D, amount: float, lifetime: float, margin := 0.0) -> GPUParticles2D:
	var emitter := GPUParticles2D.new()
	var half := _map_size * 0.5 + Vector2.ONE * margin
	mat.emission_box_extents = Vector3(half.x, half.y, 0.0)
	emitter.process_material = mat
	emitter.texture = texture
	emitter.amount = clampi(int(amount), 8, MAX_PARTICLES)
	emitter.lifetime = lifetime
	emitter.preprocess = lifetime
	emitter.randomness = 1.0
	emitter.fixed_fps = 60
	emitter.interpolate = true
	emitter.position = _map_size * 0.5
	var reach := half + Vector2.ONE * 1200.0 * _k
	emitter.visibility_rect = Rect2(-reach, reach * 2.0)
	emitter.emitting = _running
	add_child(emitter)
	_emitters.append(emitter)
	return emitter


func _ramp(stops: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(stops.map(func(s: Array) -> float: return s[0]))
	gradient.colors = PackedColorArray(stops.map(func(s: Array) -> Color: return s[1]))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


func _curve(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for point: Array in points:
		curve.add_point(Vector2(point[0], point[1]))
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture


## Partikel-Texturen, einmal erzeugt und von allen Szenen geteilt.
static func _tex(kind: String) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var image: Image
	match kind:
		"streak":
			# Schmaler Strich, vorn hell, nach hinten auslaufend.
			image = Image.create(6, 72, false, Image.FORMAT_RGBA8)
			for y in 72:
				for x in 6:
					var across := 1.0 - absf((x + 0.5) / 6.0 - 0.5) * 2.0
					var along := pow((y + 0.5) / 72.0, 1.6)
					image.set_pixel(x, y, Color(1, 1, 1, smoothstep(0.0, 0.7, across) * along))
		"ring":
			image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
			for y in 64:
				for x in 64:
					var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
					var ring := smoothstep(0.62, 0.82, d) * (1.0 - smoothstep(0.86, 0.98, d))
					image.set_pixel(x, y, Color(1, 1, 1, ring))
		"cloud":
			var noise := FastNoiseLite.new()
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.fractal_octaves = 4
			noise.frequency = 0.012
			image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
			for y in 256:
				for x in 256:
					var d := Vector2(x - 127.5, y - 127.5).length() / 128.0
					var falloff := 1.0 - smoothstep(0.25, 1.0, d)
					var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
					image.set_pixel(x, y, Color(1, 1, 1, falloff * smoothstep(0.25, 0.8, n + falloff * 0.35)))
		_:
			image = Image.create(48, 48, false, Image.FORMAT_RGBA8)
			for y in 48:
				for x in 48:
					var d := Vector2(x - 23.5, y - 23.5).length() / 24.0
					image.set_pixel(x, y, Color(1, 1, 1, pow(1.0 - smoothstep(0.0, 1.0, d), 1.6)))
	_textures[kind] = ImageTexture.create_from_image(image)
	return _textures[kind]
