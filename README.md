# FakeOfEmpires

An age of empires inspired game.

---

## 🎮 Projektübersicht

Ein Echtzeit-Strategiespiel, das sich in Regeln und Optik eng an Age of Empires 1 hält. Alle Grafiken, Töne und Musikstücke sind eigene Werke, es sind keine Originaldateien enthalten.

- **Engine:** Godot 4.8 (`config_version=5`)
- **Skriptsprache:** GDScript (statisch typisiert)
- **Dimension:** 2D, isometrisch (Kachel 64×32)
- **Renderer:** Forward+ (Desktop Vulkan / D3D12 / Metal)
- **Tests:** Eingebauter Headless-SceneTree-Testrunner (`tests/run_tests.gd`)

### Stand

1. **Spielbarer Kern (umgesetzt):** Zufallskarte, Wegfindung, Sammeln von Nahrung, Holz, Stein und Gold, Dorfzentrum, Haus, Getreidespeicher und Lagergrube, Ausbildung von Dorfbewohnern, Nomadenstart
2. **Zeitalter und Kampf (umgesetzt):** vier Zeitalter, rund 65 Technologien, 38 Einheiten samt Aufwertungen, Türme, Mauern, Belagerungswaffen, Priester, Schiffe, Jagd, Fischerei, Bauernhöfe
3. **Vollständige Partie (umgesetzt):** bis zu 7 Computergegner in fünf Schwierigkeitsgraden, Bündnisse, Kriegsnebel, Sieg durch Eroberung, Weltwunder, Artefakte oder Ruinen, Speichern und Laden, Endstand
4. **Langzeitspaß (umgesetzt):** zwölf Zivilisationen mit eigenen Boni und vier Baustilen, Seehandel und Tribut, Hügel mit Kampfvorteil, Hochland und Inselkarten, drei Kampagnen mit 15 Missionen, Karteneditor mit eigenen Szenarien, Mehrspieler im Netzwerk, Töne und Musik

---

## 🚀 Schnellstart

```bash
godot --editor --path .          # im Editor öffnen
godot --path .                   # direkt spielen
godot --path . -- --units=200    # Lasttest mit 200 Dorfbewohnern
```

---

## 🖥️ Steuerung

| Eingabe | Wirkung |
| --- | --- |
| Linksklick / Rahmen | auswählen (mit Umschalt erweitern) |
| Doppelklick | alle gleichen Einheiten im Bild |
| Rechtsklick | gehen, sammeln, bauen, reparieren, jagen, angreifen, bekehren, heilen, an Bord gehen |
| Rechtsklick an Land mit Transportschiff | Truppen ausladen |
| WASD / Pfeiltasten / Bildschirmrand / mittlere Maustaste | scrollen |
| Mausrad | Zoom |
| `B`, dann Buchstabe auf dem Knopf | Gebäude wählen (`H` Haus, `K` Kaserne, `M` Markt, `T` Turm …) |
| Mauer: linke Maustaste halten und ziehen | Mauerlinie bauen |
| Umschalt beim Bauen | mehrere Gebäude hintereinander setzen |
| `C` / Buchstabe auf dem Knopf / `X` | Dorfbewohner ausbilden / Einheit oder Forschung / Abbruch oder Halt |
| `H` | Dorfzentrum auswählen |
| `.` | nächster untätiger Dorfbewohner |
| `Strg` + `0`–`9` / `0`–`9` | Gruppe festlegen / wählen |
| Handelsboot: Rechtsklick auf fremdes Dock | Seehandel (Ware über die Knöpfe wählen) |
| Knopf „Tribut“ am Markt | Rohstoffe an andere Spieler schicken |
| `G` | Stellung halten |
| `Eingabe` | Nachricht schreiben (allein wirken die Geheimwörter des Originals) |
| `Entf` | ausgewähltes Objekt löschen |
| `+` / `-` | Spieltempo |
| `F5` / `F9` | Schnell speichern / Schnellspeicherung laden |
| `F3` / `Esc` | Pause / Abbrechen und Menü |
| `F11` oder `Alt + Enter` | Vollbild ↔ Fenster |

---

## 🗺️ Karteneditor und Szenarien

„Karteneditor“ im Hauptmenü öffnet eine leere oder zufällige Karte. Links wird gemalt und gesetzt, die rechte Maustaste löscht, `Strg + Z` macht rückgängig. „Spieler“ legt Zivilisation, Team, Zeitalter, Rohstoffe und Verhalten fest, „Auftrag“ den Text und die Ziele. „Testen“ spielt die Karte sofort, danach geht es zurück in den Editor. Gespeicherte Szenarien stehen im Hauptmenü unter „Szenarien“ und liegen im Benutzerordner unter `szenarien/`.

## 🌐 Mehrspieler

Eine Person eröffnet die Partie. Alle anderen im selben Netz sehen sie in der Liste oder geben die Adresse ein. Über das Internet muss der UDP-Anschluss 24517 zum Spielleiter weitergeleitet sein. Karte, Größe und übrige Regeln kommen aus dem Hauptmenü des Spielleiters. Bis zu acht Plätze, freie Plätze können Computer füllen. Verlässt jemand die Partie, übernimmt der Computer.

Alle Rechner spielen dieselbe Simulation, übertragen werden nur Befehle. Prüfsummen erkennen Abweichungen, dann schickt der Spielleiter den ganzen Spielstand neu. Alle brauchen dieselbe Spielversion.

---

## 🏗️ Projektstruktur

```text
scripts/
├── main.gd        # Spielschleife: feste Simulationsschritte, verbindet alles
├── core/          # Autoloads: Partien, Ton, Netzwerk, Vollbild; Spielstände
├── editor/        # Karteneditor
├── sim/           # Reine Spiellogik ohne Nodes, nur über Befehle steuerbar
│   ├── game_data.gd  # Einheiten, Gebäude, Technologien, alle Werte
│   ├── sim_world.gd  # Welt, Befehle, Wirtschaft
│   ├── civ_data.gd   # Zivilisationen
│   ├── campaigns.gd  # Kampagnen und Missionen
│   ├── sim_goals.gd  # Ziele von Szenarien
│   ├── map_generator.gd # Zufallskarten
│   ├── map_editing.gd   # Änderungen an Karten
│   ├── sim_combat.gd # Kampf, Jagd, Priester
│   ├── sim_ai.gd     # Computergegner
│   ├── sim_vision.gd # Kriegsnebel
│   ├── sim_victory.gd # Siegbedingungen und Punkte
│   └── sim_save.gd   # Speichern und Laden
├── view/          # Darstellung, Kamera, Maus- und Tastatureingabe
└── ui/            # Bedienleiste und Übersichtskarte, Startmenü, Endstand
tools/
├── render_sprites.gd # Erzeugt alle Grafiken aus einfachen 3D-Formen
└── make_sounds.py    # Erzeugt alle Töne und Musikstücke
```

Die Simulation läuft mit 20 festen Schritten pro Sekunde. Gleicher Startwert und gleiche Befehle ergeben immer dieselbe Partie. Das ist die Grundlage für Mehrspieler und Aufzeichnungen.

Spielstände liegen im Benutzerordner von Godot unter `saves/` (Windows: `%APPDATA%\Godot\app_userdata\FakeOfEmpires\saves`). Alle fünf Minuten wird automatisch gespeichert.

### Grafiken neu erzeugen

```bash
godot --path . --rendering-method gl_compatibility --script res://tools/render_sprites.gd
# nur einzelne: ... --script res://tools/render_sprites.gd -- legion temple
```

### Töne neu erzeugen

Braucht Python mit `numpy` und `scipy` sowie `ffmpeg`:

```bash
python tools/make_sounds.py
```

---

## 🧪 Tests ausführen

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

---

## 📦 Git LFS & Git Hooks

- **Git LFS:** Für Binär-Assets (`.png`, `.jpg`, `.webp`, `.ogg`, `.wav`, `.mp3`, `.glb`, `.gltf`, `.blend`, `.fbx`, `.psd`) vorkonfiguriert.
- **Post-Commit Hook:** Synchronisiert SemVer-Versionsbumps automatisch in `project.godot` (`config/version="X.Y.Z"`).
- **Pre-Push Hook:** Führt bei aktivem Test-Gate automatisch den Godot Headless-Testrunner aus.