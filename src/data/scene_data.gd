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
## Wände als Linienzüge in Karten-Pixeln. Sie blockieren die Sicht.
var walls: Array[PackedVector2Array] = []
## Klippen: Von oben sieht man hinab (je näher an der Kante, desto mehr), von unten nicht hinauf.
var cliffs: Array[Cliff] = []


## Eine Klippenkante als Linienzug. Bergab liegt rechts der Zeichenrichtung.
class Cliff:
	var points := PackedVector2Array()
	## Höhe in Feldern (1 Feld = 5 ft).
	var height_cells := 2.0
var tokens: Array[TokenData] = []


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
	return {
		"id": id,
		"name": name,
		"map_id": map_id,
		"grid_visible": grid_visible,
		"auto_reveal": auto_reveal,
		"vision_cells": vision_cells,
		"walls": wall_lists,
		"cliffs": cliff_dicts,
		"tokens": token_dicts,
	}


static func from_dict(d: Dictionary) -> SceneData:
	var scene := SceneData.new()
	scene.id = d.get("id", "")
	scene.name = d.get("name", "Szene")
	scene.map_id = d.get("map_id", "")
	scene.grid_visible = d.get("grid_visible", true)
	scene.auto_reveal = d.get("auto_reveal", true)
	scene.vision_cells = d.get("vision_cells", 8.0)
	for flat: Variant in d.get("walls", []):
		var wall := _unflatten(flat)
		if wall.size() >= 2:
			scene.walls.append(wall)
	for cliff_dict: Variant in d.get("cliffs", []):
		if cliff_dict is Dictionary:
			var cliff := Cliff.new()
			cliff.points = _unflatten(cliff_dict.get("points"))
			cliff.height_cells = cliff_dict.get("height_cells", 2.0)
			if cliff.points.size() >= 2:
				scene.cliffs.append(cliff)
	for token_dict: Variant in d.get("tokens", []):
		if token_dict is Dictionary:
			scene.tokens.append(TokenData.from_dict(token_dict))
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
