class_name SceneData
extends RefCounted
## Eine Szene: eine Karte aus der Bibliothek plus alles, was darauf steht.
## Der Nebel liegt als Bild daneben (siehe Library.fog_path).

var id := ""
var name := "Szene"
var map_id := ""
var grid_visible := true
var auto_reveal := true
var tokens: Array[TokenData] = []


func to_dict() -> Dictionary:
	var token_dicts: Array = []
	for token in tokens:
		token_dicts.append(token.to_dict())
	return {
		"id": id,
		"name": name,
		"map_id": map_id,
		"grid_visible": grid_visible,
		"auto_reveal": auto_reveal,
		"tokens": token_dicts,
	}


static func from_dict(d: Dictionary) -> SceneData:
	var scene := SceneData.new()
	scene.id = d.get("id", "")
	scene.name = d.get("name", "Szene")
	scene.map_id = d.get("map_id", "")
	scene.grid_visible = d.get("grid_visible", true)
	scene.auto_reveal = d.get("auto_reveal", true)
	for token_dict: Variant in d.get("tokens", []):
		if token_dict is Dictionary:
			scene.tokens.append(TokenData.from_dict(token_dict))
	return scene
