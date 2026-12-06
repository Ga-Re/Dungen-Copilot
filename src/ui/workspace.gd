class_name Workspace
extends Control
## Basis eines Arbeitsbereichs. Der Arbeitsbereich selbst ist die Arbeitsfläche in der Mitte;
## Werkzeuge beschreibt er als Ribbon-Daten, alles Weitere als Panels.

## Die Hülle (main.gd). Wird vor dem Einhängen gesetzt.
var shell: Node
var ribbon: Ribbon
var dock: DockArea


func ws_id() -> String:
	return "workspace"


func ws_title() -> String:
	return "Arbeitsbereich"


func ws_description() -> String:
	return ""


func ws_icon() -> String:
	return "cube"


## Reiter, Gruppen und Werkzeuge (siehe Ribbon).
func ribbon_tabs() -> Array:
	return []


## Panels dieses Arbeitsbereichs:
## [{ "id", "title", "icon", "zone": "left"|"right"|"bottom", "control", "collapsed": false }]
func build_panels() -> Array:
	return []


## Abweichende Startgrößen der Zonen, z. B. {"right": 460.0}.
func zone_sizes() -> Dictionary:
	return {}


## Der Nutzer hat im Ribbon den Reiter gewechselt.
func on_tab(_index: int) -> void:
	pass


## Ein Werkzeug im Ribbon wurde geklickt oder geschaltet.
func on_tool(_id: String, _pressed: bool) -> void:
	pass


## Läuft einmal, nachdem Ribbon und Panels stehen.
func ws_ready() -> void:
	pass


## Der Arbeitsbereich wurde in den Vordergrund geholt.
func ws_activated() -> void:
	pass


## Kurze Fakten für die Statusleiste.
func status_items() -> Array[String]:
	return []


func can_undo() -> bool:
	return false


func can_redo() -> bool:
	return false


func undo() -> void:
	pass


func redo() -> void:
	pass


## Zeigt eine kurze Meldung in der Statusleiste und im Protokoll.
func say(text: String) -> void:
	if shell:
		shell.say(text)
