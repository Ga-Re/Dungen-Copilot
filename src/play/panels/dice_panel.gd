extends VBoxContainer
## Würfel: Schnellknöpfe, freie Ausdrücke wie „2d6+3" oder „4d6kh3", Vorteil und Nachteil.

var workspace: Workspace

var _input: LineEdit
var _log: RichTextLabel
var _modifier: SpinBox


func _init(p_workspace: Workspace) -> void:
	workspace = p_workspace
	add_theme_constant_override("separation", 6)
	var box := Ui.vbox(6)
	add_child(Ui.padded(box))
	var quick := Ui.flow(4)
	box.add_child(quick)
	for sides: int in [4, 6, 8, 10, 12, 20, 100]:
		var b := Ui.button("W%d" % sides, roll.bind("1d%d" % sides, true))
		b.tooltip_text = "Einen W%d würfeln (plus Modifikator rechts)" % sides
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick.add_child(b)
	_modifier = Ui.spin(-20, 30, 1)
	_modifier.prefix = "Mod"
	_modifier.tooltip_text = "Wird zu den Schnellwürfen addiert"
	quick.add_child(_modifier)

	var row := Ui.flow(4)
	box.add_child(row)
	_input = Ui.line_edit("z. B. 2d6+3, 4d6kh3, 1d20+5")
	_input.custom_minimum_size.x = 150
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.text_submitted.connect(func(text: String) -> void: roll(text))
	row.add_child(_input)
	row.add_child(Ui.button("Würfeln", func() -> void: roll(_input.text), "dice", "Primary"))
	var adv := Ui.button("Vorteil", roll.bind("1d20 adv", true))
	adv.tooltip_text = "W20 mit Vorteil: zwei Würfe, der höhere zählt"
	row.add_child(adv)
	var dis := Ui.button("Nachteil", roll.bind("1d20 dis", true))
	dis.tooltip_text = "W20 mit Nachteil: zwei Würfe, der niedrigere zählt"
	row.add_child(dis)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.custom_minimum_size.y = 60
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log)


## Würfelt und schreibt das Ergebnis ins Panel und ins Protokoll.
func roll(expression: String, with_modifier := false, label := "") -> int:
	var text := expression.strip_edges()
	if with_modifier and _modifier.value != 0:
		var suffix := ""
		for word: String in [" adv", " dis"]:
			if text.ends_with(word):
				suffix = word
				text = text.trim_suffix(word)
		text += "%+d%s" % [int(_modifier.value), suffix]
	var result := Rules.roll(text)
	if not result["ok"]:
		_log.append_text("[color=#%s]%s[/color]\n" % [Look.c("crit").to_html(false), result["error"]])
		return 0
	var title := (label + ": ") if not label.is_empty() else ""
	_log.append_text("%s[color=#%s]%s[/color]  →  [b][font_size=18]%d[/font_size][/b]   [color=#%s]%s[/color]\n" % [
		title, Look.c("fg_dim").to_html(false), text, result["total"], Look.c("fg_faint").to_html(false), result["detail"]])
	workspace.say("%sWurf %s = %d  (%s)" % [title, text, result["total"], result["detail"]])
	return result["total"]
