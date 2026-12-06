# Dungeon Copilot

Werkzeug für Spielleiter, um D&D-Runden an einem Tisch mit eingelassenem TV zu leiten. Gebaut mit Godot 4.7.

## Starten

```sh
godot --path .        # Prototyp starten
godot --path . -e     # Projekt im Godot-Editor öffnen
```

## Stand

Funktional sind die Arbeitsbereiche **Spiel leiten** und **Kampagnen**; die übrigen sind Platzhalter.

**Kampagnen:** Kampagnen, Sessions und Szenen anlegen, umbenennen und löschen. „Session spielen" öffnet
die gewählte Session unter „Spiel leiten".

**Spiel leiten:**
- Rechts unter „Spieleranzeige (TV)" den Bildschirm wählen und die Spieleranzeige öffnen.
- Szene in der Liste anklicken = Vorschau für den DM. „Diese Szene auf dem TV zeigen" schaltet sie live.
- Der gelbe Rahmen in der DM-Ansicht zeigt den Ausschnitt, den der TV gerade darstellt.
- Bilddatei (PNG, JPG, WebP) ins Fenster ziehen: Sie wird in die Kartenbibliothek importiert und als
  neue Szene in die aktive Session gelegt.

| Bedienung in der Karte | |
|---|---|
| Mausrad / Pinch | Zoomen |
| Rechte oder mittlere Maustaste ziehen, Zwei-Finger-Scroll | Verschieben |
| Figur ziehen | Bewegen (rastet ein, mit Alt frei) |
| Entf / Rücktaste | Ausgewählte Figur löschen |
| Esc im Spielerfenster | Vollbild verlassen |

## Daten

Alles wird automatisch gespeichert (rund eine Sekunde nach jeder Änderung und beim Beenden), als
lesbare JSON-Dateien unter `~/Library/Application Support/Dungeon Copilot/library/`:

```
settings.json                          zuletzt aktive Kampagne und Session
maps/<id>/map.json + Kartendatei       globale Kartenbibliothek
campaigns/<id>/campaign.json           Name, Sessions, Reihenfolge der Szenen
campaigns/<id>/scenes/<id>.json        Szene: Karte, Figuren, Einstellungen
campaigns/<id>/scenes/<id>.fog.png     Nebel der Szene
```

Szenen gehören der Kampagne; Sessions verweisen nur per ID darauf. Gelöschtes landet im Papierkorb.
Mit der Umgebungsvariable `DUNGEON_COPILOT_DATA` lässt sich ein anderer Datenordner verwenden.

## Aufbau

- `src/app/` – DM-Hauptfenster mit Navigation zwischen den Arbeitsbereichen
- `src/data/` – Datenmodell und `Library` (Autoload): Laden, Speichern, Kartenimport
- `src/campaign/` – Arbeitsbereich „Kampagnen"
- `src/play/` – Szene (`map_scene`), Nebel (`fog_layer`), DM-Ansicht (`map_view`), TV-Fenster (`player_window`)
- `src/shaders/` – Nebel, Raster und die prozeduralen Demo-Karten

Beide Fenster laufen in einem Prozess. Jede Szene lebt in einer eigenen `World2D`; DM-Ansicht und
TV-Fenster rendern dieselbe Welt mit eigener Kamera. Was nur der DM sieht (versteckte Figuren,
durchsichtiger Nebel) und was nur die Spieler sehen (deckender Nebel), regeln Sichtbarkeits-Layer.
