#!/usr/bin/env python3
"""Wandelt die SRD-5.1-Daten des Projekts 5e-bits/5e-database in das kompakte Format von Dungeon Copilot.

Aufruf:  python3 tools/build_srd.py <Ordner mit den 5e-SRD-*.json bzw. *.json> data/srd

Quelle: https://github.com/5e-bits/5e-database (src/2014/en), Inhalt: System Reference Document 5.1,
(c) Wizards of the Coast LLC, lizenziert unter CC-BY-4.0.
"""
import json
import re
import sys
from pathlib import Path

src = Path(sys.argv[1])
out = Path(sys.argv[2])


def load(name):
    for candidate in (src / f"5e-SRD-{name}.json", src / f"{name}.json"):
        if candidate.exists():
            return json.loads(candidate.read_text(encoding="utf-8"))
    raise SystemExit(f"Datei für {name} fehlt in {src}")


def bb(text):
    """Markdown-Reste der Quelle in BBCode für RichTextLabel."""
    if isinstance(text, list):
        text = "\n\n".join(t for t in text if isinstance(t, str))
    text = text.replace("[", "[lb]")
    lines = []
    for line in text.split("\n"):
        m = re.match(r"^(#{1,6})\s+(.*)$", line)
        if m:
            size = {1: 22, 2: 19, 3: 17}.get(len(m.group(1)), 15)
            line = f"[font_size={size}][b]{m.group(2)}[/b][/font_size]"
        elif line.startswith("|"):
            if re.match(r"^\|[\s:|-]+\|?$", line):
                continue
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            line = "[code]" + "   ".join(cells) + "[/code]"
        elif re.match(r"^\s*[-*]\s+", line):
            line = "  •  " + re.sub(r"^\s*[-*]\s+", "", line)
        lines.append(line)
    text = "\n".join(lines)
    text = re.sub(r"\*\*\*(.+?)\*\*\*", r"[b][i]\1[/i][/b]", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"[b]\1[/b]", text)
    text = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"[i]\1[/i]", text)
    text = re.sub(r"(?<![\w_])_(?!\s)(.+?)(?<!\s)_(?![\w_])", r"[i]\1[/i]", text)
    return re.sub(r"\n{3,}", "\n\n", text).strip()


def feet_to_cells(value):
    m = re.search(r"(\d+)", str(value))
    return int(m.group(1)) // 5 if m else 0


def names(items):
    return ", ".join(i["name"] if isinstance(i, dict) else str(i) for i in items)


# --- Kreaturen ---------------------------------------------------------------------------------
creatures = []
for m in load("Monsters"):
    ac = m.get("armor_class") or [{}]
    ac_notes = []
    for a in ac:
        note = a.get("type", "")
        if a.get("armor"):
            note = names(a["armor"])
        if a.get("spell"):
            note = "with " + a["spell"]["name"]
        if a.get("condition"):
            note = a["condition"]["name"]
        if note and note not in ("dex",):
            ac_notes.append(f"{a.get('value')} ({note})" if len(ac) > 1 else note)
    speed = ", ".join((f"{v}" if k == "walk" else f"{k} {v}") if not isinstance(v, bool) else k
                      for k, v in (m.get("speed") or {}).items())
    saves, skills = [], []
    for p in m.get("proficiencies", []):
        label = p["proficiency"]["name"]
        value = f"{p['value']:+d}"
        if label.startswith("Saving Throw: "):
            saves.append(f"{label[14:]} {value}")
        elif label.startswith("Skill: "):
            skills.append(f"{label[7:]} {value}")
    senses = m.get("senses") or {}
    sense_text = ", ".join(f"{k.replace('_', ' ')} {v}" for k, v in senses.items())

    def blocks(key):
        result = []
        for entry in m.get(key) or []:
            name = entry.get("name", "")
            usage = entry.get("usage")
            if usage:
                kind = usage.get("type", "")
                if kind == "per day":
                    name += f" ({usage.get('times')}/Day)"
                elif kind == "recharge on roll":
                    low = usage.get("min_value", 6)
                    name += f" (Recharge {low}–6)" if low < 6 else " (Recharge 6)"
                elif kind == "recharge after rest":
                    name += " (Recharges after a Short or Long Rest)"
            result.append({"name": name, "desc": entry.get("desc", "")})
        return result

    creatures.append({
        "id": "srd:" + m["index"],
        "name": m["name"],
        "source": "SRD 5.1",
        "size": m.get("size", ""),
        "type": m.get("type", "") + (f" ({m['subtype']})" if m.get("subtype") else ""),
        "alignment": m.get("alignment", ""),
        "ac": ac[0].get("value", 10),
        "ac_note": ", ".join(ac_notes),
        "hp": m.get("hit_points", 1),
        "hit_dice": m.get("hit_points_roll") or m.get("hit_dice", ""),
        "speed": speed,
        "str": m.get("strength", 10), "dex": m.get("dexterity", 10), "con": m.get("constitution", 10),
        "int": m.get("intelligence", 10), "wis": m.get("wisdom", 10), "cha": m.get("charisma", 10),
        "saves": ", ".join(saves),
        "skills": ", ".join(skills),
        "vulnerabilities": ", ".join(m.get("damage_vulnerabilities") or []),
        "resistances": ", ".join(m.get("damage_resistances") or []),
        "immunities": ", ".join(m.get("damage_immunities") or []),
        "condition_immunities": names(m.get("condition_immunities") or []),
        "senses": sense_text,
        "darkvision": feet_to_cells(senses.get("darkvision", 0)),
        "languages": m.get("languages", ""),
        "cr": m.get("challenge_rating", 0),
        "xp": m.get("xp", 0),
        "traits": blocks("special_abilities"),
        "actions": blocks("actions"),
        "reactions": blocks("reactions"),
        "legendary": blocks("legendary_actions"),
        "notes": "",
    })
creatures.sort(key=lambda c: c["name"])

# --- Kompendium --------------------------------------------------------------------------------
entries = []


def add(category, index, title, sub, text):
    entries.append({"id": f"srd:{category}:{index}", "cat": category, "title": title, "sub": sub, "text": text})


LEVEL = {0: "Cantrip"}
for s in load("Spells"):
    level = LEVEL.get(s["level"], f"Level {s['level']}")
    school = s.get("school", {}).get("name", "")
    comps = ", ".join(s.get("components", []))
    if s.get("material"):
        comps += f" ({s['material']})"
    head = [
        f"[b]Casting Time:[/b] {s.get('casting_time', '')}" + (" (ritual)" if s.get("ritual") else ""),
        f"[b]Range:[/b] {s.get('range', '')}",
        f"[b]Components:[/b] {comps}",
        f"[b]Duration:[/b] {'Concentration, ' if s.get('concentration') else ''}{s.get('duration', '')}",
        f"[b]Classes:[/b] {names(s.get('classes', []))}",
    ]
    text = "\n".join(head) + "\n\n" + bb(s.get("desc", []))
    if s.get("higher_level"):
        text += "\n\n[b]At Higher Levels.[/b] " + bb(s["higher_level"])
    add("Zauber", s["index"], s["name"], f"{level} · {school}", text)

for e in load("Equipment"):
    cat = e.get("equipment_category", {}).get("name", "")
    facts = []
    cost = e.get("cost")
    if cost:
        facts.append(f"[b]Cost:[/b] {cost['quantity']} {cost['unit']}")
    if e.get("weight"):
        facts.append(f"[b]Weight:[/b] {e['weight']} lb.")
    if e.get("damage"):
        facts.append(f"[b]Damage:[/b] {e['damage']['damage_dice']} {e['damage']['damage_type']['name']}")
    if e.get("two_handed_damage"):
        facts.append(f"[b]Two-Handed:[/b] {e['two_handed_damage']['damage_dice']}")
    if e.get("range") and e["range"].get("long"):
        facts.append(f"[b]Range:[/b] {e['range']['normal']}/{e['range']['long']} ft.")
    if e.get("properties"):
        facts.append(f"[b]Properties:[/b] {names(e['properties'])}")
    if e.get("armor_class"):
        a = e["armor_class"]
        value = str(a.get("base"))
        if a.get("dex_bonus"):
            value += " + Dex" + (f" (max {a['max_bonus']})" if a.get("max_bonus") else "")
        facts.append(f"[b]Armor Class:[/b] {value}")
    if e.get("str_minimum"):
        facts.append(f"[b]Strength:[/b] {e['str_minimum']}")
    if e.get("stealth_disadvantage"):
        facts.append("[b]Stealth:[/b] Disadvantage")
    if e.get("speed"):
        facts.append(f"[b]Speed:[/b] {e['speed']['quantity']} {e['speed']['unit']}")
    if e.get("capacity"):
        facts.append(f"[b]Capacity:[/b] {e['capacity']}")
    if e.get("contents"):
        facts.append("[b]Contents:[/b] " + ", ".join(f"{c['quantity']}× {c['item']['name']}" for c in e["contents"]))
    text = "\n".join(facts)
    if e.get("desc"):
        text += "\n\n" + bb(e["desc"])
    if e.get("special"):
        text += "\n\n" + bb(e["special"])
    sub = e.get("category_range") or e.get("armor_category") or e.get("gear_category", {}).get("name") \
        or e.get("tool_category") or e.get("vehicle_category") or cat
    add("Ausrüstung", e["index"], e["name"], sub if isinstance(sub, str) else cat, text.strip())

for m in load("Magic-Items"):
    desc = m.get("desc", [])
    sub = desc[0] if desc else m.get("rarity", {}).get("name", "")
    add("Magische Gegenstände", m["index"], m["name"], sub, bb(desc[1:] if len(desc) > 1 else desc))

for c in load("Conditions"):
    add("Zustände", c["index"], c["name"], "Condition", bb(c.get("desc", [])))

for r in load("Rule-Sections"):
    add("Regeln", r["index"], r["name"], "Rules", bb(r.get("desc", "")))

for f in load("Features"):
    sub = f"{f.get('class', {}).get('name', '')} {f.get('level', '')}".strip()
    if f.get("subclass"):
        sub += f" · {f['subclass']['name']}"
    add("Klassenmerkmale", f["index"], f["name"], sub, bb(f.get("desc", [])))

for t in load("Traits"):
    add("Volksmerkmale", t["index"], t["name"], names(t.get("races", [])) or "Trait", bb(t.get("desc", [])))

for r in load("Races"):
    parts = [f"[b]Speed:[/b] {r.get('speed')} ft.",
             "[b]Ability Bonuses:[/b] " + ", ".join(f"{a['ability_score']['name']} +{a['bonus']}" for a in r.get("ability_bonuses", [])),
             f"[b]Size.[/b] {r.get('size_description', '')}", f"[b]Age.[/b] {r.get('age', '')}",
             f"[b]Alignment.[/b] {r.get('alignment', '')}", f"[b]Languages.[/b] {r.get('language_desc', '')}",
             "[b]Traits:[/b] " + names(r.get("traits", []))]
    add("Völker", r["index"], r["name"], "Race", "\n\n".join(parts))

for c in load("Classes"):
    parts = [f"[b]Hit Die:[/b] d{c.get('hit_die')}",
             "[b]Saving Throws:[/b] " + names(c.get("saving_throws", [])),
             "[b]Proficiencies:[/b] " + names(c.get("proficiencies", []))]
    for choice in c.get("proficiency_choices", []):
        parts.append("[b]Choose:[/b] " + choice.get("desc", ""))
    add("Klassen", c["index"], c["name"], "Class", "\n".join(parts))

for s in load("Subclasses"):
    add("Klassen", s["index"], s["name"], f"{s.get('class', {}).get('name', '')} · {s.get('subclass_flavor', '')}", bb(s.get("desc", [])))

for f in load("Feats"):
    add("Talente", f["index"], f["name"], "Feat", bb(f.get("desc", [])))

for b in load("Backgrounds"):
    feature = b.get("feature", {})
    text = "[b]Skills:[/b] " + names(p for p in b.get("starting_proficiencies", []))
    if feature:
        text += f"\n\n[b]{feature.get('name', '')}.[/b] " + bb(feature.get("desc", []))
    add("Hintergründe", b["index"], b["name"], "Background", text)

for s in load("Skills"):
    add("Regeln", "skill-" + s["index"], s["name"], f"Skill · {s.get('ability_score', {}).get('name', '')}", bb(s.get("desc", [])))

for d in load("Damage-Types"):
    add("Regeln", "damage-" + d["index"], d["name"] + " Damage", "Damage Type", bb(d.get("desc", [])))

for w in load("Weapon-Properties"):
    add("Regeln", "weapon-" + w["index"], w["name"], "Weapon Property", bb(w.get("desc", [])))

for l in load("Languages"):
    add("Regeln", "language-" + l["index"], l["name"], f"Language · {l.get('type', '')}",
        f"[b]Typical Speakers:[/b] {', '.join(l.get('typical_speakers', []))}\n[b]Script:[/b] {l.get('script') or '—'}")

out.mkdir(parents=True, exist_ok=True)
(out / "creatures.json").write_text(json.dumps(creatures, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
(out / "compendium.json").write_text(json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
print(len(creatures), "Kreaturen,", len(entries), "Kompendium-Einträge")
