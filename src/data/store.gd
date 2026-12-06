class_name Store
extends RefCounted
## Eine Sammlung gleichartiger Einträge (Assets, Kreaturen, Charaktere, Notizen) als JSON-Dateien.
##
## Jeder Eintrag ist ein Dictionary mit mindestens "id" und "name". Mit `with_folder` bekommt
## jeder Eintrag einen eigenen Ordner (<dir>/<id>/entry.json), in dem auch seine Dateien liegen;
## sonst liegt er als <dir>/<id>.json. Geschrieben wird gesammelt über die Library.

## Einträge wurden hinzugefügt oder entfernt.
signal changed
## Der Inhalt eines Eintrags hat sich geändert.
signal item_changed(id: String)

var dir := ""
var with_folder := false
## ID -> Dictionary
var items: Dictionary = {}
## Wird aufgerufen, sobald etwas zu speichern ist (die Library startet dann ihren Timer).
var on_dirty: Callable

var _dirty: Dictionary = {}


func _init(p_dir: String, p_with_folder := false) -> void:
	dir = p_dir
	with_folder = p_with_folder
	DirAccess.make_dir_recursive_absolute(dir)
	if with_folder:
		for name in DirAccess.get_directories_at(dir):
			_load(dir.path_join(name).path_join("entry.json"))
	else:
		for name in DirAccess.get_files_at(dir):
			if name.get_extension() == "json":
				_load(dir.path_join(name))


func _load(path: String) -> void:
	var data := JsonIO.read(path)
	if data.has("id"):
		items[data["id"]] = data


func get_item(id: String) -> Dictionary:
	return items.get(id, {})


func has(id: String) -> bool:
	return items.has(id)


## Alle Einträge, nach Name sortiert.
func sorted() -> Array:
	var list: Array = items.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.get("name", "")).naturalnocasecmp_to(String(b.get("name", ""))) < 0)
	return list


func add(item: Dictionary) -> String:
	if String(item.get("id", "")).is_empty():
		item["id"] = "%08x%08x" % [randi(), randi()]
	items[item["id"]] = item
	if with_folder:
		DirAccess.make_dir_recursive_absolute(item_dir(item["id"]))
	_mark(item["id"])
	changed.emit()
	return item["id"]


## Nach Änderungen am Inhalt eines Eintrags aufrufen.
func touch(id: String) -> void:
	if not items.has(id):
		return
	_mark(id)
	item_changed.emit(id)


## Verschiebt den Eintrag (samt Ordner) in den Papierkorb.
func remove(id: String) -> void:
	if not items.has(id):
		return
	items.erase(id)
	_dirty.erase(id)
	var path := item_dir(id) if with_folder else dir.path_join(id + ".json")
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		OS.move_to_trash(path)
	changed.emit()


## Ordner eines Eintrags (nur mit `with_folder`).
func item_dir(id: String) -> String:
	return dir.path_join(id)


func has_pending() -> bool:
	return not _dirty.is_empty()


func flush() -> void:
	for id: String in _dirty:
		if not items.has(id):
			continue
		var path := item_dir(id).path_join("entry.json") if with_folder else dir.path_join(id + ".json")
		if with_folder:
			DirAccess.make_dir_recursive_absolute(item_dir(id))
		JsonIO.write_atomic(path, items[id])
	_dirty.clear()


func _mark(id: String) -> void:
	_dirty[id] = true
	if on_dirty.is_valid():
		on_dirty.call()
