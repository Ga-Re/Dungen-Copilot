extends Control
## DM-Hauptfenster: Navigationsleiste links, rechts der jeweils aktive Arbeitsbereich.
## „Spiel leiten", „Kampagnen" und „Karten" sind funktional, die übrigen Bereiche sind Platzhalter.

const PlayWorkspace := preload("res://src/play/play_workspace.gd")
const CampaignWorkspace := preload("res://src/campaign/campaign_workspace.gd")
const MapsWorkspace := preload("res://src/maps/maps_workspace.gd")
const SettingsWorkspace := preload("res://src/settings/settings_workspace.gd")

const WORKSPACES := [
	["Spiel leiten", ""],
	["Kampagnen", ""],
	["Karten", ""],
	["Assets", "Asset-Bibliothek und -Editor: Assets importieren, kombinieren und mit Licht- und Soundeffekten ausstatten."],
	["NSCs", "Händler, Dorfbewohner, Gegner und Monster verwalten – inklusive D&D-Bestiarium."],
	["Spieler", "Spielercharaktere mit Charakterbögen und Werten."],
	["Kompendium", "Regeln, Zauber und Gegenstände nachschlagen – mit Volltextsuche."],
	["Einstellungen", ""],
]

var _pages: Array[Control] = []
var _nav_buttons: Array[Button] = []


func _ready() -> void:
	var app_theme := Theme.new()
	app_theme.default_font_size = 15
	theme = app_theme

	var background := ColorRect.new()
	background.color = Color(0.075, 0.08, 0.1)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	var rail := PanelContainer.new()
	rail.custom_minimum_size.x = 170
	var rail_style := StyleBoxFlat.new()
	rail_style.bg_color = Color(0.1, 0.105, 0.13)
	rail_style.set_content_margin_all(10)
	rail.add_theme_stylebox_override("panel", rail_style)
	root.add_child(rail)

	var nav := VBoxContainer.new()
	nav.add_theme_constant_override("separation", 4)
	rail.add_child(nav)

	var brand := Label.new()
	brand.text = "Dungeon Copilot"
	brand.add_theme_font_size_override("font_size", 17)
	brand.add_theme_color_override("font_color", Color(0.88, 0.72, 0.38))
	brand.custom_minimum_size.y = 44
	brand.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nav.add_child(brand)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(stack)

	var group := ButtonGroup.new()
	for i in WORKSPACES.size():
		var title: String = WORKSPACES[i][0]
		var page: Control
		match title:
			"Spiel leiten":
				page = PlayWorkspace.new()
			"Kampagnen":
				page = CampaignWorkspace.new()
				page.play_requested.connect(_show_page.bind(0))
			"Karten":
				page = MapsWorkspace.new()
				page.play_requested.connect(_show_page.bind(0))
			"Einstellungen":
				page = SettingsWorkspace.new()
				page.play_workspace = _pages[0]
			_:
				page = _placeholder(title, WORKSPACES[i][1])
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		page.visible = i == 0
		stack.add_child(page)
		_pages.append(page)

		var button := Button.new()
		button.text = title
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = i == 0
		button.pressed.connect(_show_page.bind(i))
		nav.add_child(button)
		_nav_buttons.append(button)


func _show_page(index: int) -> void:
	_nav_buttons[index].button_pressed = true
	for i in _pages.size():
		_pages[i].visible = i == index


func _placeholder(title: String, description: String) -> Control:
	var center := CenterContainer.new()
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 520
	center.add_child(box)

	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 28)
	box.add_child(heading)

	var body := Label.new()
	body.text = description + "\n\nNoch nicht Teil des Prototyps."
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.modulate = Color(1, 1, 1, 0.6)
	box.add_child(body)
	return center
