# FakeOfEmpires

An age of empires inspired game.

---

## 🎮 Projektübersicht

Ein Echtzeit-Strategiespiel, das sich in Regeln und Optik eng an Age of Empires 1 hält. Alle Grafiken sind eigene Werke, es sind keine Originaldateien enthalten.

- **Engine:** Godot 4.8 (`config_version=5`)
- **Skriptsprache:** GDScript (statisch typisiert)
- **Dimension:** 2D, isometrisch (Kachel 64×32)
- **Renderer:** Forward+ (Desktop Vulkan / D3D12 / Metal)
- **Tests:** Eingebauter Headless-SceneTree-Testrunner (`tests/run_tests.gd`)

### Stand

1. **Spielbarer Kern (umgesetzt):** Zufallskarte, Wegfindung, Sammeln von Nahrung, Holz, Stein und Gold, Dorfzentrum, Haus, Getreidespeicher und Lagergrube, Ausbildung von Dorfbewohnern, Nomadenstart
2. **Zeitalter und Kampf (umgesetzt):** vier Zeitalter, rund 65 Technologien, 38 Einheiten samt Aufwertungen, Türme, Mauern, Belagerungswaffen, Priester, Schiffe, Jagd, Fischerei, Bauernhöfe
3. **Vollständige Partie (umgesetzt):** bis zu 7 Computergegner in fünf Schwierigkeitsgraden, Bündnisse, fünf Kartentypen, Kriegsnebel, Sieg durch Eroberung, Weltwunder, Artefakte oder Ruinen, Speichern und Laden, Endstand
4. **Langzeitspaß:** weitere Zivilisationen, Kampagnen, Karteneditor, Mehrspieler, Ton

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
| `Entf` | ausgewähltes Objekt löschen |
| `+` / `-` | Spieltempo |
| `F5` / `F9` | Schnell speichern / Schnellspeicherung laden |
| `F3` / `Esc` | Pause / Abbrechen und Menü |
| `F11` oder `Alt + Enter` | Vollbild ↔ Fenster |

---

## 🏗️ Projektstruktur

```text
scripts/
├── main.gd        # Spielschleife: feste Simulationsschritte, verbindet alles
├── core/          # Autoloads: Pause, Tempo, Vollbild
├── sim/           # Reine Spiellogik ohne Nodes, nur über Befehle steuerbar
│   ├── game_data.gd  # Einheiten, Gebäude, Technologien, alle Werte
│   ├── sim_world.gd  # Welt, Befehle, Wirtschaft
│   ├── sim_combat.gd # Kampf, Jagd, Priester
│   ├── sim_ai.gd     # Computergegner
│   ├── sim_vision.gd # Kriegsnebel
│   ├── sim_victory.gd # Siegbedingungen und Punkte
│   └── sim_save.gd   # Speichern und Laden
├── view/          # Darstellung, Kamera, Maus- und Tastatureingabe
└── ui/            # Bedienleiste und Übersichtskarte, Startmenü, Endstand
tools/
└── render_sprites.gd # Erzeugt alle Grafiken aus einfachen 3D-Formen
```

Die Simulation läuft mit 20 festen Schritten pro Sekunde. Gleicher Startwert und gleiche Befehle ergeben immer dieselbe Partie. Das ist die Grundlage für Mehrspieler und Aufzeichnungen.

Spielstände liegen im Benutzerordner von Godot unter `saves/` (Windows: `%APPDATA%\Godot\app_userdata\FakeOfEmpires\saves`). Alle fünf Minuten wird automatisch gespeichert.

### Grafiken neu erzeugen

```bash
godot --path . --rendering-method gl_compatibility --script res://tools/render_sprites.gd
# nur einzelne: ... --script res://tools/render_sprites.gd -- legion temple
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