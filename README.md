# Dungeon Copilot

Werkzeug für Spielleiter, um D&D-Runden an einem Tisch mit eingelassenem TV zu leiten. Gebaut mit Godot 4.7.

## Starten

```sh
godot --path .        # Prototyp starten
godot --path . -e     # Projekt im Godot-Editor öffnen
```

## Stand

Funktional sind die Arbeitsbereiche **Spiel leiten**, **Kampagnen**, **Karten** und **Einstellungen**;
die übrigen sind Platzhalter.

**Einstellungen › TV-Kalibrierung:** Auf dem TV erscheint ein weißes Prüfquadrat mit bekannter
Kantenlänge in Pixeln. Die mit dem Lineal gemessene Länge eintragen, dazu die gewünschte Größe eines
5-ft-Feldes (Standard 25,4 mm). Unter „Spiel leiten" stellt „Maßstabsgetreu" den TV dann so ein, dass
ein Feld genau diese Größe hat. Die Kalibrierung gilt für den TV in der verwendeten Auflösung.

**Karten:** Die globale Kartenbibliothek. Bilder (PNG, JPG, WebP) und animierte Karten (MP4, WebM,
MOV, MKV) importieren (Knopf oder Drag & Drop), suchen, umbenennen, löschen und das Raster ausrichten
(Feldgröße oder Felderanzahl, Versatz). Rasteränderungen wirken sofort auf alle Szenen mit dieser Karte.
Animierte Karten laufen stumm in Endlosschleife und nur, solange ihre Szene sichtbar ist.

**Kampagnen:** Kampagnen, Sessions und Szenen anlegen, umbenennen und löschen. „Session spielen" öffnet
die gewählte Session unter „Spiel leiten".

**Spiel leiten:**
- Rechts unter „Spieleranzeige (TV)" den Bildschirm wählen und die Spieleranzeige öffnen.
- Szene in der Liste anklicken = Vorschau für den DM. „Diese Szene auf dem TV zeigen" schaltet sie live.
- Der gelbe Rahmen in der DM-Ansicht zeigt den Ausschnitt, den der TV gerade darstellt.
- Bild oder Video ins Fenster ziehen: Es wird in die Kartenbibliothek importiert und als neue Szene
  in die aktive Session gelegt.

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
settings.json                          aktive Kampagne/Session, TV-Kalibrierung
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
müsste zusätzlich dav1d eingebaut werden). Dekodiert wird in Software: Das Addon schaltet
VideoToolbox auf dem Mac derzeit selbst ab.

Neu bauen (Stand Commit `e13b123`, braucht Xcode Command Line Tools und `scons`):

```sh
git clone https://codeberg.org/gllm/gd-hwvideo && cd gd-hwvideo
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

- `src/app/` – DM-Hauptfenster mit Navigation zwischen den Arbeitsbereichen
- `src/data/` – Datenmodell und `Library` (Autoload): Laden, Speichern, Kartenimport
- `src/campaign/` – Arbeitsbereich „Kampagnen"
- `src/maps/` – Arbeitsbereich „Karten" (Kartenbibliothek)
- `src/settings/` – Arbeitsbereich „Einstellungen" (TV-Kalibrierung)
- `src/map/` – gemeinsame Bausteine: Kartendarstellung (`map_backdrop`), Pan/Zoom-Ansicht (`pan_zoom_view`)
- `src/play/` – Szene (`map_scene`), Nebel (`fog_layer`), DM-Ansicht (`map_view`), TV-Fenster (`player_window`)
- `src/shaders/` – Nebel, Raster und die prozeduralen Demo-Karten

Beide Fenster laufen in einem Prozess. Jede Szene lebt in einer eigenen `World2D`; DM-Ansicht und
TV-Fenster rendern dieselbe Welt mit eigener Kamera. Was nur der DM sieht (versteckte Figuren,
durchsichtiger Nebel) und was nur die Spieler sehen (deckender Nebel), regeln Sichtbarkeits-Layer.
