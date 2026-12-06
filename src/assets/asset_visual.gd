class_name AssetVisual
extends Node2D
## Zeichnet ein Asset in seiner Grundgröße (`width_cells` des Assets) um den Ursprung zentriert:
## ein Bild, ein Video oder eine Baugruppe aus anderen Assets. Sammelt dabei die enthaltenen
## Licht- und Klangquellen ein. Wird in Szenen, im Asset-Editor und in Vorschauen verwendet.

const MAX_DEPTH := 4

## Größe in Karten-Pixeln.
var size_px := Vector2(70, 70)
## Lichtquellen: [{ "offset": Vector2, "radius_cells", "color": Color, "flicker" }]
var lights: Array = []
## Klangquellen: [{ "offset": Vector2, "asset": Dictionary, "radius_cells", "volume", "loop" }]
var sounds: Array = []
## True, wenn nichts Sichtbares entstanden ist (reine Licht- oder Klangquelle).
var is_marker := false

var _videos: Array[VideoStreamPlayer] = []


func build(asset: Dictionary, cell_px: float, depth := 0) -> void:
	var width := maxf(0.05, float(asset.get("width_cells", 1.0))) * cell_px
	var w := float(asset.get("w", 0))
	var h := float(asset.get("h", 0))
	size_px = Vector2(width, width * h / w) if w > 0.0 and h > 0.0 else Vector2(width, width)

	match asset.get("kind", ""):
		"image":
			var sprite := Sprite2D.new()
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			add_child(sprite)
			Library.load_asset_texture(asset, func(texture: Texture2D) -> void:
				if is_instance_valid(sprite) and texture:
					sprite.texture = texture
					sprite.scale = size_px / texture.get_size())
		"video":
			if Library.video_supported():
				var video := VideoStreamPlayer.new()
				video.stream = Library.make_video_stream(Library.asset_file(asset))
				video.volume_db = -80.0
				video.expand = true
				video.size = size_px
				video.position = -size_px * 0.5
				video.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(video)
				_videos.append(video)
		"composite":
			var bounds := Rect2()
			if depth < MAX_DEPTH:
				for part: Dictionary in asset.get("parts", []):
					var part_asset: Dictionary = Library.assets.get_item(part.get("asset_id", ""))
					if part_asset.is_empty():
						continue
					var scaled := part_asset.duplicate()
					scaled["width_cells"] = part.get("width_cells", part_asset.get("width_cells", 1.0))
					var child := AssetVisual.new()
					child.build(scaled, cell_px, depth + 1)
					child.position = Vector2(part.get("x", 0.0), part.get("y", 0.0)) * cell_px
					child.rotation = deg_to_rad(part.get("rotation", 0.0))
					add_child(child)
					var xf := Transform2D(child.rotation, child.position)
					for source: Dictionary in child.lights:
						var moved := source.duplicate()
						moved["offset"] = xf * (source["offset"] as Vector2)
						lights.append(moved)
					for source: Dictionary in child.sounds:
						var moved := source.duplicate()
						moved["offset"] = xf * (source["offset"] as Vector2)
						sounds.append(moved)
					if not child.is_marker:
						var rect := xf * Rect2(-child.size_px * 0.5, child.size_px)
						bounds = rect if bounds.size == Vector2.ZERO else bounds.merge(rect)
			if bounds.size != Vector2.ZERO:
				var extent := Vector2(maxf(absf(bounds.position.x), absf(bounds.end.x)), maxf(absf(bounds.position.y), absf(bounds.end.y)))
				size_px = extent * 2.0
		"sound":
			sounds.append({"offset": Vector2.ZERO, "asset": asset,
					"radius_cells": asset["sound"].get("radius_cells", 6.0),
					"volume": asset["sound"].get("volume", 0.8), "loop": asset["sound"].get("loop", true)})

	var light: Dictionary = asset.get("light", {})
	if light.get("on", false):
		lights.append({"offset": Vector2.ZERO, "radius_cells": light.get("radius_cells", 4.0),
				"color": Color.from_string(light.get("color", ""), Color(1.0, 0.82, 0.55)),
				"flicker": light.get("flicker", 0.0)})
	var sound: Dictionary = asset.get("sound", {})
	if asset.get("kind", "") != "sound" and not String(sound.get("asset_id", "")).is_empty():
		var sound_asset := Library.assets.get_item(sound["asset_id"])
		if not sound_asset.is_empty():
			sounds.append({"offset": Vector2.ZERO, "asset": sound_asset,
					"radius_cells": sound.get("radius_cells", 6.0),
					"volume": sound.get("volume", 0.8), "loop": sound.get("loop", true)})
	is_marker = get_child_count() == 0
	if is_marker:
		size_px = Vector2(cell_px, cell_px) * 0.7


func _ready() -> void:
	for video in _videos:
		video.play()


## Videos dekodieren nur, solange die Szene aktiv ist.
func set_active(on: bool) -> void:
	for video in _videos:
		video.paused = not on
	for child in get_children():
		if child is AssetVisual:
			child.set_active(on)
