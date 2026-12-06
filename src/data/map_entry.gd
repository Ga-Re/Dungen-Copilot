class_name MapEntry
extends RefCounted
## Eine Karte in der globalen Kartenbibliothek. Szenen verweisen per ID darauf.

const KIND_IMAGE := "image"
const KIND_PROCEDURAL := "procedural"

var id := ""
var name := "Karte"
var kind := KIND_IMAGE
## Dateiname der Kartendatei im Ordner der Karte (nur bei KIND_IMAGE).
var file := ""
## Größe in Pixeln.
var size := Vector2(2800, 2100)
## Pixel pro Rasterfeld.
var cell_px := 70.0
## Shader-Parameter (nur bei KIND_PROCEDURAL). Farben als "#rrggbbaa".
var params: Dictionary = {}


func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"kind": kind,
		"file": file,
		"size": JsonIO.from_vec(size),
		"cell_px": cell_px,
		"params": params,
	}


static func from_dict(d: Dictionary) -> MapEntry:
	var map := MapEntry.new()
	map.id = d.get("id", "")
	map.name = d.get("name", "Karte")
	map.kind = d.get("kind", KIND_IMAGE)
	map.file = d.get("file", "")
	map.size = JsonIO.to_vec(d.get("size"), map.size)
	map.cell_px = d.get("cell_px", 70.0)
	map.params = d.get("params", {})
	return map
