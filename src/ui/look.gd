class_name Look
extends RefCounted
## Farben, Schriften und das daraus gebaute Godot-Theme – die einzige Stelle, an der Farben stehen.
##
## Jede Farbe hat einen Namen (Token). Ein Thema setzt dieselben Namen auf andere Werte.
## Komponenten fragen `Look.c("accent")` oder nutzen die Typ-Varianten des Themes
## (z. B. `theme_type_variation = "Primary"`), statt Farben fest einzutragen.
## Textfarben halten auf allen Flächen mindestens 4,5:1 Kontrast (auch `fg_faint` für Hinweise).

const SKINS := {
	"dark": {
		"label": "Dunkel",
		"bg": "17191d", "shell": "22252a", "ribbon": "2a2d33", "panel": "2b2f35", "panel2": "343840",
		"input": "1d2024", "line": "3e434b", "line_soft": "30343a", "edge": "111316", "canvas": "0e0f11",
		"overlay": "22252aed", "fg": "dadee4", "fg_dim": "aab1bb", "fg_faint": "9098a3",
		"accent": "e2a03c", "accent_soft": "e2a03c29", "on_accent": "1b1508",
		"sel": "3f9de2", "sel_soft": "3f9de22e",
		"ok": "5db776", "warn": "e3b341", "crit": "e2554c", "arcane": "a77bf3",
	},
	"light": {
		"label": "Hell",
		"bg": "d9dce1", "shell": "eceef1", "ribbon": "f4f5f7", "panel": "f1f2f4", "panel2": "e2e5e9",
		"input": "ffffff", "line": "b9bfc8", "line_soft": "d3d7dd", "edge": "aeb4bd", "canvas": "c9cdd3",
		"overlay": "eceef1ed", "fg": "1d2127", "fg_dim": "4c5560", "fg_faint": "616a75",
		"accent": "9a5f0c", "accent_soft": "9a5f0c26", "on_accent": "ffffff",
		"sel": "1672c4", "sel_soft": "1672c426",
		"ok": "2f8a4b", "warn": "9a6c00", "crit": "c23a31", "arcane": "7446c9",
	},
	"parchment": {
		"label": "Pergament",
		"bg": "cbbd9c", "shell": "e6dcc2", "ribbon": "efe6cf", "panel": "ebe1c8", "panel2": "ddd0b0",
		"input": "f8f2e1", "line": "b3a17a", "line_soft": "cfc09d", "edge": "9c8a63", "canvas": "bcae8c",
		"overlay": "e6dcc2ed", "fg": "2c2416", "fg_dim": "50442e", "fg_faint": "6a5c3d",
		"accent": "9c3b1b", "accent_soft": "9c3b1b26", "on_accent": "fff6e4",
		"sel": "22689a", "sel_soft": "22689a26",
		"ok": "3c7a3a", "warn": "8a6100", "crit": "b0302a", "arcane": "6d44b0",
	},
}

const FONT_SIZE := 14
const FONT_SMALL := 12
const FONT_TINY := 11

static var current := "dark"
static var theme: Theme
static var font_ui: Font
static var font_head: Font
static var font_mono: Font

static var _colors: Dictionary = {}


static func c(token: String, alpha := -1.0) -> Color:
	if _colors.is_empty():
		_load_colors()
	var color: Color = _colors.get(token, Color.MAGENTA)
	if alpha >= 0.0:
		color.a = alpha
	return color


static func skin_ids() -> Array:
	return SKINS.keys()


static func skin_label(id: String) -> String:
	return SKINS[id]["label"]


## Baut das Theme für das gewählte Thema neu und liefert es zurück.
static func use(id: String) -> Theme:
	current = id if SKINS.has(id) else "dark"
	_load_colors()
	_build()
	return theme


static func _load_colors() -> void:
	_colors.clear()
	for key: String in SKINS[current]:
		if key != "label":
			_colors[key] = Color.html(SKINS[current][key])


static func box(bg: Color, border := Color.TRANSPARENT, radius := 3, border_width := 1, margin := -1.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(border_width)
	if margin >= 0.0:
		style.set_content_margin_all(margin)
	return style


static func _button_box(bg: Color, border: Color, h := 10.0, v := 5.0) -> StyleBoxFlat:
	var style := box(bg, border)
	style.content_margin_left = h
	style.content_margin_right = h
	style.content_margin_top = v
	style.content_margin_bottom = v
	return style


static func _system_font(names: Array[String], weight := 400) -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(names)
	font.font_weight = weight
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return font


static func _build() -> void:
	if font_ui == null:
		font_ui = _system_font(["Inter", "SF Pro Text", "Helvetica Neue", "Segoe UI", "sans-serif"])
		font_head = _system_font(["Barlow Semi Condensed", "Avenir Next Condensed", "Arial Narrow", "sans-serif"], 600)
		font_mono = _system_font(["JetBrains Mono", "SF Mono", "Menlo", "Consolas", "monospace"])
	if theme == null:
		theme = Theme.new()
	var t := theme
	t.clear()
	t.default_font = font_ui
	t.default_font_size = FONT_SIZE

	var none := StyleBoxEmpty.new()
	var focus := box(Color.TRANSPARENT, c("sel"), 3, 2)
	focus.draw_center = false

	# Knöpfe
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, _button_box(c("panel2"), c("line")))
		t.set_stylebox("hover", type, _button_box(c("panel2").lightened(0.08), c("line")))
		t.set_stylebox("pressed", type, _button_box(c("sel_soft"), c("sel")))
		t.set_stylebox("hover_pressed", type, _button_box(c("sel_soft"), c("sel")))
		t.set_stylebox("disabled", type, _button_box(c("panel2", 0.45), c("line", 0.5)))
		t.set_stylebox("focus", type, focus)
		_font_colors(t, type, c("fg"))
	_variant_button(t, "Primary", c("accent"), c("accent"), c("on_accent"))
	t.set_stylebox("pressed", "Primary", _button_box(c("accent").darkened(0.15), c("accent")))
	_variant_button(t, "Danger", c("panel2"), c("line"), c("crit"))

	# Flacher Symbolknopf: Fläche erst beim Überfahren.
	t.set_type_variation("Flat", "Button")
	t.set_stylebox("normal", "Flat", _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 5, 4))
	t.set_stylebox("hover", "Flat", _button_box(c("panel2"), Color.TRANSPARENT, 5, 4))
	t.set_stylebox("pressed", "Flat", _button_box(c("sel_soft"), c("sel"), 5, 4))
	t.set_stylebox("hover_pressed", "Flat", _button_box(c("sel_soft"), c("sel"), 5, 4))
	t.set_stylebox("disabled", "Flat", _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 5, 4))
	_font_colors(t, "Flat", c("fg_dim"))
	t.set_color("font_hover_color", "Flat", c("fg"))
	t.set_color("icon_hover_color", "Flat", c("fg"))

	# Ribbon-Werkzeug: Symbol oben, kurze Beschriftung darunter.
	t.set_type_variation("RibbonTool", "Button")
	t.set_stylebox("normal", "RibbonTool", _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 4))
	t.set_stylebox("hover", "RibbonTool", _button_box(c("panel2"), Color.TRANSPARENT, 4, 4))
	t.set_stylebox("pressed", "RibbonTool", _button_box(c("sel_soft"), c("sel"), 4, 4))
	t.set_stylebox("hover_pressed", "RibbonTool", _button_box(c("sel_soft"), c("sel"), 4, 4))
	t.set_stylebox("disabled", "RibbonTool", _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 4))
	_font_colors(t, "RibbonTool", c("fg_dim"))
	t.set_color("font_hover_color", "RibbonTool", c("fg"))
	t.set_color("icon_hover_color", "RibbonTool", c("fg"))
	t.set_color("font_pressed_color", "RibbonTool", c("fg"))
	t.set_color("icon_pressed_color", "RibbonTool", c("fg"))
	t.set_font_size("font_size", "RibbonTool", FONT_TINY)
	t.set_constant("icon_max_width", "RibbonTool", 26)
	t.set_constant("line_spacing", "RibbonTool", -2)

	# Eintrag der Arbeitsbereichs-Leiste: Symbol über Beschriftung, der aktive mit Akzentkante.
	t.set_type_variation("RailItem", "Button")
	var rail_active := _button_box(c("accent_soft"), Color.TRANSPARENT, 2, 7)
	rail_active.border_color = c("accent")
	rail_active.border_width_left = 3
	rail_active.set_corner_radius_all(0)
	for state in ["normal", "disabled"]:
		t.set_stylebox(state, "RailItem", _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 2, 7))
	t.set_stylebox("hover", "RailItem", _button_box(c("panel2"), Color.TRANSPARENT, 2, 7))
	t.set_stylebox("pressed", "RailItem", rail_active)
	t.set_stylebox("hover_pressed", "RailItem", rail_active)
	_font_colors(t, "RailItem", c("fg_dim"))
	for state in ["hover", "pressed", "hover_pressed"]:
		t.set_color("font_%s_color" % state, "RailItem", c("fg"))
		t.set_color("icon_%s_color" % state, "RailItem", c("fg") if state == "hover" else c("accent"))
	t.set_font_size("font_size", "RailItem", FONT_TINY)
	t.set_constant("icon_max_width", "RailItem", 24)

	# Aktiv geschaltet (z. B. „live"): Akzentfarbe.
	t.set_type_variation("RibbonToolAccent", "RibbonTool")
	t.set_stylebox("pressed", "RibbonToolAccent", _button_box(c("accent_soft"), c("accent"), 4, 4))
	t.set_stylebox("hover_pressed", "RibbonToolAccent", _button_box(c("accent_soft"), c("accent"), 4, 4))
	t.set_color("font_pressed_color", "RibbonToolAccent", c("accent"))
	t.set_color("icon_pressed_color", "RibbonToolAccent", c("accent"))
	t.set_color("font_hover_pressed_color", "RibbonToolAccent", c("accent"))
	t.set_color("icon_hover_pressed_color", "RibbonToolAccent", c("accent"))

	# Ribbon-Reiter: aktive mit Akzentlinie unten.
	t.set_type_variation("RibbonTab", "Button")
	var tab_normal := _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 12, 5)
	var tab_active := _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 12, 5)
	tab_active.border_color = c("accent")
	tab_active.border_width_bottom = 2
	for state in ["normal", "hover", "disabled"]:
		t.set_stylebox(state, "RibbonTab", tab_normal)
	t.set_stylebox("pressed", "RibbonTab", tab_active)
	t.set_stylebox("hover_pressed", "RibbonTab", tab_active)
	_font_colors(t, "RibbonTab", c("fg_dim"))
	t.set_color("font_hover_color", "RibbonTab", c("fg"))
	t.set_color("font_pressed_color", "RibbonTab", c("fg"))
	t.set_color("font_hover_pressed_color", "RibbonTab", c("fg"))
	t.set_font("font", "RibbonTab", font_head)
	t.set_font_size("font_size", "RibbonTab", 13)

	# Eingabefelder
	var input := _button_box(c("input"), c("line"), 7, 5)
	var input_focus := box(Color.TRANSPARENT, c("sel"), 3, 2)
	input_focus.draw_center = false
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, input)
		t.set_stylebox("read_only", type, _button_box(c("input", 0.5), c("line_soft"), 7, 5))
		t.set_stylebox("focus", type, input_focus)
		t.set_color("font_color", type, c("fg"))
		t.set_color("font_placeholder_color", type, c("fg_faint"))
		t.set_color("caret_color", type, c("fg"))
		t.set_color("selection_color", type, c("sel", 0.45))
		t.set_color("font_uneditable_color", type, c("fg_dim"))
	t.set_color("background_color", "TextEdit", Color.TRANSPARENT)

	# Texte
	t.set_color("font_color", "Label", c("fg"))
	t.set_type_variation("Head", "Label")
	t.set_font("font", "Head", font_head)
	t.set_font_size("font_size", "Head", FONT_SMALL)
	t.set_color("font_color", "Head", c("fg_dim"))
	t.set_type_variation("PanelTitle", "Label")
	t.set_font("font", "PanelTitle", font_head)
	t.set_font_size("font_size", "PanelTitle", FONT_SIZE)
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", font_head)
	t.set_font_size("font_size", "Title", 22)
	t.set_type_variation("Dim", "Label")
	t.set_color("font_color", "Dim", c("fg_dim"))
	t.set_type_variation("Hint", "Label")
	t.set_color("font_color", "Hint", c("fg_faint"))
	t.set_font_size("font_size", "Hint", FONT_SMALL)
	t.set_type_variation("Mono", "Label")
	t.set_font("font", "Mono", font_mono)
	t.set_font_size("font_size", "Mono", FONT_SMALL)
	t.set_color("default_color", "RichTextLabel", c("fg"))
	t.set_font("mono_font", "RichTextLabel", font_mono)
	t.set_font("bold_font", "RichTextLabel", _system_font(["Inter", "SF Pro Text", "Helvetica Neue", "Segoe UI", "sans-serif"], 700))
	t.set_stylebox("normal", "RichTextLabel", none)
	t.set_stylebox("focus", "RichTextLabel", none)

	for type in ["CheckBox", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(state, type, _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 2, 4))
		t.set_stylebox("focus", type, focus)
		_font_colors(t, type, c("fg"))

	# Flächen
	t.set_stylebox("panel", "PanelContainer", box(c("panel")))
	t.set_stylebox("panel", "Panel", box(c("panel")))
	t.set_stylebox("panel", "PopupPanel", box(c("shell"), c("line"), 5, 1, 6))
	var menu := box(c("shell"), c("line"), 5, 1, 4)
	menu.shadow_color = Color(0, 0, 0, 0.3)
	menu.shadow_size = 8
	t.set_stylebox("panel", "PopupMenu", menu)
	t.set_stylebox("hover", "PopupMenu", box(c("sel_soft"), Color.TRANSPARENT, 3))
	t.set_color("font_color", "PopupMenu", c("fg"))
	t.set_color("font_hover_color", "PopupMenu", c("fg"))
	t.set_color("font_disabled_color", "PopupMenu", c("fg_faint"))
	t.set_color("font_separator_color", "PopupMenu", c("fg_faint"))
	t.set_constant("v_separation", "PopupMenu", 6)
	t.set_stylebox("panel", "TooltipPanel", box(c("shell"), c("line"), 4, 1, 6))
	t.set_color("font_color", "TooltipLabel", c("fg"))
	t.set_font_size("font_size", "TooltipLabel", FONT_SMALL)
	var dialog := box(c("shell"), Color.TRANSPARENT, 0, 0, 12)
	t.set_stylebox("panel", "AcceptDialog", dialog)
	t.set_stylebox("embedded_border", "Window", box(c("shell"), c("line"), 6))

	# Listen und Bäume
	for type in ["Tree", "ItemList"]:
		t.set_stylebox("panel", type, box(c("input"), c("line_soft"), 3, 1, 3))
		t.set_stylebox("focus", type, none)
		t.set_stylebox("selected", type, box(c("sel_soft"), Color.TRANSPARENT, 3))
		t.set_stylebox("selected_focus", type, box(c("sel_soft"), c("sel"), 3))
		t.set_stylebox("hovered", type, box(c("panel2", 0.6), Color.TRANSPARENT, 3))
		t.set_stylebox("cursor", type, none)
		t.set_stylebox("cursor_unfocused", type, none)
		t.set_color("font_color", type, c("fg"))
		t.set_color("font_selected_color", type, c("fg"))
		t.set_color("font_hovered_color", type, c("fg"))
		t.set_color("guide_color", type, Color.TRANSPARENT)
	for state in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		t.set_stylebox(state, "Tree", _button_box(c("panel2"), Color.TRANSPARENT, 6, 3))
	t.set_color("title_button_color", "Tree", c("fg_dim"))
	t.set_color("relationship_line_color", "Tree", c("line_soft"))
	t.set_color("children_hl_line_color", "Tree", c("line"))
	t.set_color("parent_hl_line_color", "Tree", c("line"))
	t.set_constant("v_separation", "Tree", 5)
	t.set_constant("v_separation", "ItemList", 5)

	# Reiter in Panels
	t.set_stylebox("panel", "TabContainer", box(c("panel")))
	var tab_sel := _button_box(c("panel"), Color.TRANSPARENT, 10, 5)
	tab_sel.border_color = c("accent")
	tab_sel.border_width_top = 2
	for type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", type, tab_sel)
		t.set_stylebox("tab_unselected", type, _button_box(Color.TRANSPARENT, Color.TRANSPARENT, 10, 5))
		t.set_stylebox("tab_hovered", type, _button_box(c("panel2"), Color.TRANSPARENT, 10, 5))
		t.set_stylebox("tab_focus", type, none)
		t.set_color("font_selected_color", type, c("fg"))
		t.set_color("font_unselected_color", type, c("fg_dim"))
		t.set_color("font_hovered_color", type, c("fg"))

	# Rollbalken, Trenner, Schieber
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 0, 4))
		t.set_stylebox("scroll_focus", type, box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 0, 4))
		t.set_stylebox("grabber", type, box(c("line"), Color.TRANSPARENT, 4))
		t.set_stylebox("grabber_highlight", type, box(c("fg_faint"), Color.TRANSPARENT, 4))
		t.set_stylebox("grabber_pressed", type, box(c("fg_dim"), Color.TRANSPARENT, 4))
	var line_style := StyleBoxLine.new()
	line_style.color = c("line_soft")
	t.set_stylebox("separator", "HSeparator", line_style)
	var vline := StyleBoxLine.new()
	vline.color = c("line_soft")
	vline.vertical = true
	t.set_stylebox("separator", "VSeparator", vline)
	for type in ["HSplitContainer", "VSplitContainer", "SplitContainer"]:
		t.set_constant("separation", type, 5)
		t.set_constant("minimum_grab_thickness", type, 7)
		t.set_constant("autohide", type, 1)
		t.set_stylebox("split_bar_background", type, box(c("edge"), Color.TRANSPARENT, 0))
	for type in ["HSlider", "VSlider"]:
		t.set_stylebox("slider", type, box(c("input"), c("line"), 3, 1, 3))
		t.set_stylebox("grabber_area", type, box(c("sel", 0.6), Color.TRANSPARENT, 3))
		t.set_stylebox("grabber_area_highlight", type, box(c("sel"), Color.TRANSPARENT, 3))
	t.set_stylebox("background", "ProgressBar", box(c("input"), c("line"), 3))
	t.set_stylebox("fill", "ProgressBar", box(c("ok"), Color.TRANSPARENT, 3))


static func _font_colors(t: Theme, type: String, color: Color) -> void:
	for suffix in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		t.set_color("font%s_color" % suffix, type, color)
		t.set_color("icon%s_color" % ("_normal" if suffix.is_empty() else suffix), type, color)
	var faded := color
	faded.a = 0.4
	t.set_color("font_disabled_color", type, faded)
	t.set_color("icon_disabled_color", type, faded)


static func _variant_button(t: Theme, type: String, bg: Color, border: Color, font_color: Color) -> void:
	t.set_type_variation(type, "Button")
	t.set_stylebox("normal", type, _button_box(bg, border))
	t.set_stylebox("hover", type, _button_box(bg.lightened(0.1), border))
	t.set_stylebox("pressed", type, _button_box(bg.darkened(0.1), border))
	t.set_stylebox("disabled", type, _button_box(Color(bg, bg.a * 0.4), Color(border, 0.4)))
	_font_colors(t, type, font_color)
