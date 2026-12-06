class_name SceneData
extends RefCounted
## Eine Szene: eine Karte aus der Bibliothek plus alles, was darauf steht.
## Der Nebel liegt als Bild daneben (siehe Library.fog_path).

var id := ""
var name := "Szene"
var map_id := ""
var grid_visible := true
## Dynamische Sicht: Spielerfiguren sehen entlang von Sichtlinien und decken so den Nebel auf.
var auto_reveal := true
## Sichtweite der Spielerfiguren in Feldern.
var vision_cells := 8.0
## Dunkle Szene: Figuren sehen nur, was beleuchtet ist oder in ihrer Dunkelsicht liegt.
var darkness := false
## Wettereffekt über der Karte: "", "rain", "snow", "embers", "mist".
var weather := ""
var weather_strength := 0.5
## Wände als Linienzüge in Karten-Pixeln. Sie blockieren die Sicht.
var walls: Array[PackedVector2Array] = []
## Klippen: Von oben sieht man hinab (je näher an der Kante, desto mehr), von unten nicht hinauf.
var cliffs: Array[Cliff] = []
## Türen: geschlossen blockieren sie die Sicht wie eine Wand.
var doors: Array[Door] = []
## Platzierte Assets (Möbel, Lichtquellen, Geräusche, Effekte).
var objects: Array[Placed] = []
var tokens: Array[TokenData] = []
## Kampfreihenfolge: {"round": int, "turn": int, "order": [{"token": id, "value": int}]}
var initiative: Dictionary = {}
var notes := ""


## Eine Klippenkante als Linienzug. Bergab liegt rechts der Zeichenrichtung.
class Cliff:
	var points := PackedVector2Array()
	## Höhe in Feldern (1 Feld = 5 ft).
	var height_cells := 2.0


## Eine Tür als Strecke zwischen zwei Punkten.
class Door:
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var open := false
	var locked := false


## Ein in der Szene platziertes Asset.
class Placed:
	var id := ""
	var asset_id := ""
	var position := Vector2.ZERO
	var rotation := 0.0
	## Breite in Feldern.
	var width_cells := 1.0
	var dm_only := false
	## Unter den Figuren (false) oder darüber, z. B. Baumkronen (true).
	var above_tokens := false
	var flip_h := false


func to_dict() -> Dictionary:
	var token_dicts: Array = []
	for token in tokens:
		token_dicts.append(token.to_dict())
	var wall_lists: Array = []
	for wall in walls:
		wall_lists.append(_flatten(wall))
	var cliff_dicts: Array = []
	for cliff in cliffs:
		cliff_dicts.append({"points": _flatten(cliff.points), "height_cells": cliff.height_cells})
	var door_dicts: Array = []
	for door in doors:
		door_dicts.append({"a": JsonIO.from_vec(door.a), "b": JsonIO.from_vec(door.b), "open": door.open, "locked": door.locked})
	var object_dicts: Array = []
	for o in objects:
		object_dicts.append({"id": o.id, "asset_id": o.asset_id, "position": JsonIO.from_vec(o.position),
				"rotation": o.rotation, "width_cells": o.width_cells, "dm_only": o.dm_only,
				"above_tokens": o.above_tokens, "flip_h": o.flip_h})
	return {
		"id": id, "name": name, "map_id": map_id, "grid_visible": grid_visible,
		"auto_reveal": auto_reveal, "vision_cells": vision_cells, "darkness": darkness,
		"weather": weather, "weather_strength": weather_strength,
		"walls": wall_lists, "cliffs": cliff_dicts, "doors": door_dicts, "objects": object_dicts,
		"tokens": token_dicts, "initiative": initiative, "notes": notes,
	}


## Übernimmt den Inhalt aus einem Dictionary in diese Szene (für Laden und Rückgängig).
func apply_dict(d: Dictionary) -> void:
	id = d.get("id", id)
	name = d.get("name", "Szene")
	map_id = d.get("map_id", "")
	grid_visible = d.get("grid_visible", true)
	auto_reveal = d.get("auto_reveal", true)
	vision_cells = d.get("vision_cells", 8.0)
	darkness = d.get("darkness", false)
	weather = d.get("weather", "")
	weather_strength = d.get("weather_strength", 0.5)
	initiative = d.get("initiative", {}) if d.get("initiative") is Dictionary else {}
	notes = d.get("notes", "")
	walls.clear()
	cliffs.clear()
	doors.clear()
	objects.clear()
	tokens.clear()
	for flat: Variant in d.get("walls", []):
		var wall := _unflatten(flat)
		if wall.size() >= 2:
			walls.append(wall)
	for cliff_dict: Variant in d.get("cliffs", []):
		if cliff_dict is Dictionary:
			var cliff := Cliff.new()
			cliff.points = _unflatten(cliff_dict.get("points"))
			cliff.height_cells = cliff_dict.get("height_cells", 2.0)
			if cliff.points.size() >= 2:
				cliffs.append(cliff)
	for door_dict: Variant in d.get("doors", []):
		if door_dict is Dictionary:
			var door := Door.new()
			door.a = JsonIO.to_vec(door_dict.get("a"), Vector2.ZERO)
			door.b = JsonIO.to_vec(door_dict.get("b"), Vector2.ZERO)
			door.open = door_dict.get("open", false)
			door.locked = door_dict.get("locked", false)
			doors.append(door)
	for object_dict: Variant in d.get("objects", []):
		if object_dict is Dictionary:
			var o := Placed.new()
			o.id = object_dict.get("id", "")
			o.asset_id = object_dict.get("asset_id", "")
			o.position = JsonIO.to_vec(object_dict.get("position"), Vector2.ZERO)
			o.rotation = object_dict.get("rotation", 0.0)
			o.width_cells = object_dict.get("width_cells", 1.0)
			o.dm_only = object_dict.get("dm_only", false)
			o.above_tokens = object_dict.get("above_tokens", false)
			o.flip_h = object_dict.get("flip_h", false)
			objects.append(o)
	for token_dict: Variant in d.get("tokens", []):
		if token_dict is Dictionary:
			tokens.append(TokenData.from_dict(token_dict))


static func from_dict(d: Dictionary) -> SceneData:
	var scene := SceneData.new()
	scene.apply_dict(d)
	return scene


## Linienzüge stehen in der Datei als flache Liste [x0, y0, x1, y1, …].
static func _flatten(points: PackedVector2Array) -> Array:
	var flat: Array = []
	for point in points:
		flat.append(point.x)
		flat.append(point.y)
	return flat


static func _unflatten(flat: Variant) -> PackedVector2Array:
	var points := PackedVector2Array()
	if flat is Array:
		for i in range(0, flat.size() - 1, 2):
			points.append(Vector2(flat[i], flat[i + 1]))
	return points
