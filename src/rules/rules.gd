class_name Rules
extends RefCounted
## Kleine Regelhelfer für D&D 5e: Attributsmodifikatoren, Würfelausdrücke, Stufenwerte.

const ABILITIES := ["str", "dex", "con", "int", "wis", "cha"]
const ABILITY_NAMES := {"str": "Stärke", "dex": "Geschick", "con": "Konstitution", "int": "Intelligenz", "wis": "Weisheit", "cha": "Charisma"}
const ABILITY_SHORT := {"str": "STÄ", "dex": "GES", "con": "KON", "int": "INT", "wis": "WEI", "cha": "CHA"}
## Fertigkeit -> Attribut
const SKILLS := {
	"Akrobatik": "dex", "Arkane Kunde": "int", "Athletik": "str", "Auftreten": "cha",
	"Einschüchtern": "cha", "Fingerfertigkeit": "dex", "Geschichte": "int", "Heilkunde": "wis",
	"Heimlichkeit": "dex", "Mit Tieren umgehen": "wis", "Motiv erkennen": "wis", "Nachforschungen": "int",
	"Naturkunde": "int", "Religion": "int", "Täuschen": "cha", "Überlebenskunst": "wis",
	"Überzeugen": "cha", "Wahrnehmung": "wis",
}
const CONDITIONS := ["Betäubt", "Bezaubert", "Blind", "Festgesetzt", "Gelähmt", "Gepackt", "Kampfunfähig",
	"Liegend", "Taub", "Unsichtbar", "Verängstigt", "Vergiftet", "Versteinert", "Bewusstlos", "Erschöpft", "Konzentration"]


static func modifier(score: int) -> int:
	return int(floor((score - 10) / 2.0))


static func signed(value: int) -> String:
	return "%+d" % value


static func proficiency(level: int) -> int:
	return 2 + (clampi(level, 1, 20) - 1) / 4


static func cr_text(cr: float) -> String:
	if is_equal_approx(cr, 0.125):
		return "1/8"
	if is_equal_approx(cr, 0.25):
		return "1/4"
	if is_equal_approx(cr, 0.5):
		return "1/2"
	return str(int(cr))


## Würfelt einen Ausdruck wie "2d6+3", "d20", "4d6kh3", "1d20+5 adv" oder "2d8+1d6-1".
## Liefert {"ok": bool, "total": int, "detail": String, "error": String}.
static func roll(expression: String) -> Dictionary:
	var text := expression.to_lower().strip_edges()
	var mode := ""
	for word: String in ["adv", "vorteil", "dis", "nachteil"]:
		if text.ends_with(word):
			mode = "adv" if word in ["adv", "vorteil"] else "dis"
			text = text.trim_suffix(word).strip_edges()
	text = text.replace(" ", "").replace("w", "d")
	if text.is_empty():
		return {"ok": false, "error": "Kein Würfelausdruck."}
	var regex := RegEx.new()
	regex.compile("([+-]?)(?:(\\d*)d(\\d+)(?:k([hl])(\\d+))?|(\\d+))")
	var total := 0
	var parts: Array[String] = []
	var consumed := 0
	for m in regex.search_all(text):
		if m.get_start() != consumed:
			return {"ok": false, "error": "Nicht lesbar: „%s“" % expression}
		consumed = m.get_end()
		var sign := -1 if m.get_string(1) == "-" else 1
		if not m.get_string(6).is_empty():
			var flat := int(m.get_string(6))
			total += sign * flat
			parts.append(("- " if sign < 0 else "+ ") + str(flat))
			continue
		var count := int(m.get_string(2)) if not m.get_string(2).is_empty() else 1
		var sides := int(m.get_string(3))
		if count < 1 or count > 200 or sides < 2 or sides > 1000:
			return {"ok": false, "error": "Zu viele Würfel oder ungültige Seitenzahl."}
		var rolls: Array[int] = []
		for i in count:
			rolls.append(randi_range(1, sides))
		var shown := ", ".join(rolls.map(func(v: int) -> String: return str(v)))
		var kept: Array[int] = rolls.duplicate()
		if mode != "" and count == 1 and sides == 20:
			var second := randi_range(1, sides)
			shown = "%d | %d" % [rolls[0], second]
			kept = [maxi(rolls[0], second) if mode == "adv" else mini(rolls[0], second)]
			mode = ""
		elif not m.get_string(4).is_empty():
			var keep := clampi(int(m.get_string(5)), 1, count)
			kept.sort()
			kept = kept.slice(count - keep) if m.get_string(4) == "h" else kept.slice(0, keep)
		var sum := 0
		for v in kept:
			sum += v
		total += sign * sum
		parts.append("%s%dd%d [%s]" % ["- " if sign < 0 else ("+ " if not parts.is_empty() else ""), count, sides, shown])
	if consumed != text.length() or parts.is_empty():
		return {"ok": false, "error": "Nicht lesbar: „%s“" % expression}
	return {"ok": true, "total": total, "detail": " ".join(parts).trim_prefix("+ ")}
