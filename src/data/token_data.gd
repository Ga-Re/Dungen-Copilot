class_name TokenData
extends RefCounted
## Eine Figur in einer Szene. Sie kann auf einen Spielercharakter oder eine Kreatur verweisen;
## Werte wie Trefferpunkte gehören aber der Figur selbst (fünf Goblins = fünf Figuren).

var id := ""
var name := "?"
var color := Color.GRAY
## Position in Karten-Pixeln.
var position := Vector2.ZERO
var is_pc := false
## Nur für den DM sichtbar.
var dm_only := false
## Durchmesser in Feldern (1 = mittelgroß, 2 = groß, 3 = riesig …).
var size_cells := 1.0
## "character" oder "creature" plus ID, wenn die Figur aus einem Bogen stammt.
var ref_kind := ""
var ref_id := ""
## Asset-ID eines Bildes für die Figur (leer = Farbscheibe mit Anfangsbuchstabe).
var image := ""
var hp := 0
var hp_max := 0
var ac := 0
var initiative_bonus := 0
var conditions: PackedStringArray = []
## Eigene Sichtweite in Feldern (0 = Vorgabe der Szene).
var vision_cells := 0.0
## Dunkelsicht in Feldern (wirkt in dunklen Szenen).
var darkvision_cells := 0.0
## Getragenes Licht (z. B. Fackel): Radius in Feldern, 0 = keines.
var light_cells := 0.0
var light_color := Color(1.0, 0.82, 0.55)
var notes := ""


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "color": color.to_html(), "position": JsonIO.from_vec(position),
		"is_pc": is_pc, "dm_only": dm_only, "size_cells": size_cells,
		"ref_kind": ref_kind, "ref_id": ref_id, "image": image,
		"hp": hp, "hp_max": hp_max, "ac": ac, "initiative_bonus": initiative_bonus,
		"conditions": Array(conditions), "vision_cells": vision_cells,
		"darkvision_cells": darkvision_cells, "light_cells": light_cells,
		"light_color": light_color.to_html(), "notes": notes,
	}


static func from_dict(d: Dictionary) -> TokenData:
	var token := TokenData.new()
	token.id = d.get("id", "")
	token.name = d.get("name", "?")
	token.color = Color.from_string(d.get("color", ""), Color.GRAY)
	token.position = JsonIO.to_vec(d.get("position"), Vector2.ZERO)
	token.is_pc = d.get("is_pc", false)
	token.dm_only = d.get("dm_only", false)
	token.size_cells = d.get("size_cells", 1.0)
	token.ref_kind = d.get("ref_kind", "")
	token.ref_id = d.get("ref_id", "")
	token.image = d.get("image", "")
	token.hp = int(d.get("hp", 0))
	token.hp_max = int(d.get("hp_max", 0))
	token.ac = int(d.get("ac", 0))
	token.initiative_bonus = int(d.get("initiative_bonus", 0))
	token.conditions = PackedStringArray(d.get("conditions", []))
	token.vision_cells = d.get("vision_cells", 0.0)
	token.darkvision_cells = d.get("darkvision_cells", 0.0)
	token.light_cells = d.get("light_cells", 0.0)
	token.light_color = Color.from_string(d.get("light_color", ""), Color(1.0, 0.82, 0.55))
	token.notes = d.get("notes", "")
	return token
