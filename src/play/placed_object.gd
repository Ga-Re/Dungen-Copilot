class_name PlacedObject
extends Node2D
## Ein in der Szene platziertes Asset: Darstellung, Auswahlrahmen für den DM und die Liste
## seiner Licht- und Klangquellen in Kartenkoordinaten.

var data: SceneData.Placed
var asset: Dictionary
var visual: AssetVisual
var cell_px := 70.0

var selected := false:
	set(value):
		selected = value
		_frame.queue_redraw()

var _frame: _Frame


func setup(placed: SceneData.Placed, p_cell_px: float) -> void:
	data = placed
	cell_px = p_cell_px
	asset = Library.assets.get_item(data.asset_id)
	visual = AssetVisual.new()
	if not asset.is_empty():
		visual.build(asset, cell_px)
	else:
		visual.is_marker = true
	add_child(visual)
	_frame = _Frame.new()
	_frame.object = self
	_frame.visibility_layer = MapScene.LAYER_DM
	add_child(_frame)
	refresh()


## Nach Änderungen an `data` aufrufen.
func refresh() -> void:
	position = data.position
	rotation = deg_to_rad(data.rotation)
	var base := maxf(0.05, float(asset.get("width_cells", 1.0)))
	var factor := data.width_cells / base
	visual.scale = Vector2(-factor if data.flip_h else factor, factor)
	visual.visibility_layer = MapScene.LAYER_DM if data.dm_only else MapScene.LAYER_SHARED
	visual.modulate.a = 0.55 if data.dm_only else 1.0
	_frame.queue_redraw()


## Größe in Karten-Pixeln (ohne Drehung).
func extent() -> Vector2:
	return visual.size_px * absf(visual.scale.y)


func contains(world_pos: Vector2) -> bool:
	var local := to_local(world_pos)
	var half := extent() * 0.5
	return absf(local.x) <= half.x and absf(local.y) <= half.y


func light_sources() -> Array:
	var result: Array = []
	if data.dm_only:
		return result
	var factor := absf(visual.scale.y)
	for source: Dictionary in visual.lights:
		var offset: Vector2 = source["offset"] * Vector2(visual.scale.x, visual.scale.y)
		result.append({"pos": position + offset.rotated(rotation), "radius": float(source["radius_cells"]) * cell_px * factor,
				"color": source["color"], "flicker": source["flicker"]})
	return result


func sound_sources() -> Array:
	var result: Array = []
	if data.dm_only:
		return result
	for source: Dictionary in visual.sounds:
		var offset: Vector2 = source["offset"] * Vector2(visual.scale.x, visual.scale.y)
		var moved: Dictionary = source.duplicate()
		moved["pos"] = position + offset.rotated(rotation)
		moved["key"] = "%s/%s/%d" % [data.id, source["asset"].get("id", ""), result.size()]
		result.append(moved)
	return result


## Rahmen und Markierungen, die nur der DM sieht.
class _Frame extends Node2D:
	var object: PlacedObject

	func _draw() -> void:
		var half := object.extent() * 0.5
		var rect := Rect2(-half, half * 2.0)
		if object.visual.is_marker:
			# Reine Licht- oder Klangquelle: für den DM als kleines Zeichen sichtbar.
			var icon := "sound" if object.visual.lights.is_empty() else "bulb"
			if object.asset.is_empty():
				icon = "warning"
			draw_circle(Vector2.ZERO, half.x, Color(0, 0, 0, 0.55))
			draw_texture_rect(Icons.get_icon(icon), Rect2(-half * 0.7, half * 1.4), false, Look.c("accent"))
		if object.selected:
			draw_rect(rect, Look.c("sel"), false, maxf(2.0, object.cell_px * 0.04))
			draw_circle(rect.position, object.cell_px * 0.06, Look.c("sel"))
			draw_circle(rect.end, object.cell_px * 0.06, Look.c("sel"))
