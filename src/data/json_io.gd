class_name JsonIO
extends Object
## Kleine Helfer für das Lesen und (atomare) Schreiben der JSON-Dateien.


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_warning("Datei ist nicht lesbar und wird übersprungen: " + path)
	return {}


## Schreibt erst in eine temporäre Datei und benennt sie dann um. Ein Absturz mitten im
## Speichern kann so nie eine halb geschriebene Datei hinterlassen.
static func write_atomic(path: String, data: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_error("Kann nicht schreiben: %s (Fehler %d)" % [tmp, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return DirAccess.rename_absolute(tmp, path) == OK


static func from_vec(v: Vector2) -> Array:
	return [v.x, v.y]


static func to_vec(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array and value.size() == 2:
		return Vector2(value[0], value[1])
	return fallback
