class_name DockArea
extends VBoxContainer
## Dock-Bereich eines Arbeitsbereichs: Arbeitsfläche in der Mitte, Panel-Zonen links, rechts, unten.
##
## Zonen lassen sich an ihrem Rand in der Breite ziehen und auf eine schmale Leiste einklappen.
## Panels lassen sich einklappen, über das Menü „Fenster" ausblenden und in ein eigenes Fenster
## lösen (das auch auf einen anderen Bildschirm darf). Die Anordnung merkt sich das Gerät.

const ZONES := ["left", "right", "bottom"]
const DEFAULT_SIZE := {"left": 270.0, "right": 330.0, "bottom": 230.0}
const MIN_SIZE := {"left": 180.0, "right": 220.0, "bottom": 120.0}

var layout_id := ""
## Startgrößen der Zonen; der Arbeitsbereich darf sie vor set_panels überschreiben.
var default_sizes: Dictionary = DEFAULT_SIZE.duplicate()
## Panel-ID -> DockPanel
var panels: Dictionary = {}

var _zones: Dictionary = {}  # Name -> _Zone
var _center_holder: Control
var _state: Dictionary = {}


func _init() -> void:
	add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 0)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(top)

	for zone_name: String in ZONES:
		var zone := _Zone.new()
		zone.setup(self, zone_name)
		_zones[zone_name] = zone

	var left: _Zone = _zones["left"]
	var right: _Zone = _zones["right"]
	var bottom: _Zone = _zones["bottom"]
	top.add_child(left.strip)
	top.add_child(left)
	top.add_child(left.splitter)
	_center_holder = PanelContainer.new()
	_center_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center_holder.clip_contents = true
	top.add_child(_center_holder)
	top.add_child(right.splitter)
	top.add_child(right)
	top.add_child(right.strip)
	add_child(bottom.splitter)
	add_child(bottom)
	add_child(bottom.strip)
	visibility_changed.connect(_on_visibility_changed)


func set_center(center: Control) -> void:
	_center_holder.add_theme_stylebox_override("panel", Look.box(Look.c("canvas"), Color.TRANSPARENT, 0))
	_center_holder.add_child(center)


func set_panels(specs: Array) -> void:
	var saved: Dictionary = Library.get_setting("layout", {})
	_state = saved.get(layout_id, {}).duplicate(true)
	for spec: Dictionary in specs:
		var panel := DockPanel.new()
		panel.setup(self, spec)
		panels[panel.id] = panel
		var panel_state: Dictionary = _state.get("panels", {}).get(panel.id, {})
		(_zones[spec.get("zone", "right")] as _Zone).add_panel(panel)
		panel.set_collapsed(panel_state.get("collapsed", spec.get("collapsed", false)), false)
		panel.set_shown(not panel_state.get("hidden", false), false)
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		var zone_state: Dictionary = _state.get("zones", {}).get(zone_name, {})
		zone.set_extent(zone_state.get("size", default_sizes[zone_name]))
		zone.set_collapsed(zone_state.get("collapsed", false))
		zone.refresh()


## Holt ein Panel nach vorn: blendet es ein, klappt Zone und Panel auf.
func reveal(panel_id: String) -> void:
	var panel: DockPanel = panels.get(panel_id)
	if panel == null:
		return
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
		panel_states[panel.id] = {"collapsed": panel.collapsed, "hidden": not panel.shown}
	var zone_states := {}
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		zone_states[zone_name] = {"size": zone.extent, "collapsed": zone.collapsed}
	var all: Dictionary = Library.get_setting("layout", {}).duplicate(true)
	all[layout_id] = {"panels": panel_states, "zones": zone_states}
	Library.set_setting("layout", all)


func reset_layout() -> void:
	for panel: DockPanel in panels.values():
		panel.dock_back()
		panel.set_shown(true, false)
		panel.set_collapsed(panel.spec.get("collapsed", false), false)
	for zone_name: String in ZONES:
		var zone: _Zone = _zones[zone_name]
		zone.set_extent(default_sizes[zone_name])
		zone.set_collapsed(false)
		zone.refresh()
	save_state()


func _on_visibility_changed() -> void:
	for panel: DockPanel in panels.values():
		if panel.window:
			panel.window.visible = is_visible_in_tree()


## Eine Zone: Stapel von Panels (unten: nebeneinander) mit Einklapp-Leiste und Zieh-Trenner.
class _Zone extends PanelContainer:
	var dock: DockArea
	var zone_name := ""
	var vertical := true
	var extent := 280.0
	var collapsed := false
	var strip: PanelContainer
	var splitter: Control
	var _stack: BoxContainer
	var _strip_box: BoxContainer
	var _toggle: Button

	func setup(p_dock: DockArea, p_name: String) -> void:
		dock = p_dock
		zone_name = p_name
		vertical = zone_name != "bottom"
		add_theme_stylebox_override("panel", Look.box(Look.c("edge"), Color.TRANSPARENT, 0))
		clip_contents = true
		_stack = VBoxContainer.new() if vertical else HBoxContainer.new()
		_stack.add_theme_constant_override("separation", 1)
		add_child(_stack)

		strip = PanelContainer.new()
		strip.add_theme_stylebox_override("panel", Look.box(Look.c("shell"), Color.TRANSPARENT, 0, 0, 2))
		_strip_box = VBoxContainer.new() if vertical else HBoxContainer.new()
		_strip_box.add_theme_constant_override("separation", 2)
		strip.add_child(_strip_box)
		_toggle = Ui.icon_button("chevron_left", "Zone ein- oder ausklappen", func() -> void:
			set_collapsed(not collapsed)
			dock.save_state())
		_strip_box.add_child(_toggle)

		var s := _Splitter.new()
		s.zone = self
		splitter = s

	func add_panel(panel: DockPanel) -> void:
		panel.zone = self
		_stack.add_child(panel)
		var shortcut := Ui.icon_button(panel.spec.get("icon", "panels"), panel.title, func() -> void:
			dock.reveal(panel.id))
		_strip_box.add_child(shortcut)
		panel.strip_button = shortcut

	func set_extent(value: float) -> void:
		extent = clampf(value, DockArea.MIN_SIZE[zone_name], 900.0)
		if vertical:
			custom_minimum_size = Vector2(extent, 0)
		else:
			custom_minimum_size = Vector2(0, extent)

	func set_collapsed(on: bool) -> void:
		collapsed = on
		refresh()

	## Blendet die Zone aus, wenn sie eingeklappt ist oder kein Panel darin angedockt und sichtbar ist.
	func refresh() -> void:
		var any := false
		var count := 0
		for panel in _stack.get_children():
			count += 1
			if panel.visible:
				any = true
		visible = any and not collapsed
		splitter.visible = visible
		strip.visible = count > 0 or dock.panels.values().any(func(p: DockPanel) -> bool: return p.zone == self)
		var open_icon := {"left": "chevron_left", "right": "chevron_right", "bottom": "chevron_down"}
		var closed_icon := {"left": "chevron_right", "right": "chevron_left", "bottom": "chevron_up"}
		_toggle.icon = Icons.get_icon((closed_icon if collapsed or not any else open_icon)[zone_name])

	func stack() -> BoxContainer:
		return _stack


## Zieh-Trenner zwischen Zone und Arbeitsfläche.
class _Splitter extends Control:
	var zone: _Zone
	var _dragging := false

	func _ready() -> void:
		if zone.vertical:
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
				zone.dock.save_state()
		elif event is InputEventMouseMotion and _dragging:
			var delta: float = event.relative.x if zone.vertical else event.relative.y
			if zone.zone_name != "left":
				delta = -delta
			zone.set_extent(zone.extent + delta)
