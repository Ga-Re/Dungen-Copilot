class_name DockArea
extends HBoxContainer
## Dock-Bereich eines Arbeitsbereichs: Arbeitsfläche in der Mitte, Panel-Zonen links, rechts, unten.
##
## Links und rechts reichen über die ganze Höhe; die untere Zone liegt zwischen ihnen unter der
## Arbeitsfläche. Die Seitenzonen bestehen aus beliebig vielen Spalten nebeneinander, jede Spalte
## stapelt Panels. Spalten und die untere Zone lassen sich an ihrem Rand in der Größe ziehen,
## Zonen auf eine schmale Leiste einklappen. Fährt die Maus dort über ein Symbol, fährt das Panel
## vorübergehend aus; ein Klick klappt die Zone wieder auf.
## Panels lassen sich einklappen, über das Menü „Fenster" ausblenden und in ein eigenes Fenster
## lösen (das auch auf einen anderen Bildschirm darf). Am Kopf gezogen wandert ein Panel an eine
## andere Stelle, in eine andere Spalte oder Zone oder als neue Spalte neben eine vorhandene; das
## gilt auch für gelöste Panels. Außerhalb der Zonen losgelassen wird es ein Fenster.
## Die Anordnung merkt sich das Gerät.

const ZONES := ["left", "right", "bottom"]
const DEFAULT_SIZE := {"left": 270.0, "right": 330.0, "bottom": 230.0}
## So breit ist der Randstreifen, der beim Ziehen eine leere oder eingeklappte Zone anbietet.
const EDGE_BAND := 90.0
## So breit ist der Rand einer Spalte, an dem beim Ziehen eine neue Spalte daneben entsteht.
const COLUMN_BAND := 48.0
const MIN_SIZE := {"left": 180.0, "right": 220.0, "bottom": 120.0}
## So viel bleibt der Arbeitsfläche mindestens, egal wie viele Spalten angedockt sind.
const MIN_CENTER := Vector2(260, 160)
const MIN_COLUMN := 110.0

var layout_id := ""
## Startgrößen der Zonen; der Arbeitsbereich darf sie vor set_panels überschreiben.
var default_sizes: Dictionary = DEFAULT_SIZE.duplicate()
## Panel-ID -> DockPanel
var panels: Dictionary = {}

var _zones: Dictionary = {}  # Name -> _Zone
var _center_holder: Control
var _center_column: VBoxContainer
var _state: Dictionary = {}
var _marker: _DropMarker
var _target: Dictionary = {}
## Ausgefahrenes Panel einer eingeklappten Leiste: Ausschnitt, darin die gleitende Fläche.
var _fly_clip: Control
var _fly_frame: PanelContainer
var _fly_box: VBoxContainer
var _fly_panel: DockPanel
var _fly_away := 0.0
var _fly_tween: Tween
var _fly_hidden := Vector2.ZERO
var _fly_edge: _FlyEdge


func _init() -> void:
	add_theme_constant_override("separation", 0)
	for zone_name: String in ZONES:
		var zone := _Zone.new()
		zone.setup(self, zone_name)
		_zones[zone_name] = zone

	var left: _Zone = _zones["left"]
	var right: _Zone = _zones["right"]
	var bottom: _Zone = _zones["bottom"]
	add_child(left.strip)
	add_child(left)
	_center_column = VBoxContainer.new()
	_center_column.add_theme_constant_override("separation", 0)
	_center_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_center_column)
	_center_holder = PanelContainer.new()
	_center_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center_holder.clip_contents = true
	_center_column.add_child(_center_holder)
	_center_column.add_child(bottom.columns[0].splitter)
	_center_column.add_child(bottom)
	_center_column.add_child(bottom.strip)
	add_child(right)
	add_child(right.strip)
	visibility_changed.connect(_on_visibility_changed)
	_marker = _DropMarker.new()
	_marker.top_level = true
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.z_index = 100
	_marker.visible = false
	add_child(_marker)
	_fly_clip = Control.new()
	_fly_clip.top_level = true
	_fly_clip.clip_contents = true
	_fly_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_clip.z_index = 50
	_fly_clip.visible = false
	add_child(_fly_clip)
	_fly_frame = PanelContainer.new()
	_fly_frame.add_theme_stylebox_override("panel", Look.box(Look.c("panel"), Look.c("line"), 0, 1, 1))
	_fly_clip.add_child(_fly_frame)
	_fly_box = VBoxContainer.new()
	_fly_box.add_theme_constant_override("separation", 0)
	_fly_frame.add_child(_fly_box)
	_fly_edge = _FlyEdge.new()
	_fly_edge.dock = self
	_fly_clip.add_child(_fly_edge)


## Passt die Spalten ein: Reicht der Platz nicht für alle gewünschten Breiten, schrumpfen sie
## anteilig, damit die Arbeitsfläche sichtbar bleibt. Die gewünschten Breiten bleiben gemerkt.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_watch_flyout(delta)
	var room := get_parent_area_size()
	var wanted := 0.0
	var fixed := MIN_CENTER.x
	var side: Array[_Column] = []
	for zone_name: String in ["left", "right"]:
		var zone: _Zone = _zones[zone_name]
		if zone.strip.visible:
			fixed += zone.strip.get_combined_minimum_size().x
		if not zone.visible:
			continue
		for column in zone.columns:
			if column.visible:
				side.append(column)
				wanted += column.extent
				fixed += 5.0
	var scale_x := clampf((room.x - fixed) / maxf(wanted, 1.0), 0.0, 1.0)
	for column in side:
		var width := maxf(MIN_COLUMN, floorf(column.extent * scale_x))
		if column.custom_minimum_size.x != width:
			column.custom_minimum_size.x = width
	var bottom: _Column = (_zones["bottom"] as _Zone).columns[0]
	var height := maxf(MIN_COLUMN, minf(bottom.extent, room.y - MIN_CENTER.y))
	if bottom.custom_minimum_size.y != height:
		bottom.custom_minimum_size.y = height


func set_center(center: Control) -> void:
	_center_holder.add_theme_stylebox_override("panel", Look.box(Look.c("canvas"), Color.TRANSPARENT, 0))
	_center_holder.add_child(center)


func set_panels(specs: Array) -> void:
	var saved: Dictionary = Library.get_setting("layout", {})
	_state = saved.get(layout_id, {}).duplicate(true)
	var saved_panels: Dictionary = _state.get("panels", {})
	# Spalten in gespeicherter Zahl und Breite anlegen; leere fallen danach wieder weg.
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		var zone_state: Dictionary = _state.get("zones", {}).get(zone_name, {})
		var sizes: Array = zone_state.get("cols", [zone_state.get("size", default_sizes[zone_name])])
		for i in sizes.size():
			zone.column(i).set_extent(float(sizes[i]))
	var ordered := specs.duplicate()
	for i in ordered.size():
		ordered[i]["_index"] = i
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa: float = saved_panels.get(a["id"], {}).get("order", a["_index"])
		var ob: float = saved_panels.get(b["id"], {}).get("order", b["_index"])
		return oa < ob if oa != ob else a["_index"] < b["_index"])
	for spec: Dictionary in ordered:
		var panel := DockPanel.new()
		panel.setup(self, spec)
		panels[panel.id] = panel
		var panel_state: Dictionary = saved_panels.get(panel.id, {})
		var zone_name: String = panel_state.get("zone", spec.get("zone", "right"))
		if not _zones.has(zone_name):
			zone_name = spec.get("zone", "right")
		(_zones[zone_name] as _Zone).add_panel(panel, int(panel_state.get("col", 0)))
		panel.set_collapsed(panel_state.get("collapsed", spec.get("collapsed", false)), false)
		panel.set_shown(not panel_state.get("hidden", false), false)
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		zone.prune()
		zone.set_collapsed(_state.get("zones", {}).get(zone_name, {}).get("collapsed", false))


## Holt ein Panel nach vorn: blendet es ein, klappt Zone und Panel auf.
func reveal(panel_id: String) -> void:
	var panel: DockPanel = panels.get(panel_id)
	if panel == null:
		return
	close_flyout()
	panel.set_shown(true)
	panel.set_collapsed(false)
	if panel.window:
		panel.window.grab_focus()
	else:
		panel.zone.set_collapsed(false)
		save_state()


func save_state() -> void:
	if layout_id.is_empty():
		return
	var panel_states := {}
	for panel: DockPanel in panels.values():
		panel_states[panel.id] = {"collapsed": panel.collapsed, "hidden": not panel.shown,
				"zone": panel.zone.zone_name, "col": panel.zone.columns.find(panel.get_parent()),
				"order": panel.get_index()}
	var zone_states := {}
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		zone_states[zone_name] = {"collapsed": zone.collapsed,
				"cols": zone.columns.map(func(c: _Column) -> float: return c.extent)}
	var all: Dictionary = Library.get_setting("layout", {}).duplicate(true)
	all[layout_id] = {"panels": panel_states, "zones": zone_states}
	Library.set_setting("layout", all)


func reset_layout() -> void:
	close_flyout()
	var specs: Array = panels.values().map(func(p: DockPanel) -> Dictionary: return p.spec)
	specs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["_index"] < b["_index"])
	# Erst alles in je eine frische Spalte, dann fallen die alten weg.
	var fresh := {}
	for spec: Dictionary in specs:
		var panel: DockPanel = panels[spec["id"]]
		panel.dock_back()
		var zone_name: String = spec.get("zone", "right")
		var zone: _Zone = _zones[zone_name]
		if not fresh.has(zone_name):
			fresh[zone_name] = zone.columns[0] if not zone.vertical else zone.insert_column(zone.columns.size())
		_put(panel, fresh[zone_name], -1)
		panel.set_shown(true, false)
		panel.set_collapsed(panel.spec.get("collapsed", false), false)
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		zone.prune()
		for column in zone.columns:
			column.set_extent(default_sizes[zone_name])
		zone.set_collapsed(false)
	save_state()


# --- Panels verschieben ------------------------------------------------------------------------

## Legt ein Panel in die Spalte `col` einer Zone, an die Stelle `index` dort (-1 = ans Ende).
## Mit `new_col` entsteht an der Stelle `col` eine neue Spalte.
func move_panel(panel: DockPanel, zone_name: String, col: int, index: int, new_col := false, save := true) -> void:
	var target: _Zone = _zones[zone_name]
	var column: _Column = target.insert_column(col) if new_col and target.vertical else target.column(maxi(col, 0))
	if panel.get_parent() == column and index > panel.get_index():
		index -= 1
	_put(panel, column, index)
	for zone: _Zone in _zones.values():
		zone.prune()
	target.set_collapsed(false)
	if save:
		save_state()


func _put(panel: DockPanel, column: _Column, index: int) -> void:
	panel.get_parent().remove_child(panel)
	panel.strip_button.get_parent().remove_child(panel.strip_button)
	column.zone.adopt(panel, column, index)
	panel.set_collapsed(panel.collapsed, false)


## Wohin das Panel fiele: {"zone", "col", "index", "new_col", "rect", "area"} oder leer.
func _find_target(at: Vector2) -> Dictionary:
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		if not zone.visible or not zone.get_global_rect().has_point(at):
			continue
		for ci in zone.columns.size():
			var column := zone.columns[ci]
			var rect := column.get_global_rect()
			if not column.visible or not rect.has_point(at):
				continue
			if zone.vertical:
				# Am Rand einer Spalte: neue Spalte daneben.
				var band := minf(COLUMN_BAND, rect.size.x * 0.25)
				if at.x < rect.position.x + band:
					return {"zone": zone_name, "col": ci, "index": -1, "new_col": true, "area": rect,
							"rect": Rect2(rect.position.x - 2.0, rect.position.y, 5.0, rect.size.y)}
				if at.x > rect.end.x - band:
					return {"zone": zone_name, "col": ci + 1, "index": -1, "new_col": true, "area": rect,
							"rect": Rect2(rect.end.x - 3.0, rect.position.y, 5.0, rect.size.y)}
			var index := 0
			var line := rect.position
			for child: DockPanel in column.get_children():
				if not child.visible:
					index += 1
					continue
				var r := child.get_global_rect()
				var before: bool = at.y < r.get_center().y if zone.vertical else at.x < r.get_center().x
				if before:
					line = r.position
					break
				index += 1
				line = r.end
			var mark := Rect2(rect.position.x, line.y - 2.0, rect.size.x, 4.0) if zone.vertical \
					else Rect2(line.x - 2.0, rect.position.y, 4.0, rect.size.y)
			return {"zone": zone_name, "col": ci, "index": index, "new_col": false, "rect": mark, "area": rect}
	# Leere oder eingeklappte Zonen bieten sich als Streifen am Rand an.
	var area := get_global_rect()
	if not area.has_point(at):
		return {}
	var middle := _center_column.get_global_rect()
	var bands := {
		"left": Rect2(area.position, Vector2(EDGE_BAND, area.size.y)),
		"right": Rect2(area.end.x - EDGE_BAND, area.position.y, EDGE_BAND, area.size.y),
		"bottom": Rect2(middle.position.x, middle.end.y - EDGE_BAND, middle.size.x, EDGE_BAND),
	}
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		if not zone.visible and (bands[zone_name] as Rect2).has_point(at):
			return {"zone": zone_name, "col": 0, "index": -1, "new_col": false, "rect": bands[zone_name], "area": bands[zone_name]}
	return {}


func drag_update(panel: DockPanel, at: Vector2) -> void:
	_target = _find_target(at)
	_marker.visible = true
	_marker.position = Vector2.ZERO
	_marker.size = get_viewport_rect().size
	_marker.target = _target
	_marker.title = panel.title
	_marker.floating = panel.window != null
	_marker.pointer = at
	_marker.queue_redraw()


func drag_end(panel: DockPanel, at: Vector2) -> void:
	_target = _find_target(at)
	_marker.visible = false
	close_flyout()
	if not _target.is_empty():
		panel.dock_back()
		move_panel(panel, _target["zone"], _target["col"], _target["index"], _target["new_col"])
	elif panel.window == null:
		# Außerhalb der Zonen losgelassen: eigenes Fenster an dieser Stelle.
		panel.detach(get_window().position + Vector2i((at - Vector2(60, 12)) * get_window().content_scale_factor))


func drag_cancel() -> void:
	_marker.visible = false


# --- Ausfahren aus der eingeklappten Leiste ------------------------------------------------------

## Die Maus liegt auf dem Symbol eines Panels: Ist sein Inhalt gerade nicht zu sehen (Zone oder
## Panel eingeklappt), fährt es neben der Leiste aus, bis die Maus es wieder verlässt.
func hover_panel(panel: DockPanel) -> void:
	if panel == _fly_panel:
		_fly_away = 0.0
		return
	if _marker.visible or panel.window or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var zone: _Zone = panel.zone
	if zone.visible and panel.visible and not panel.collapsed:
		close_flyout()
		return
	close_flyout()
	_fly_panel = panel
	_fly_away = 0.0
	panel.fly_out(_fly_box)
	_place_flyout()
	_fly_frame.position = _fly_hidden
	_fly_clip.visible = true
	_fly_tween = create_tween()
	_fly_tween.tween_property(_fly_frame, "position", Vector2.ZERO, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Legt Lage und Größe des ausgefahrenen Panels fest: neben seiner Leiste, so groß wie seine
## Spalte. Am Rand zur Arbeitsfläche liegt der Griff zum Ändern der Größe.
func _place_flyout() -> void:
	var panel := _fly_panel
	var zone: _Zone = panel.zone
	var area := get_global_rect()
	var strip := zone.strip.get_global_rect()
	var column: _Column = panel.get_parent()
	var rect: Rect2
	const GRIP := 6.0
	match zone.zone_name:
		"left":
			var width := minf(column.extent, area.size.x - strip.size.x - 40.0)
			rect = Rect2(strip.end.x, area.position.y, width, area.size.y)
			_fly_hidden = Vector2(-width, 0)
			_fly_edge.position = Vector2(width - GRIP, 0)
			_fly_edge.size = Vector2(GRIP, rect.size.y)
		"right":
			var width := minf(column.extent, area.size.x - strip.size.x - 40.0)
			rect = Rect2(strip.position.x - width, area.position.y, width, area.size.y)
			_fly_hidden = Vector2(width, 0)
			_fly_edge.position = Vector2.ZERO
			_fly_edge.size = Vector2(GRIP, rect.size.y)
		_:
			var middle := _center_column.get_global_rect()
			var width := minf(middle.size.x, 460.0)
			var height := minf(column.extent, strip.position.y - area.position.y - 40.0)
			var x := clampf(panel.strip_button.global_position.x - 8.0, middle.position.x, middle.end.x - width)
			rect = Rect2(x, strip.position.y - height, width, height)
			_fly_hidden = Vector2(0, height)
			_fly_edge.position = Vector2.ZERO
			_fly_edge.size = Vector2(rect.size.x, GRIP)
	_fly_edge.vertical = zone.vertical
	_fly_edge.mouse_default_cursor_shape = Control.CURSOR_HSIZE if zone.vertical else Control.CURSOR_VSIZE
	_fly_edge.move_to_front()
	_fly_clip.position = rect.position
	_fly_clip.size = rect.size
	_fly_frame.size = rect.size


## Zieht am Rand des ausgefahrenen Panels: Seine Spalte (und damit das Panel im angedockten
## Zustand) wird um `delta` größer oder kleiner.
func resize_flyout(delta: float, finished: bool) -> void:
	if _fly_panel == null:
		return
	if finished:
		save_state()
		return
	var column: _Column = _fly_panel.get_parent()
	if _fly_panel.zone.zone_name != "left":
		delta = -delta
	column.set_extent(column.extent + delta)
	if _fly_tween:
		_fly_tween.kill()
		_fly_tween = null
	_place_flyout()
	_fly_frame.position = Vector2.ZERO


## Holt das ausgefahrene Panel zurück; `slide` lässt es vorher hineingleiten.
func close_flyout(slide := false) -> void:
	if _fly_panel == null:
		return
	if _fly_tween:
		_fly_tween.kill()
		_fly_tween = null
	if slide:
		_fly_tween = create_tween()
		_fly_tween.tween_property(_fly_frame, "position", _fly_hidden, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_fly_tween.tween_callback(close_flyout)
		return
	_fly_panel.fly_in()
	_fly_panel = null
	_fly_clip.visible = false


func _watch_flyout(delta: float) -> void:
	if _fly_panel == null:
		return
	# Solange gezogen wird oder ein Auswahlmenü des Panels offen ist, bleibt es stehen.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or not get_window().has_focus():
		_fly_away = 0.0
		return
	var at := get_global_mouse_position()
	var zone: _Zone = _fly_panel.zone
	if _fly_clip.get_global_rect().grow(8.0).has_point(at) or zone.strip.get_global_rect().has_point(at):
		_fly_away = 0.0
		return
	_fly_away += delta
	if _fly_away > 0.3 and (_fly_tween == null or not _fly_tween.is_running()):
		close_flyout(true)


func _on_visibility_changed() -> void:
	close_flyout()
	for panel: DockPanel in panels.values():
		if panel.window:
			panel.window.visible = is_visible_in_tree() and panel.shown


## Eine Zone: links und rechts Spalten nebeneinander, unten eine Reihe von Panels. Dazu die
## Einklapp-Leiste mit einem Knopf je Panel.
class _Zone extends PanelContainer:
	var dock: DockArea
	var zone_name := ""
	## True für die Seitenzonen (Spalten, in denen Panels übereinander liegen).
	var vertical := true
	var collapsed := false
	var strip: PanelContainer
	var columns: Array[_Column] = []
	var _row: HBoxContainer
	var _strip_box: BoxContainer
	var _toggle: Button

	func setup(p_dock: DockArea, p_name: String) -> void:
		dock = p_dock
		zone_name = p_name
		vertical = zone_name != "bottom"
		add_theme_stylebox_override("panel", Look.box(Look.c("edge"), Color.TRANSPARENT, 0))
		clip_contents = true
		_row = HBoxContainer.new()
		_row.add_theme_constant_override("separation", 0)
		add_child(_row)

		strip = PanelContainer.new()
		strip.add_theme_stylebox_override("panel", Look.box(Look.c("shell"), Color.TRANSPARENT, 0, 0, 2))
		_strip_box = VBoxContainer.new() if vertical else HBoxContainer.new()
		_strip_box.add_theme_constant_override("separation", 2)
		strip.add_child(_strip_box)
		_toggle = Ui.icon_button("chevron_left", "Zone ein- oder ausklappen", func() -> void:
			set_collapsed(not collapsed)
			dock.save_state())
		_strip_box.add_child(_toggle)
		if not vertical:
			insert_column(0)

	## Liefert die Spalte `index` und legt fehlende an.
	func column(index: int) -> _Column:
		if not vertical:
			return columns[0]
		while columns.size() <= index:
			insert_column(columns.size())
		return columns[index]

	func insert_column(index: int) -> _Column:
		var fresh := _Column.new()
		fresh.zone = self
		fresh.vertical = vertical
		fresh.add_theme_constant_override("separation", 1)
		fresh.clip_contents = true
		fresh.size_flags_horizontal = Control.SIZE_FILL if vertical else Control.SIZE_EXPAND_FILL
		var s := _Splitter.new()
		s.column = fresh
		fresh.splitter = s
		fresh.set_extent(dock.default_sizes[zone_name])
		columns.insert(clampi(index, 0, columns.size()), fresh)
		_rebuild_row()
		return fresh

	## Ordnet Spalten und ihre Trenner neu an. Der Trenner liegt immer zur Arbeitsfläche hin.
	func _rebuild_row() -> void:
		for child in _row.get_children():
			_row.remove_child(child)
		for c in columns:
			if zone_name == "right":
				_row.add_child(c.splitter)
			_row.add_child(c)
			if zone_name == "left":
				_row.add_child(c.splitter)

	## Entfernt Spalten, in denen kein Panel mehr liegt.
	func prune() -> void:
		if vertical:
			for c: _Column in columns.duplicate():
				if c.get_child_count() == 0:
					columns.erase(c)
					c.splitter.queue_free()
					c.queue_free()
			_rebuild_row()
		refresh()

	## Nimmt ein Panel auf, das schon einen Knopf in einer Leiste hat.
	func adopt(panel: DockPanel, target: _Column, index: int) -> void:
		panel.zone = self
		target.add_child(panel)
		if index >= 0:
			target.move_child(panel, index)
		_strip_box.add_child(panel.strip_button)
		refresh()

	func add_panel(panel: DockPanel, col: int) -> void:
		panel.zone = self
		column(col).add_child(panel)
		var shortcut := Ui.icon_button(panel.spec.get("icon", "panels"), panel.title, func() -> void:
			dock.reveal(panel.id))
		shortcut.mouse_entered.connect(dock.hover_panel.bind(panel))
		_strip_box.add_child(shortcut)
		panel.strip_button = shortcut

	func set_collapsed(on: bool) -> void:
		collapsed = on
		refresh()

	## Blendet Spalten ohne sichtbares Panel aus und die Zone, wenn sie eingeklappt oder leer ist.
	func refresh() -> void:
		var any := false
		for c in columns:
			var shows := false
			for panel in c.get_children():
				if panel.visible:
					shows = true
			c.visible = shows
			c.splitter.visible = shows and not collapsed
			any = any or shows
		visible = any and not collapsed
		strip.visible = dock.panels.values().any(func(p: DockPanel) -> bool: return p.zone == self)
		var open_icon := {"left": "chevron_left", "right": "chevron_right", "bottom": "chevron_down"}
		var closed_icon := {"left": "chevron_right", "right": "chevron_left", "bottom": "chevron_up"}
		_toggle.icon = Icons.get_icon((closed_icon if collapsed or not any else open_icon)[zone_name])


## Eine Spalte einer Seitenzone (Panels übereinander) bzw. die Reihe der unteren Zone.
class _Column extends BoxContainer:
	var zone: _Zone
	var extent := 280.0
	var splitter: Control

	func set_extent(value: float) -> void:
		extent = clampf(value, DockArea.MIN_SIZE[zone.zone_name], 900.0)
		custom_minimum_size = Vector2(extent, 0) if zone.vertical else Vector2(0, extent)


## Zieh-Trenner an der Kante einer Spalte, die zur Arbeitsfläche zeigt.
class _Splitter extends Control:
	var column: _Column
	var _dragging := false

	func _ready() -> void:
		if column.zone.vertical:
			custom_minimum_size = Vector2(5, 0)
			mouse_default_cursor_shape = Control.CURSOR_HSIZE
		else:
			custom_minimum_size = Vector2(0, 5)
			mouse_default_cursor_shape = Control.CURSOR_VSIZE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Look.c("edge"))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if not _dragging:
				column.zone.dock.save_state()
		elif event is InputEventMouseMotion and _dragging:
			var delta: float = event.relative.x if column.zone.vertical else event.relative.y
			if column.zone.zone_name != "left":
				delta = -delta
			column.set_extent(column.extent + delta)


## Rand eines ausgefahrenen Panels, an dem sich seine Größe ziehen lässt.
class _FlyEdge extends Control:
	var dock: DockArea
	var vertical := true
	var _dragging := false

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Look.c("line"))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if not _dragging:
				dock.resize_flyout(0.0, true)
		elif event is InputEventMouseMotion and _dragging:
			dock.resize_flyout(event.relative.x if vertical else event.relative.y, false)


## Zeigt beim Ziehen eines Panels, wo es landen würde.
class _DropMarker extends Control:
	var target: Dictionary
	var title := ""
	var floating := false
	var pointer := Vector2.ZERO

	func _draw() -> void:
		var text := title
		if not target.is_empty():
			draw_rect(target["area"], Look.c("sel", 0.10))
			draw_rect(target["rect"], Look.c("sel", 0.25 if target["index"] < 0 and not target["new_col"] else 0.9))
			if target["new_col"]:
				text += "  –  neue Spalte"
		elif not floating:
			text += "  –  eigenes Fenster"
		# Ein eigenes Fenster, das nur verschoben wird, braucht keinen Hinweis.
		if not Rect2(Vector2.ZERO, size).has_point(pointer) or (floating and target.is_empty()):
			return
		var font := Look.font_ui
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.FONT_SMALL).x
		var box := Rect2(pointer + Vector2(14, 14), Vector2(width + 16, 24))
		draw_rect(box, Look.c("shell", 0.95))
		draw_rect(box, Look.c("sel"), false, 1.0)
		draw_string(font, box.position + Vector2(8, 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.FONT_SMALL, Look.c("fg"))
