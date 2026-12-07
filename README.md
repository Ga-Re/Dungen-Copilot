# Dungeon Copilot

Werkzeug für Spielleiter, um D&D-Runden an einem Tisch mit eingelassenem TV zu leiten. Gebaut mit Godot 4.7.

## Starten

```sh
godot --path .        # Prototyp starten
godot --path . -e     # Projekt im Godot-Editor öffnen
```

## Stand

Alle sieben Arbeitsbereiche sind funktional: **Spiel leiten**, **Kampagnen**, **Karten**, **Assets**,
**Kreaturen**, **Spieler** und **Kompendium**. Die **Einstellungen** öffnen sich über das Zahnrad
oben rechts als eigenes Fenster (Bereiche links, Gruppen aus Zeilen rechts).

**Oberfläche:** Vier Zeilen – Titelleiste (Rückgängig/Wiederholen, Dokument, Speicherstand, TV-Schaltfläche,
Menü „Fenster", Zahnrad), Ribbon (Arbeitsbereichs-Umschalter, Reiter, Werkzeuggruppen), Dock-Bereich
(Arbeitsfläche in der Mitte, Panels links und rechts über die ganze Höhe, unten dazwischen: einklappbar – fährt die Maus in der eingeklappten Leiste über ein Symbol, fährt das Panel vorübergehend aus –,
durch Herausziehen als eigenes, rahmenloses Fenster ablösbar,
am Kopf ziehbar – an eine andere Stelle, in eine andere Zone oder als neue Spalte neben eine
vorhandene, auch aus einem abgelösten Fenster zurück; Anordnung wird je Arbeitsbereich gemerkt) und Statusleiste. Werkzeuge stehen nur im Ribbon. Themen
Dunkel, Hell und Pergament unter Einstellungen (gilt nach Neustart).

**Skalierung:** Die Oberfläche folgt der Skalierung des Bildschirms (Retina) und lässt sich unter
Einstellungen › Darstellung von 75 % bis 200 % einstellen; das gilt für alle Fenster außer der Spieleranzeige.

**Karteneditor:** Ein Doppelklick auf eine Karte (oder der Reiter „Editor") zeigt sie groß auf der
Arbeitsfläche, um das Raster auszurichten und ihre Angaben zu pflegen.

**Asset-Editor:** Lichtquellen leuchten (samt Flackern) und Klänge laufen, solange „Effekte" im Ribbon an ist.

**Filter:** Karten und Assets tragen Typ, Subtyp, Biom und Tags (Karten zusätzlich eine Beschreibung).
Gefiltert wird über die Auswahlfelder neben der Suche oder im Browser; die Suche durchsucht alle Felder.

**Assets:** Bilder, Videos (auch WebM mit Transparenz) und Klänge importieren. Jedes Asset kann
leuchten (Radius, Farbe, Flackern) und klingen (Hörweite, Lautstärke, Schleife). Im Reiter „Editor"
werden Baugruppen aus mehreren Assets zusammengesetzt. „In die Szene" setzt ein Asset per Klick auf
die Karte; dort lässt es sich ziehen, mit R drehen und in den Eigenschaften anpassen.

**Regelwerk:** Unter Einstellungen wählbar: D&D 2024 (SRD 5.2, Standard) oder D&D 2014 (SRD 5.1).
Bestiarium und Kompendium zeigen die gewählte Ausgabe.

**Kreaturen:** Bestiarium mit den Kreaturen des SRD (englisch; 341 bzw. 334) und eigenen NSCs samt
Wertekasten. „Auf die Karte" legt eine Figur mit eigenen Trefferpunkten an.

**Spieler:** Charakterbögen mit abgeleiteten Werten (Modifikatoren, Übungsbonus, Rettungswürfe,
Fertigkeiten, passive Wahrnehmung). Dunkelsicht und Werte übernimmt die Figur auf der Karte.

**Kompendium:** Volltextsuche über die SRD-Einträge (1271 bzw. 1504; Zauber, Gegenstände, Regeln, Zustände …) und
eigene Notizen. Die Suche läuft in einem eigenen Thread.

**Licht und Dunkelheit:** In dunklen Szenen (Ribbon „Aufbau") sieht die Gruppe auf dem TV nur, was
beleuchtet ist oder in der Dunkelsicht einer Spielerfigur liegt; Wände und geschlossene Türen werfen
Schatten. Der DM sieht dunkle Szenen aufgehellt. Türen öffnet ein Klick mit dem Auswahlwerkzeug.
Wetter (Regen, Schnee, Glut, Nebelschwaden) läuft als GPU-Partikel (`weather_layer`).

**Kampf:** Initiative-Panel (alle würfeln, nächster Zug, TP und Zustände), Würfel-Panel
(`2d6+3`, `4d6kh3`, Vorteil/Nachteil) und Protokoll. Änderungen an der Szene lassen sich mit
Cmd+Z / Cmd+Shift+Z zurücknehmen.

**TV-Schaltfläche (Titelleiste):** Ein Klick lässt die Einstellungen der Spieleranzeige herausfahren:
Anzeige öffnen, Bildschirm, Vollbild, Lautstärke und die Kalibrierung. Auf dem TV erscheint ein weißes Prüfquadrat mit bekannter
Kantenlänge in Pixeln. Die mit dem Lineal gemessene Länge eintragen, dazu die gewünschte Größe eines
5-ft-Feldes (Standard 25,4 mm). „Maßstab anwenden" (oder „Maßstab" im Ribbon) stellt den TV dann so ein, dass
ein Feld genau diese Größe hat. Die Kalibrierung gilt für den TV in der verwendeten Auflösung.

**Karten:** Die globale Kartenbibliothek. Bilder (PNG, JPG, WebP) und animierte Karten (MP4, WebM,
MOV, MKV) importieren (Knopf oder Drag & Drop), suchen, umbenennen, löschen und das Raster ausrichten
(Feldgröße oder Felderanzahl, Versatz). Rasteränderungen wirken sofort auf alle Szenen mit dieser Karte.
Animierte Karten laufen stumm in Endlosschleife und nur, solange ihre Szene sichtbar ist.

**Kampagnen:** Kampagnen, Sessions und Szenen anlegen, umbenennen und löschen. „Session spielen" öffnet
die gewählte Session unter „Spiel leiten".

**Spiel leiten:**
- Über die TV-Schaltfläche oben rechts den Bildschirm wählen und die Spieleranzeige öffnen.
- Szene in der Liste anklicken = Vorschau für den DM. „Diese Szene auf dem TV zeigen" schaltet sie live.
- Der gelbe Rahmen in der DM-Ansicht zeigt den Ausschnitt, den der TV gerade darstellt.
- Bild oder Video ins Fenster ziehen: Es wird in die Kartenbibliothek importiert und als neue Szene
  in die aktive Session gelegt.

**Dynamische Sicht:** Mit „Wand" Wände setzen (Klick = Punkt, Doppelklick oder Enter =
fertig, Esc = verwerfen; rastet auf Ecken und Kantenmitten, mit Alt frei). Spielerfiguren sehen bis
zur eingestellten Sichtweite und nur bis zur nächsten Wand. Auf dem TV ist Unerkundetes im Nebel,
bereits Erkundetes bleibt abgedunkelt sichtbar, und Gegner außerhalb der aktuellen Sicht werden
ausgeblendet. Der DM sieht immer alles. Ohne „Dynamische Sicht" gilt der Nebel rein manuell (Pinsel).

**Klippen:** Mit „Klippe" die Oberkante wie eine Wand zeichnen. Die kurzen Striche an der Linie
zeigen bergab (in Zeichenrichtung rechts); ein Klick mit dem Klippen-Werkzeug auf eine vorhandene
Klippe dreht sie um. Von unten blockiert die Klippe die Sicht wie eine Wand. Von oben sieht man
hinab, aber direkt hinter der Kante liegt ein toter Streifen: Er ist so breit wie der Abstand der
Figur zur Kante mal Klippenhöhe in Feldern (Augenhöhe = 1 Feld). Wer an der Kante steht, sieht bis
ganz nach unten. Die Höhe neuer Klippen wird rechts unter „Nebel" eingestellt. „Wand/Klippe
löschen" entfernt beides per Klick. Pro Szene werden bis zu 128 Klippenabschnitte ausgewertet.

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
settings.json                          aktive Kampagne/Session, TV-Kalibrierung, Thema, Panel-Anordnung
assets/<id>/entry.json + Datei         Asset-Bibliothek
creatures/, characters/, notes/        eigene NSCs, Charakterbögen, Kompendium-Notizen
maps/<id>/map.json + Kartendatei       globale Kartenbibliothek (plus thumb.png)
campaigns/<id>/campaign.json           Name, Sessions, Reihenfolge der Szenen
campaigns/<id>/scenes/<id>.json        Szene: Karte, Figuren, Einstellungen
campaigns/<id>/scenes/<id>.fog.png     Nebel der Szene
```

Szenen gehören der Kampagne; Sessions verweisen nur per ID darauf. Gelöschtes landet im Papierkorb.
Mit der Umgebungsvariable `DUNGEON_COPILOT_DATA` lässt sich ein anderer Datenordner verwenden.

## Animierte Karten (Addon gd-hwvideo)

Godot spielt selbst nur Ogg Theora. MP4/WebM übernimmt das Addon unter `addons/gd-hwvideo/`
([Quelle](https://codeberg.org/gllm/gd-hwvideo), MIT; mitgeliefertes FFmpeg LGPL 2.1+). Es liegt als
fertiger Build für macOS (Apple Silicon) im Repo; auf anderen Plattformen startet die App ohne
Video-Unterstützung. Unterstützte Codecs: H.264, HEVC, VP8, VP9, ProRes. AV1 geht nicht (dafür
müsste zusätzlich dav1d eingebaut werden).

Das Original schaltet die Hardware-Dekodierung (VideoToolbox) auf dem Mac für alle gängigen Codecs
ab. Der Build hier enthält deshalb einen kleinen Patch (`addons/gd-hwvideo/local-videotoolbox.patch`):
Mit der Umgebungsvariable `GD_HWVIDEO_VT=1` wird VideoToolbox doch verwendet. Die App setzt sie
anhand der Einstellung „Hardware-Dekodierung" (Standard: an). Im Test sparte das rund 40 % CPU-Zeit.

Neu bauen (Stand Commit `e13b123`, braucht Xcode Command Line Tools und `scons`):

```sh
git clone https://codeberg.org/gllm/gd-hwvideo && cd gd-hwvideo
git apply /pfad/zum/projekt/addons/gd-hwvideo/local-videotoolbox.patch
git submodule update --init --depth 1 extern/godot-cpp extern/ffmpeg
(cd extern/ffmpeg && ./configure --prefix="$PWD/../ffmpeg-install/macos-arm64" --arch=arm64 --cc=clang \
  --enable-shared --disable-static --enable-pic --disable-programs --disable-doc --disable-network \
  --disable-avdevice --disable-avfilter --disable-everything --disable-autodetect --enable-zlib \
  --enable-videotoolbox --enable-audiotoolbox \
  --enable-decoder=h264,hevc,vp8,vp9,av1,mpeg4,mpeg2video,theora,prores,aac,mp3,vorbis,opus,flac,pcm_s16le,pcm_f32le \
  --enable-hwaccel=h264_videotoolbox,hevc_videotoolbox,vp9_videotoolbox,av1_videotoolbox,prores_videotoolbox \
  --enable-demuxer=matroska,mov,avi,ogg,flv,mpegts,mpegps \
  --enable-parser=h264,hevc,vp8,vp9,av1,mpeg4video,aac,opus,vorbis \
  --enable-protocol=file --enable-swscale --enable-swresample --disable-debug --enable-optimizations \
  && make -j8 install)
scons target=template_release && scripts/package_addon.sh
```

Danach `dist/gd-hwvideo/addons/gd-hwvideo` ins Projekt kopieren. Zwei Nacharbeiten waren nötig: Das
Paketskript schreibt die FFmpeg-Pfade nicht um, wenn der Prefix `..` enthält (mit `install_name_tool`
auf `@rpath/…` ändern und mit `codesign --force -s -` neu signieren), und in `gd_hwvideo.gdextension`
zeigt `macos.debug.arm64` hier ebenfalls auf die Release-Bibliothek.

## Aufbau

- `src/app/` – DM-Hauptfenster (Titelleiste, Ribbon, Dock, Statusleiste)
- `src/ui/` – UI-Baukasten: Farb-Tokens und Themen (`look`), Icons, Ribbon, Dock-Panels, Katalogansicht
- `src/assets/`, `src/creatures/`, `src/players/`, `src/compendium/`, `src/rules/` – die weiteren Arbeitsbereiche und Regelhelfer
- `data/srd/2014`, `data/srd/2024` – SRD 5.1 und 5.2 (CC-BY-4.0), erzeugt mit `tools/build_srd.py`
- `src/data/` – Datenmodell und `Library` (Autoload): Laden, Speichern, Kartenimport
- `src/campaign/` – Arbeitsbereich „Kampagnen"
- `src/maps/` – Arbeitsbereich „Karten" (Kartenbibliothek)
- `src/settings/` – Einstellungsfenster; die TV-Einstellungen liegen in `src/play/tv_panel.gd`
- `src/map/` – gemeinsame Bausteine: Kartendarstellung (`map_backdrop`), Pan/Zoom-Ansicht (`pan_zoom_view`)
- `src/play/` – Szene (`map_scene`), Nebel (`fog_layer`), Sicht (`vision_layer`), DM-Ansicht (`map_view`),
  TV-Fenster (`player_window`)
- `src/shaders/` – Nebel, Raster und die prozeduralen Demo-Karten

Beide Fenster laufen in einem Prozess. Jede Szene lebt in einer eigenen `World2D`; DM-Ansicht und
TV-Fenster rendern dieselbe Welt mit eigener Kamera. Was nur der DM sieht (versteckte Figuren,
durchsichtiger Nebel) und was nur die Spieler sehen (deckender Nebel), regeln Sichtbarkeits-Layer.

Die dynamische Sicht läuft auf der GPU: Pro Spielerfigur steht ein 2D-Licht mit Schatten in einem
kleinen Render-Target, die Wände sind Schattenwerfer. Die so entstehende Sichtmaske lesen der
Nebel-Shader und die Figuren; sie wird außerdem laufend in die gespeicherte Erkundet-Maske addiert.
Klippen rechnet der Shader der beleuchteten Fläche (`vision_lit.gdshader`) pro Pixel aus: Schneidet
der Sichtstrahl eine Klippenkante, entscheidet der Strahlensatz, ob der Punkt im toten Streifen liegt.
