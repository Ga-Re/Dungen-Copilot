class_name Taxonomy
extends RefCounted
## Gemeinsame Ordnungsbegriffe der Bibliotheken (Karten, Assets): Typen und Biome.
## Tags und Subtypen sind frei; die Listen hier sind nur die Vorschläge in den Auswahlfeldern.

const NONE := "–"
const MAP_TYPES := ["Dungeon", "Höhle", "Wildnis", "Straße", "Siedlung", "Stadt", "Gebäude", "Taverne", "Tempel", "Festung",
		"Schiff", "Unterwasser", "Ebene", "Weltkarte", "Sonstiges"]
const BIOMES := ["Wald", "Dschungel", "Grasland", "Hügel", "Gebirge", "Wüste", "Sumpf", "Küste", "Meer", "Fluss",
		"Arktis", "Vulkan", "Unterreich", "Stadt", "Feywild", "Schattenreich", "Hölle"]
const ASSET_TYPES := ["Objekt", "Möbel", "Natur", "Gebäudeteil", "Fahrzeug", "Figur", "Falle", "Schatz", "Licht", "Klang",
		"Effekt", "Baugruppe"]


## Auswahlliste mit „–" (kein Wert) vorn; ein unbekannter aktueller Wert bleibt wählbar.
static func choices(base: Array, current: String) -> Array:
	var list: Array = [NONE]
	list.append_array(base)
	if not current.is_empty() and current not in list:
		list.append(current)
	return list


static func parse_tags(text: String) -> Array:
	var tags: Array = []
	for tag: String in text.split(",", false):
		var clean := tag.strip_edges()
		if not clean.is_empty() and clean not in tags:
			tags.append(clean)
	return tags
