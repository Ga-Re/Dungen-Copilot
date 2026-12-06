class_name SessionData
extends RefCounted
## Ein Spielabend: eine geordnete Liste von Szenen. Szenen gehören der Kampagne und werden
## hier nur per ID referenziert – dieselbe Szene kann so in mehreren Sessions vorkommen.

var id := ""
var name := "Session"
var scene_ids: Array[String] = []


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "scene_ids": scene_ids}


static func from_dict(d: Dictionary) -> SessionData:
	var session := SessionData.new()
	session.id = d.get("id", "")
	session.name = d.get("name", "Session")
	for scene_id: Variant in d.get("scene_ids", []):
		session.scene_ids.append(str(scene_id))
	return session
