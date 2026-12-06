class_name DemoContent
extends Object
## Legt beim allerersten Start eine Beispielkampagne an, damit die App nicht leer ist.

const PC_COLORS: Array[Color] = [
	Color(0.25, 0.5, 0.85), Color(0.3, 0.65, 0.4), Color(0.6, 0.4, 0.8), Color(0.85, 0.55, 0.2),
]
const FOE_COLOR := Color(0.75, 0.22, 0.2)
const PARTY: Array[String] = ["Thorin", "Lyra", "Mira", "Kael"]
const PARTY_OFFSETS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(-1, 1)]

const SCENES := [
	{
		"name": "Waldlichtung am Fluss", "cells": Vector2i(40, 30), "party": Vector2i(8, 14),
		"params": {"color_a": "#29451f", "color_b": "#5c6b33", "water_color": "#1a4d73", "water_level": 0.37, "seed": 3.0},
		"foes": [["Goblin", Vector2i(14, 13), false], ["Goblin", Vector2i(26, 18), false], ["Hinterhalt", Vector2i(12, 17), true]],
	},
	{
		"name": "Tropfsteinhöhle", "cells": Vector2i(36, 36), "party": Vector2i(18, 30),
		"params": {"color_a": "#262429", "color_b": "#5c544f", "water_color": "#144047", "water_level": 0.33, "seed": 11.0},
		"foes": [["Oger", Vector2i(18, 10), false]],
	},
	{
		"name": "Lavafeld", "cells": Vector2i(48, 27), "party": Vector2i(5, 13),
		"params": {"color_a": "#1f1a1a", "color_b": "#4d382e", "water_color": "#f2590d", "water_level": 0.4, "seed": 23.0},
		"foes": [],
	},
]


static func seed(library: Node) -> void:
	var campaign: CampaignData = library.create_campaign("Beispielkampagne")
	var session: SessionData = library.create_session(campaign, "Session 1")
	for config: Dictionary in SCENES:
		var map := MapEntry.new()
		map.name = config["name"]
		map.kind = MapEntry.KIND_PROCEDURAL
		map.size = Vector2(config["cells"]) * map.cell_px
		map.params = config["params"]
		library.add_map(map)

		var scene: SceneData = library.create_scene(campaign, session, map, map.name)
		for i in PARTY.size():
			scene.tokens.append(_token(PARTY[i], PC_COLORS[i], config["party"] + PARTY_OFFSETS[i], map.cell_px, true, false))
		for foe: Array in config["foes"]:
			scene.tokens.append(_token(foe[0], FOE_COLOR, foe[1], map.cell_px, false, foe[2]))
	library.flush()


static func _token(token_name: String, color: Color, cell: Vector2i, cell_px: float, is_pc: bool, dm_only: bool) -> TokenData:
	var token := TokenData.new()
	token.id = "%08x%08x" % [randi(), randi()]
	token.name = token_name
	token.color = color
	token.position = (Vector2(cell) + Vector2(0.5, 0.5)) * cell_px
	token.is_pc = is_pc
	token.dm_only = dm_only
	return token
