class_name Texts
extends RefCounted

## German names and descriptions for everything the player sees.

const MAP_TYPES: Array[String] = ["Binnenland", "Küste", "Kontinent", "Mittelmeer", "Wüste", "Hochland", "Große Inseln", "Kleine Inseln"]
const DIFFICULTIES: Array[String] = ["Am einfachsten", "Einfach", "Mittel", "Schwer", "Am schwersten"]
const AGES: Array[String] = ["Steinzeit", "Werkzeugzeit", "Bronzezeit", "Eisenzeit"]
const RESOURCES: Array[String] = ["Nahrung", "Holz", "Stein", "Gold"]

const NAMES: Dictionary = {
	&"villager": "Dorfbewohner",
	&"clubman": "Keulenkämpfer",
	&"axeman": "Axtkämpfer",
	&"short_swordsman": "Kurzschwertkämpfer",
	&"broad_swordsman": "Breitschwertkämpfer",
	&"long_swordsman": "Langschwertkämpfer",
	&"legion": "Legionär",
	&"hoplite": "Hoplit",
	&"phalanx": "Phalanx",
	&"centurion": "Zenturio",
	&"bowman": "Bogenschütze",
	&"improved_bowman": "Verbesserter Bogenschütze",
	&"composite_bowman": "Kompositbogenschütze",
	&"chariot_archer": "Streitwagenschütze",
	&"horse_archer": "Berittener Bogenschütze",
	&"heavy_horse_archer": "Schwerer berittener Bogenschütze",
	&"elephant_archer": "Elefantenschütze",
	&"scout": "Kundschafter",
	&"chariot": "Streitwagen",
	&"cavalry": "Kavallerie",
	&"heavy_cavalry": "Schwere Kavallerie",
	&"cataphract": "Kataphrakt",
	&"war_elephant": "Kriegselefant",
	&"stone_thrower": "Steinschleuder",
	&"catapult": "Katapult",
	&"heavy_catapult": "Schweres Katapult",
	&"ballista": "Balliste",
	&"helepolis": "Helepolis",
	&"priest": "Priester",
	&"trade_boat": "Handelsboot",
	&"merchant_ship": "Handelsschiff",
	&"fishing_boat": "Fischerboot",
	&"fishing_ship": "Fischereischiff",
	&"light_transport": "Leichtes Transportschiff",
	&"heavy_transport": "Schweres Transportschiff",
	&"scout_ship": "Kundschafterschiff",
	&"war_galley": "Kriegsgaleere",
	&"trireme": "Trireme",
	&"catapult_trireme": "Katapulttrireme",
	&"juggernaut": "Juggernaut",
	&"gazelle": "Gazelle",
	&"elephant": "Elefant",
	&"lion": "Löwe",
	&"alligator": "Alligator",
	&"artifact": "Artefakt",
	&"ruins": "Ruinen",
	&"town_center": "Dorfzentrum",
	&"house": "Haus",
	&"granary": "Getreidespeicher",
	&"storage_pit": "Lagergrube",
	&"barracks": "Kaserne",
	&"dock": "Hafen",
	&"market": "Markt",
	&"farm": "Bauernhof",
	&"archery_range": "Schießanlage",
	&"stable": "Stall",
	&"government_center": "Regierungszentrum",
	&"temple": "Tempel",
	&"academy": "Akademie",
	&"siege_workshop": "Belagerungswerkstatt",
	&"wonder": "Weltwunder",
	&"small_wall": "Kleine Mauer",
	&"medium_wall": "Mittlere Mauer",
	&"fortification": "Festungsmauer",
	&"watch_tower": "Wachturm",
	&"sentry_tower": "Spähturm",
	&"guard_tower": "Wehrturm",
	&"ballista_tower": "Ballistenturm",
	&"tree": "Baum",
	&"berries": "Beerenstrauch",
	&"gold": "Goldmine",
	&"stone": "Steinbruch",
	&"fish": "Fischschwarm",
	&"carcass": "Jagdbeute",
}

## Technology -> [name, effect, icon, badge]. The icon is a picture from
## assets/sprites/icons, a unit or a building.
const TECHS: Dictionary = {
	&"tool_age": ["Werkzeugzeit", "Neues Zeitalter mit neuen Gebäuden und Einheiten", "icons/axe", "Zeitalter"],
	&"bronze_age": ["Bronzezeit", "Neues Zeitalter mit neuen Gebäuden und Einheiten", "icons/shield", "Zeitalter"],
	&"iron_age": ["Eisenzeit", "Neues Zeitalter mit neuen Gebäuden und Einheiten", "icons/sword", "Zeitalter"],
	&"small_wall_tech": ["Kleine Mauer", "Erlaubt den Bau von Mauern", "buildings/small_wall", ""],
	&"medium_wall_tech": ["Mittlere Mauer", "Alle Mauern werden stärker", "buildings/medium_wall", ""],
	&"fortification_tech": ["Festungsmauer", "Alle Mauern werden noch stärker", "buildings/fortification", ""],
	&"watch_tower_tech": ["Wachturm", "Erlaubt den Bau von Türmen", "buildings/watch_tower", ""],
	&"sentry_tower_tech": ["Spähturm", "Alle Türme werden stärker", "buildings/sentry_tower", ""],
	&"guard_tower_tech": ["Wehrturm", "Alle Türme werden noch stärker", "buildings/guard_tower", ""],
	&"ballista_tower_tech": ["Ballistenturm", "Türme schießen schwere Bolzen", "buildings/ballista_tower", ""],
	&"toolworking": ["Werkzeugherstellung", "Nahkämpfer: +2 Angriff", "icons/sword", "+2"],
	&"metalworking": ["Metallverarbeitung", "Nahkämpfer: +2 Angriff", "icons/sword", "+2"],
	&"metallurgy": ["Metallurgie", "Nahkämpfer: +3 Angriff", "icons/sword", "+3"],
	&"leather_infantry": ["Lederrüstung für Infanterie", "Infanterie: +2 Rüstung", "units/clubman", "+2 Rüst."],
	&"scale_infantry": ["Schuppenrüstung für Infanterie", "Infanterie: +2 Rüstung", "units/short_swordsman", "+2 Rüst."],
	&"chain_infantry": ["Kettenhemd für Infanterie", "Infanterie: +2 Rüstung", "units/long_swordsman", "+2 Rüst."],
	&"leather_archers": ["Lederrüstung für Bogenschützen", "Bogenschützen: +2 Rüstung", "units/bowman", "+2 Rüst."],
	&"scale_archers": ["Schuppenrüstung für Bogenschützen", "Bogenschützen: +2 Rüstung", "units/improved_bowman", "+2 Rüst."],
	&"chain_archers": ["Kettenhemd für Bogenschützen", "Bogenschützen: +2 Rüstung", "units/composite_bowman", "+2 Rüst."],
	&"leather_cavalry": ["Lederrüstung für Kavallerie", "Kavallerie: +2 Rüstung", "units/scout", "+2 Rüst."],
	&"scale_cavalry": ["Schuppenrüstung für Kavallerie", "Kavallerie: +2 Rüstung", "units/cavalry", "+2 Rüst."],
	&"chain_cavalry": ["Kettenhemd für Kavallerie", "Kavallerie: +2 Rüstung", "units/heavy_cavalry", "+2 Rüst."],
	&"bronze_shield": ["Bronzeschild", "Infanterie: +1 Schutz vor Geschossen", "icons/shield", "+1"],
	&"iron_shield": ["Eisenschild", "Infanterie: +1 Schutz vor Geschossen", "icons/shield", "+1"],
	&"woodworking": ["Holzverarbeitung", "Schneller Holz fällen, Geschosse: +1 Reichweite", "resources/tree_0", "I"],
	&"artisanship": ["Kunsthandwerk", "Schneller Holz fällen, Geschosse: +1 Reichweite", "resources/tree_0", "II"],
	&"craftsmanship": ["Handwerkskunst", "Schneller Holz fällen, Geschosse: +1 Reichweite", "resources/tree_0", "III"],
	&"stone_mining": ["Steinabbau", "Schneller Stein abbauen", "resources/stone_0", "I"],
	&"siegecraft": ["Belagerungskunst", "Schneller Stein abbauen, Dorfbewohner beschädigen Mauern und Türme", "resources/stone_0", "II"],
	&"gold_mining": ["Goldabbau", "Schneller Gold abbauen", "resources/gold_0", "I"],
	&"coinage": ["Münzprägung", "Schneller Gold abbauen, Tribut ohne Gebühr", "resources/gold_0", "II"],
	&"domestication": ["Domestizierung", "Bauernhöfe: +75 Nahrung", "buildings/farm", "I"],
	&"plow": ["Pflug", "Bauernhöfe: +75 Nahrung", "buildings/farm", "II"],
	&"irrigation": ["Bewässerung", "Bauernhöfe: +75 Nahrung", "buildings/farm", "III"],
	&"wheel": ["Rad", "Dorfbewohner werden schneller, erlaubt Streitwagen", "icons/wheel", ""],
	&"writing": ["Schrift", "Zeigt, was Verbündete sehen", "buildings/government_center", ""],
	&"architecture": ["Architektur", "Gebäude: +20 % Trefferpunkte und kürzere Bauzeit", "icons/hammer", ""],
	&"nobility": ["Adel", "Berittene Einheiten: +15 % Trefferpunkte", "units/cavalry", "+15 % TP"],
	&"aristocracy": ["Aristokratie", "Einheiten der Akademie: +25 % Tempo", "units/hoplite", "Tempo"],
	&"alchemy": ["Alchemie", "Geschosse: +1 Angriff", "icons/flame", "+1"],
	&"ballistics": ["Ballistik", "Schützen treffen auch bewegte Ziele", "icons/arrow", ""],
	&"engineering": ["Ingenieurskunst", "Belagerungswaffen: +2 Reichweite", "units/catapult", "+2 RW"],
	&"axe": ["Kampfaxt", "Keulenkämpfer werden zu Axtkämpfern", "units/axeman", ""],
	&"shortsword": ["Kurzschwert", "Erlaubt Kurzschwertkämpfer", "units/short_swordsman", ""],
	&"broadsword": ["Breitschwert", "Verbessert Kurzschwertkämpfer", "units/broad_swordsman", ""],
	&"longsword": ["Langschwert", "Verbessert Breitschwertkämpfer", "units/long_swordsman", ""],
	&"legion_tech": ["Legion", "Verbessert Langschwertkämpfer", "units/legion", ""],
	&"improved_bow": ["Verbesserter Bogen", "Erlaubt verbesserte Bogenschützen", "units/improved_bowman", ""],
	&"composite_bow": ["Kompositbogen", "Verbessert die verbesserten Bogenschützen", "units/composite_bowman", ""],
	&"heavy_horse_archer_tech": ["Schwere berittene Bogenschützen", "Verbessert berittene Bogenschützen", "units/heavy_horse_archer", ""],
	&"heavy_cavalry_tech": ["Schwere Kavallerie", "Verbessert Kavallerie", "units/heavy_cavalry", ""],
	&"cataphract_tech": ["Kataphrakt", "Verbessert schwere Kavallerie", "units/cataphract", ""],
	&"catapult_tech": ["Katapult", "Verbessert Steinschleudern", "units/catapult", ""],
	&"heavy_catapult_tech": ["Schweres Katapult", "Verbessert Katapulte", "units/heavy_catapult", ""],
	&"helepolis_tech": ["Helepolis", "Verbessert Ballisten", "units/helepolis", ""],
	&"phalanx_tech": ["Phalanx", "Verbessert Hopliten", "units/phalanx", ""],
	&"centurion_tech": ["Zenturio", "Verbessert die Phalanx", "units/centurion", ""],
	&"fishing_ship_tech": ["Fischereischiff", "Verbessert Fischerboote", "units/fishing_ship", ""],
	&"merchant_ship_tech": ["Handelsschiff", "Verbessert Handelsboote", "units/merchant_ship", ""],
	&"war_galley_tech": ["Kriegsgaleere", "Verbessert Kundschafterschiffe", "units/war_galley", ""],
	&"trireme_tech": ["Trireme", "Verbessert Kriegsgaleeren", "units/trireme", ""],
	&"heavy_transport_tech": ["Schweres Transportschiff", "Verbessert Transportschiffe", "units/heavy_transport", ""],
	&"catapult_trireme_tech": ["Katapulttrireme", "Erlaubt Katapulttriremen", "units/catapult_trireme", ""],
	&"juggernaut_tech": ["Juggernaut", "Verbessert Katapulttriremen", "units/juggernaut", ""],
	&"astrology": ["Astrologie", "Priester bekehren 30 % leichter", "units/priest", "Bekehren"],
	&"mysticism": ["Mystizismus", "Priester: doppelte Trefferpunkte", "units/priest", "2 × TP"],
	&"polytheism": ["Polytheismus", "Priester: +40 % Tempo", "units/priest", "Tempo"],
	&"fanaticism": ["Fanatismus", "Priester erholen sich 50 % schneller", "units/priest", "Erholung"],
	&"monotheism": ["Monotheismus", "Priester bekehren auch Gebäude und Priester", "units/priest", "Gebäude"],
	&"afterlife": ["Leben nach dem Tod", "Priester: +3 Reichweite", "units/priest", "+3 RW"],
	&"jihad": ["Dschihad", "Dorfbewohner kämpfen besser, tragen aber weniger", "units/villager", "Kampf"],
}

## Name and bonuses of every civilization.
const CIVS: Dictionary = {
	&"assyrian": ["Assyrer", "Bogenschützen schießen 40 % schneller, Dorfbewohner laufen 30 % schneller"],
	&"babylonian": ["Babylonier", "Mauern und Türme halten doppelt so viel aus, Priester erholen sich 30 % schneller, Steinabbau +30 %"],
	&"choson": ["Choson", "Langschwertkämpfer und Legionen +80 Trefferpunkte, Türme +2 Reichweite, Priester 30 % billiger"],
	&"egyptian": ["Ägypter", "Goldabbau +20 %, Streitwagen +33 % Trefferpunkte, Priester +3 Reichweite"],
	&"greek": ["Griechen", "Hopliten und Kriegsschiffe sind 30 % schneller"],
	&"hittite": ["Hethiter", "Katapulte halten doppelt so viel aus, Bogenschützen +1 Angriff, Kriegsschiffe +4 Reichweite"],
	&"minoan": ["Minoer", "Schiffe 30 % billiger, Kompositbogenschützen +2 Reichweite, Bauernhöfe +25 % Nahrung"],
	&"persian": ["Perser", "Jagd +30 %, Elefanten 50 % schneller, Triremen schießen 50 % schneller, Bauernhöfe −30 % Nahrung"],
	&"phoenician": ["Phönizier", "Elefanten 25 % billiger, Holzfällen +30 %, Katapultschiffe schießen 65 % schneller"],
	&"shang": ["Shang", "Dorfbewohner 30 % billiger, Mauern halten doppelt so viel aus"],
	&"sumerian": ["Sumerer", "Dorfbewohner +15 Trefferpunkte, Katapulte schießen 50 % schneller, doppelter Ertrag der Bauernhöfe"],
	&"yamato": ["Yamato", "Kavallerie und berittene Bogenschützen 25 % billiger, Dorfbewohner 30 % schneller, Schiffe +30 % Trefferpunkte"],
}

const NOTICES: Dictionary = {
	&"no_dock": "Für den Handel brauchst du ein eigenes Dock.",
	&"no_goods": "Es fehlen Waren für den Handel.",
	&"tribute_received": "Du hast einen Tribut erhalten.",
	&"too_expensive": "Nicht genug Rohstoffe.",
	&"blocked": "Hier kann nicht gebaut werden.",
	&"need_houses": "Du brauchst mehr Häuser.",
	&"no_drop_site": "Kein Lagerplatz erreichbar.",
	&"unreachable": "Dieses Ziel ist nicht erreichbar.",
	&"farm_exhausted": "Ein Bauernhof ist erschöpft.",
	&"no_landing": "Hier kann das Schiff nicht anlegen.",
	&"under_attack": "Du wirst angegriffen!",
	&"relic_captured": "Du hast ein Fundstück in Besitz genommen.",
	&"cannot_convert": "Dieses Ziel lässt sich nicht bekehren.",
}

const COUNTDOWNS: Dictionary = {&"wonder": "Weltwunder", &"artifacts": "Alle Artefakte", &"ruins": "Alle Ruinen"}

const HELP: String = """Linksklick / Rahmen: auswählen     Doppelklick: alle gleichen im Bild
Rechtsklick: gehen, sammeln, bauen, reparieren, jagen, angreifen,
bekehren, heilen, an Bord gehen; Transportschiff an Land schicken: ausladen
Handelsboot: Rechtsklick auf ein fremdes Dock     Tribut: Knopf am Markt
Mauer: Maustaste halten und Linie ziehen     Umschalt: mehrmals bauen
Pfeiltasten / WASD / Bildschirmrand: scrollen     Mausrad: Zoom
B: Baumenü     C: Dorfbewohner     X: Halt oder letzten Auftrag abbrechen     G: Stellung halten
H: Dorfzentrum     Punkt: untätiger Dorfbewohner
Strg+0–9: Gruppe festlegen, 0–9: Gruppe wählen
Entf: Auswahl löschen     + / −: Spieltempo
F5: Schnell speichern     F9: Schnellspeicherung laden
F3: Pause     F11: Vollbild     Eingabe: Nachricht     Esc: abbrechen / Menü"""


## One line that describes a goal of a scenario.
static func goal(world: SimWorld, data: Dictionary) -> String:
	var count: int = data.get("count", 1)
	var kind: String = name_of(data["kind"]) if data.get("kind", &"") != &"" else ""
	match data["type"]:
		&"conquer":
			return "Besiege alle Gegner"
		&"destroy":
			return "Zerstöre %s von %s" % ["alle Gebäude" if kind == "" else "jedes Gebäude „%s“" % kind, player_name(data["player"])]
		&"own":
			return "%s: %d/%d" % [kind, mini(SimGoals.progress(world, data), count), count]
		&"stock":
			return "%s im Lager: %d/%d" % [RESOURCES[data["resource"]], mini(SimGoals.progress(world, data), count), count]
		&"age":
			return "Erreiche die %s" % AGES[count]
		&"survive":
			return "Halte durch: noch %s" % clock(count - world.tick_count / SimWorld.TICKS_PER_SECOND)
		&"kills":
			return "Besiegte Einheiten: %d/%d" % [mini(world.players[0].kills, count), count]
		&"relics":
			return "Artefakte und Ruinen im Besitz: %d/%d" % [SimGoals.progress(world, data), count]
		&"reach":
			return "Bringe %s zum markierten Ort: %d/%d" % ["Einheiten" if kind == "" else kind, SimGoals.progress(world, data), count]
		&"protect":
			return "Beschütze: %s" % kind
		&"limit":
			return "Verbleibende Zeit: %s" % clock(count - world.tick_count / SimWorld.TICKS_PER_SECOND)
	return ""


## Minutes and seconds.
static func clock(seconds: int) -> String:
	seconds = maxi(0, seconds)
	return "%d:%02d" % [seconds / 60, seconds % 60]


static func civ_name(civ: StringName) -> String:
	return CIVS[civ][0] if CIVS.has(civ) else "Alle Technologien"


## Names of the people in a network match.
static var player_names: Array[String] = []


static func player_name(player: int) -> String:
	if player == PlayerInput.local_player:
		return "Du"
	return player_names[player] if player < player_names.size() else "Computer %d" % player


## Name of a unit, building, resource or technology.
static func name_of(key: StringName) -> String:
	return TECHS[key][0] if TECHS.has(key) else NAMES[key]


static func cost(values: Array) -> String:
	var parts: PackedStringArray = []
	for type: int in values.size():
		if values[type] > 0:
			parts.append("%s: %d" % [RESOURCES[type], values[type]])
	return "\n".join(parts)
