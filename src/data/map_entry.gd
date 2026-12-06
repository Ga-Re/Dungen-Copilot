class_name MapEntry
extends RefCounted
## Eine Karte in der globalen Kartenbibliothek. Szenen verweisen per ID darauf.

const KIND_IMAGE := "image"
const KIND_VIDEO := "video"
const KIND_PROCEDURAL := "procedural"
## Leere, einfarbige Karte zum Bauen von Grund auf (params["color"]).
const KIND_BLANK := "blank"

var id := ""
var name := "Karte"
var kind := KIND_IMAGE
## Dateiname der Kartendatei im Ordner der Karte (bei KIND_IMAGE und KIND_VIDEO).
var file := ""
## Größe in Pixeln.
var size := Vector2(2800, 2100)
## Pixel pro Rasterfeld.
var cell_px := 70.0
## Verschiebung des Rasters gegenüber der linken oberen Kartenecke, in Pixeln.
var grid_offset := Vector2.ZERO
## Shader-Parameter (nur bei KIND_PROCEDURAL). Farben als "#rrggbbaa".
var params: Dictionary = {}
## Einordnung in der Bibliothek (siehe Taxonomy): frei wählbar, leer = nicht gesetzt.
var map_type := ""
var subtype := ""
var biome := ""
var tags: Array = []
var notes := ""


func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"kind": kind,
		"file": file,
		"size": JsonIO.from_vec(size),
		"cell_px": cell_px,
		"grid_offset": JsonIO.from_vec(grid_offset),
		"params": params,
		"map_type": map_type,
		"subtype": subtype,
		"biome": biome,
		"tags": tags,
		"notes": notes,
	}


static func from_dict(d: Dictionary) -> MapEntry:
	var map := MapEntry.new()
	map.id = d.get("id", "")
	map.name = d.get("name", "Karte")
	map.kind = d.get("kind", KIND_IMAGE)
	map.file = d.get("file", "")
	map.size = JsonIO.to_vec(d.get("size"), map.size)
	map.cell_px = d.get("cell_px", 70.0)
	map.grid_offset = JsonIO.to_vec(d.get("grid_offset"), Vector2.ZERO)
	map.params = d.get("params", {})
	map.map_type = d.get("map_type", "")
	map.subtype = d.get("subtype", "")
	map.biome = d.get("biome", "")
	map.tags = d.get("tags", [])
	map.notes = d.get("notes", "")
	return map
