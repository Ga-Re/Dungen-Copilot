class_name TokenData
extends RefCounted
## Eine Figur in einer Szene. Später verweist sie auf einen Spielercharakter oder NSC.

var id := ""
var name := "?"
var color := Color.GRAY
## Position in Karten-Pixeln.
var position := Vector2.ZERO
var is_pc := false
## Nur für den DM sichtbar.
var dm_only := false


func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"color": color.to_html(),
		"position": JsonIO.from_vec(position),
		"is_pc": is_pc,
		"dm_only": dm_only,
	}


static func from_dict(d: Dictionary) -> TokenData:
	var token := TokenData.new()
	token.id = d.get("id", "")
	token.name = d.get("name", "?")
	token.color = Color.from_string(d.get("color", ""), Color.GRAY)
	token.position = JsonIO.to_vec(d.get("position"), Vector2.ZERO)
	token.is_pc = d.get("is_pc", false)
	token.dm_only = d.get("dm_only", false)
	return token
