extends ScrollContainer
## Eigenschaften der Auswahl: Figur, Objekt – oder, wenn nichts gewählt ist, die Szene selbst.

var workspace: Workspace

var _box: VBoxContainer
var _target: Variant
var _built_for := ""


func _init(p_workspace: Workspace) -> void:
	workspace = p_workspace
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box = Ui.vbox(6)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := Ui.padded(_box)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(margin)


func _scene() -> MapScene:
	return workspace.call("preview_scene")


## Baut das Formular für die aktuelle Auswahl neu auf.
func show_target(target: Variant) -> void:
	_target = target
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if _scene() == null:
		_box.add_child(Ui.hint("Keine Szene geöffnet. Lege unter „Kampagnen“ eine Session mit Szenen an oder ziehe ein Kartenbild ins Fenster."))
	elif target is Token:
		_build_token(target)
	elif target is PlacedObject:
		_build_object(target)
	else:
		_build_scene()


## Aktualisiert nur, wenn sich das Ziel nicht geändert hat (z. B. nach TP-Änderung in der Initiative).
func refresh() -> void:
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focus and is_ancestor_of(focus):
		return
	show_target(_target if is_instance_valid(_target) else null)


# --- Figur ----------------------------------------------------------------------------------

func _build_token(token: Token) -> void:
	var d := token.data
	var scene := _scene()
	var apply := func() -> void: scene.token_changed(token)
	_box.add_child(Ui.section("Figur"))

	var name_edit := Ui.line_edit()
	name_edit.text = d.name
	var commit_name := func() -> void:
		var text := name_edit.text.strip_edges()
		if not text.is_empty() and text != d.name:
			scene.checkpoint()
			d.name = text
			apply.call()
	name_edit.text_submitted.connect(func(_t: String) -> void: commit_name.call())
	name_edit.focus_exited.connect(commit_name)
	_box.add_child(Ui.row("Name", name_edit))

	var kind := Ui.option(["Gegner / NSC", "Spielerfigur"], func(index: int) -> void:
		scene.checkpoint()
		d.is_pc = index == 1
		apply.call())
	kind.select(1 if d.is_pc else 0)
	_box.add_child(Ui.row("Art", kind))

	var color := ColorPickerButton.new()
	color.color = d.color
	color.edit_alpha = false
	color.custom_minimum_size.y = 26
	color.popup_closed.connect(func() -> void:
		scene.checkpoint()
		d.color = color.color
		apply.call())
	_box.add_child(Ui.row("Farbe", color))

	var images: Array = [{"id": "", "name": "Keines (Farbscheibe)"}]
	for asset: Dictionary in Library.assets.sorted():
		if asset.get("kind", "") == "image":
			images.append(asset)
	var image := Ui.option(images.map(func(a: Dictionary) -> String: return a["name"]), func(index: int) -> void:
		scene.checkpoint()
		d.image = images[index]["id"]
		apply.call())
	for i in images.size():
		if images[i]["id"] == d.image:
			image.select(i)
	_box.add_child(Ui.row("Bild", image))

	_box.add_child(Ui.row("Größe", _spin(d.size_cells, 0.5, 6, 0.5, " Felder", func(v: float) -> void:
		d.size_cells = v
		# Mit der Größe ändert sich, wo die Figur einrastet (Feldmitte oder Kreuzung).
		if workspace.get("_view").snap_enabled:
			token.position = scene.snap(token.position, v)
			scene.notify_token_moved(token)
		apply.call())))
	var only_dm := Ui.check("Nur für den DM sichtbar", func(on: bool) -> void:
		scene.checkpoint()
		d.dm_only = on
		apply.call())
	only_dm.set_pressed_no_signal(d.dm_only)
	_box.add_child(only_dm)

	_box.add_child(Ui.section("Kampfwerte"))
	var hp_row := Ui.hbox(4)
	hp_row.add_child(_spin(d.hp, 0, 9999, 1, "", func(v: float) -> void:
		d.hp = int(v)
		apply.call()))
	hp_row.add_child(Ui.label("von", "Dim"))
	hp_row.add_child(_spin(d.hp_max, 0, 9999, 1, "", func(v: float) -> void:
		d.hp_max = int(v)
		apply.call()))
	for child in hp_row.get_children():
		if child is SpinBox:
			child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(Ui.row("Trefferpunkte", hp_row))
	_box.add_child(Ui.row("Rüstungsklasse", _spin(d.ac, 0, 40, 1, "", func(v: float) -> void:
		d.ac = int(v)
		apply.call())))
	_box.add_child(Ui.row("Initiative-Bonus", _spin(d.initiative_bonus, -10, 20, 1, "", func(v: float) -> void:
		d.initiative_bonus = int(v)
		apply.call())))

	var conditions := MenuButton.new()
	conditions.text = ", ".join(d.conditions) if not d.conditions.is_empty() else "Keine"
	conditions.flat = false
	conditions.clip_text = true
	conditions.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var popup := conditions.get_popup()
	popup.hide_on_checkable_item_selection = false
	for condition: String in Rules.CONDITIONS:
		popup.add_check_item(condition)
		popup.set_item_checked(popup.item_count - 1, condition in d.conditions)
	popup.index_pressed.connect(func(index: int) -> void:
		scene.checkpoint()
		var condition: String = Rules.CONDITIONS[index]
		var list := Array(d.conditions)
		if condition in list:
			list.erase(condition)
		else:
			list.append(condition)
		d.conditions = PackedStringArray(list)
		popup.set_item_checked(index, condition in list)
		conditions.text = ", ".join(d.conditions) if not d.conditions.is_empty() else "Keine"
		apply.call())
	_box.add_child(Ui.row("Zustände", conditions))

	_box.add_child(Ui.section("Sicht und Licht"))
	var vision := _spin(d.vision_cells, 0, 120, 0.5, " Felder", func(v: float) -> void:
		d.vision_cells = v
		apply.call())
	vision.tooltip_text = "0 = Sichtweite der Szene verwenden"
	_box.add_child(Ui.row("Sichtweite", vision))
	var dark := _spin(d.darkvision_cells, 0, 60, 1, " Felder", func(v: float) -> void:
		d.darkvision_cells = v
		apply.call())
	dark.tooltip_text = "Wirkt in dunklen Szenen: So weit sieht die Figur ohne Licht. 12 Felder = 60 ft."
	_box.add_child(Ui.row("Dunkelsicht", dark))
	var light := _spin(d.light_cells, 0, 60, 1, " Felder", func(v: float) -> void:
		d.light_cells = v
		apply.call())
	light.tooltip_text = "Getragenes Licht, z. B. Fackel = 8 Felder (40 ft). 0 = kein Licht."
	_box.add_child(Ui.row("Lichtradius", light))
	var light_color := ColorPickerButton.new()
	light_color.color = d.light_color
	light_color.edit_alpha = false
	light_color.custom_minimum_size.y = 26
	light_color.popup_closed.connect(func() -> void:
		d.light_color = light_color.color
		apply.call())
	_box.add_child(Ui.row("Lichtfarbe", light_color))

	_box.add_child(Ui.section("Notizen"))
	var notes := TextEdit.new()
	notes.text = d.notes
	notes.custom_minimum_size.y = 70
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.focus_exited.connect(func() -> void:
		if notes.text != d.notes:
			d.notes = notes.text
			scene.touch())
	_box.add_child(notes)

	var actions := Ui.hbox(6)
	_box.add_child(actions)
	if d.ref_kind == "creature" and not Library.creature(d.ref_id).is_empty():
		actions.add_child(Ui.button("Wertekasten", func() -> void:
			CreatureText.open_window(workspace, Library.creature(d.ref_id)), "scroll"))
	elif d.ref_kind == "character" and Library.characters.has(d.ref_id):
		actions.add_child(Ui.button("Charakterbogen", func() -> void:
			workspace.shell.show_workspace("players")
			workspace.shell.workspace("players").call("select_id", d.ref_id), "user"))
	actions.add_child(Ui.spacer())
	actions.add_child(Ui.button("Löschen", func() -> void: workspace.call("delete_selection"), "trash", "Danger"))


# --- Objekt ---------------------------------------------------------------------------------

func _build_object(object: PlacedObject) -> void:
	var d := object.data
	var scene := _scene()
	var apply := func() -> void: scene.object_changed(object)
	_box.add_child(Ui.section("Objekt"))
	if object.asset.is_empty():
		_box.add_child(Ui.hint("Das Asset dieses Objekts wurde aus der Bibliothek gelöscht."))
	else:
		_box.add_child(Ui.row("Asset", Ui.label(object.asset.get("name", ""))))
	_box.add_child(Ui.row("Breite", _spin(d.width_cells, 0.1, 80, 0.1, " Felder", func(v: float) -> void:
		d.width_cells = v
		apply.call())))
	_box.add_child(Ui.row("Drehung", _spin(d.rotation, 0, 359, 1, " °", func(v: float) -> void:
		d.rotation = v
		apply.call())))
	for entry: Array in [["Spiegeln", "flip_h"], ["Über den Figuren (z. B. Baumkrone)", "above_tokens"], ["Nur für den DM sichtbar", "dm_only"]]:
		var key: String = entry[1]
		var box := Ui.check(entry[0], func(on: bool) -> void:
			scene.checkpoint()
			d.set(key, on)
			apply.call())
		box.set_pressed_no_signal(d.get(key))
		_box.add_child(box)
	if not object.visual.lights.is_empty() or not object.visual.sounds.is_empty():
		var facts: Array[String] = []
		if not object.visual.lights.is_empty():
			facts.append("Lichtquelle")
		if not object.visual.sounds.is_empty():
			facts.append("Klangquelle (hörbar, solange die Szene auf dem TV läuft)")
		_box.add_child(Ui.hint(" · ".join(facts)))
	_box.add_child(Ui.hint("Ziehen verschiebt, R dreht um 45°, Entf löscht. Licht und Klang stellst du im Arbeitsbereich „Assets“ ein."))
	var actions := Ui.hbox(6)
	_box.add_child(actions)
	actions.add_child(Ui.spacer())
	actions.add_child(Ui.button("Löschen", func() -> void: workspace.call("delete_selection"), "trash", "Danger"))


# --- Szene ----------------------------------------------------------------------------------

func _build_scene() -> void:
	var scene := _scene()
	var d := scene.data
	_box.add_child(Ui.section("Szene"))
	_box.add_child(Ui.row("Name", Ui.label(d.name)))
	var map := Library.get_map(d.map_id)
	_box.add_child(Ui.row("Karte", Ui.label(map.name if map else "fehlt")))
	var cells := scene.map_size / scene.cell_px
	_box.add_child(Ui.row("Größe", Ui.label("%d × %d Felder" % [roundi(cells.x), roundi(cells.y)])))
	_box.add_child(Ui.row("Inhalt", Ui.label("%d Figuren · %d Objekte · %d Wände · %d Türen" % [
		d.tokens.size(), d.objects.size(), d.walls.size() + d.cliffs.size(), d.doors.size()])))

	_box.add_child(Ui.section("Sicht"))
	var vision := Ui.spin(1, 120, 0.5, " Felder", func(v: float) -> void: scene.set_vision_cells(v))
	vision.set_value_no_signal(d.vision_cells)
	vision.tooltip_text = "Wie weit Spielerfiguren in dieser Szene sehen (wenn die Figur keine eigene Sichtweite hat)."
	_box.add_child(Ui.row("Sichtweite", vision))
	_box.add_child(Ui.hint("Dynamische Sicht, Dunkelheit und Wetter schaltest du im Ribbon unter „Aufbau“."))

	if d.weather != "":
		var strength := HSlider.new()
		strength.min_value = 0.1
		strength.max_value = 1.0
		strength.step = 0.05
		strength.value = d.weather_strength
		strength.value_changed.connect(func(v: float) -> void: scene.set_weather(d.weather, v))
		_box.add_child(Ui.row("Wetterstärke", strength))

	_box.add_child(Ui.section("Notizen zur Szene"))
	var notes := TextEdit.new()
	notes.text = d.notes
	notes.custom_minimum_size.y = 120
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.placeholder_text = "Vorlesetext, Fallen, Schätze, was hier passieren soll …"
	notes.focus_exited.connect(func() -> void:
		if notes.text != d.notes:
			d.notes = notes.text
			Library.touch_scene(scene.campaign, d))
	_box.add_child(notes)


func _spin(value: float, minimum: float, maximum: float, step: float, suffix: String, on_changed: Callable) -> SpinBox:
	var scene := _scene()
	var s := Ui.spin(minimum, maximum, step, suffix)
	s.set_value_no_signal(value)
	s.value_changed.connect(func(v: float) -> void:
		scene.checkpoint()
		on_changed.call(v))
	return s
