extends VBoxContainer
## Kampfreihenfolge der Szene: Initiative würfeln, Züge durchschalten, Trefferpunkte führen.
##
## Die Reihenfolge liegt in SceneData.initiative und wird mit der Szene gespeichert.
## In die Spalten „Ini" und „TP" kann man direkt schreiben; bei TP auch „-7" oder „+5".

var workspace: Workspace

var _tree: Tree
var _round: Label
var _filling := false


func _init(p_workspace: Workspace) -> void:
	workspace = p_workspace
	add_theme_constant_override("separation", 0)
	var bar := Ui.flow(4)
	add_child(Ui.padded(bar, 6))
	bar.add_child(Ui.button("Alle würfeln", roll_all, "dice"))
	var add := Ui.button("Auswahl dazu", add_selected, "plus")
	add.tooltip_text = "Die auf der Karte gewählte Figur in die Reihenfolge aufnehmen"
	bar.add_child(add)
	bar.add_child(Ui.icon_button("prev", "Vorheriger Zug", step.bind(-1)))
	var next := Ui.button("Nächster Zug", step.bind(1), "next", "Primary")
	bar.add_child(next)
	_round = Ui.label("", "Dim")
	bar.add_child(_round)
	bar.add_child(Ui.spacer())
	bar.add_child(Ui.icon_button("trash", "Kampf beenden und Reihenfolge leeren", clear_order))

	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.custom_minimum_size.y = 80
	_tree.columns = 5
	_tree.hide_root = true
	_tree.column_titles_visible = true
	for column: Array in [[0, "Ini", 56], [2, "TP", 90], [3, "RK", 48]]:
		_tree.set_column_title(column[0], column[1])
		_tree.set_column_expand(column[0], false)
		_tree.set_column_custom_minimum_width(column[0], column[2])
	_tree.set_column_title(1, "Figur")
	_tree.set_column_title(4, "Zustände")
	_tree.set_column_expand_ratio(1, 2)
	_tree.set_column_expand_ratio(4, 2)
	_tree.item_edited.connect(_on_edited)
	_tree.item_selected.connect(_on_selected)
	add_child(_tree)


func _scene() -> MapScene:
	return workspace.call("preview_scene")


func _order() -> Array:
	var scene := _scene()
	if scene == null:
		return []
	if not scene.data.initiative.has("order"):
		scene.data.initiative = {"round": 1, "turn": 0, "order": []}
	return scene.data.initiative["order"]


func refresh() -> void:
	_filling = true
	_tree.clear()
	var root := _tree.create_item()
	var scene := _scene()
	_round.text = ""
	if scene:
		var order := _order()
		var turn := int(scene.data.initiative.get("turn", 0))
		if not order.is_empty():
			_round.text = "  Runde %d" % int(scene.data.initiative.get("round", 1))
		for i in order.size():
			var token := scene.token_by_id(order[i].get("token", ""))
			if token == null:
				continue
			var d := token.data
			var item := _tree.create_item(root)
			item.set_metadata(0, d.id)
			item.set_text(0, str(int(order[i].get("value", 0))))
			item.set_editable(0, true)
			item.set_text(1, d.name)
			item.set_icon(1, Icons.get_icon("user" if d.is_pc else "skull"))
			item.set_icon_max_width(1, 16)
			item.set_icon_modulate(1, Look.c("sel") if d.is_pc else Look.c("crit"))
			item.set_text(2, "%d / %d" % [d.hp, d.hp_max] if d.hp_max > 0 else "–")
			item.set_editable(2, true)
			item.set_tooltip_text(2, "Neuen Wert eintragen oder „-7“ / „+5“ für Schaden und Heilung")
			item.set_text(3, str(d.ac) if d.ac > 0 else "–")
			item.set_text(4, ", ".join(d.conditions))
			if d.hp_max > 0 and d.hp <= 0:
				item.set_custom_color(1, Look.c("fg_faint"))
			if i == turn:
				for column in 5:
					item.set_custom_bg_color(column, Look.c("accent_soft"))
		scene.refresh_turn_marker()
	_filling = false


## Würfelt Initiative für alle Figuren der Szene (W20 + Bonus) und beginnt Runde 1.
func roll_all() -> void:
	var scene := _scene()
	if scene == null:
		return
	scene.checkpoint()
	var order: Array = []
	for token: Token in scene.tokens.get_children():
		if token.data.dm_only and not token.data.is_pc and token.data.hp_max == 0:
			continue
		order.append({"token": token.data.id, "value": randi_range(1, 20) + token.data.initiative_bonus,
				"bonus": token.data.initiative_bonus})
	_sort(order)
	scene.data.initiative = {"round": 1, "turn": 0, "order": order}
	scene.touch()
	workspace.say("Initiative gewürfelt: %d Figuren, Runde 1 beginnt." % order.size())
	refresh()


func add_selected() -> void:
	var scene := _scene()
	var token: Token = workspace.call("selected_token")
	if scene == null or token == null:
		workspace.say("Erst eine Figur auf der Karte auswählen.")
		return
	var order := _order()
	for entry: Dictionary in order:
		if entry.get("token", "") == token.data.id:
			return
	scene.checkpoint()
	order.append({"token": token.data.id, "value": randi_range(1, 20) + token.data.initiative_bonus,
			"bonus": token.data.initiative_bonus})
	scene.touch()
	refresh()


func step(direction: int) -> void:
	var scene := _scene()
	var order := _order()
	if scene == null or order.is_empty():
		return
	var turn := int(scene.data.initiative.get("turn", 0)) + direction
	var round_number := int(scene.data.initiative.get("round", 1))
	if turn >= order.size():
		turn = 0
		round_number += 1
	elif turn < 0:
		if round_number <= 1:
			return
		turn = order.size() - 1
		round_number -= 1
	scene.data.initiative["turn"] = turn
	scene.data.initiative["round"] = round_number
	scene.touch()
	refresh()
	var token := scene.token_by_id(order[turn].get("token", ""))
	if token:
		workspace.say("Runde %d: %s ist am Zug." % [round_number, token.data.name])


func clear_order() -> void:
	var scene := _scene()
	if scene == null:
		return
	scene.checkpoint()
	scene.data.initiative = {}
	scene.touch()
	refresh()


func _sort(order: Array) -> void:
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["value"]) != int(b["value"]):
			return int(a["value"]) > int(b["value"])
		return int(a.get("bonus", 0)) > int(b.get("bonus", 0)))


func _on_selected() -> void:
	var scene := _scene()
	var item := _tree.get_selected()
	if scene and item and not _filling:
		workspace.call("select_token", scene.token_by_id(item.get_metadata(0)))


func _on_edited() -> void:
	if _filling:
		return
	var scene := _scene()
	var item := _tree.get_edited()
	var token := scene.token_by_id(item.get_metadata(0)) if scene else null
	if token == null:
		return
	scene.checkpoint()
	if _tree.get_edited_column() == 0:
		var order := _order()
		var current_id: String = order[int(scene.data.initiative.get("turn", 0))].get("token", "") if not order.is_empty() else ""
		for entry: Dictionary in order:
			if entry.get("token", "") == token.data.id:
				entry["value"] = int(item.get_text(0))
		_sort(order)
		for i in order.size():
			if order[i].get("token", "") == current_id:
				scene.data.initiative["turn"] = i
	else:
		var text := item.get_text(2).split("/")[0].strip_edges()
		if text.begins_with("+") or text.begins_with("-"):
			token.data.hp = token.data.hp + int(text)
		elif text.is_valid_int():
			token.data.hp = int(text)
		if token.data.hp_max > 0:
			token.data.hp = clampi(token.data.hp, 0, token.data.hp_max)
		scene.token_changed(token)
	scene.touch()
	refresh.call_deferred()
