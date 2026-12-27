class_name Campaigns
extends RefCounted

## All campaign missions as data, and the builder that turns one into a world.
##
## A mission has settings for the map generator plus:
##   ai: per computer player "none" (garrison), "passive" (never attacks) or "normal"
##   without_town: players that start without town center and villagers
##   max_age: nobody advances beyond this age
##   villagers: extra villagers for the person
##   add: things to place {add, player, count, near: player or at: share of the map, offset}
##   goals: see SimGoals; "at" becomes a spot, "protect" names the index in add

const CAMPAIGNS: Dictionary = {
	&"am_nil": {
		"title": "Am Nil",
		"text": "Lernkampagne: vom ersten Feuer bis zum Heiligtum. Führt durch alle Grundlagen.",
		"missions": [
			{
				"title": "Die ersten Feuer",
				"text": "Deine Sippe hat am Fluss einen guten Platz gefunden. Sorge für Dächer über den Köpfen und lass die Sippe wachsen.",
				"hint": "Wähle das Dorfzentrum und bilde mit C Dorfbewohner aus. Mit B öffnet ein Dorfbewohner das Baumenü. Rechtsklick auf Büsche oder Bäume lässt ihn sammeln.",
				"seed": 101, "size": 72, "type": MatchSettings.MapType.INLAND, "civs": [&"egyptian"], "max_age": GameData.Age.STONE,
				"goals": [{"type": &"own", "kind": &"house", "count": 2}, {"type": &"own", "kind": &"villager", "count": 8}],
			},
			{
				"title": "Vorräte für die Dürre",
				"text": "Die Alten sehen eine lange Trockenheit kommen. Lege Speicher an und fülle sie, bevor die Herden weiterziehen.",
				"hint": "Ein Getreidespeicher neben den Büschen und eine Lagergrube am Wald verkürzen die Wege. Gazellen lassen sich mit Rechtsklick jagen, ihr Fleisch gehört in die Lagergrube.",
				"seed": 102, "size": 72, "type": MatchSettings.MapType.INLAND, "civs": [&"egyptian"], "max_age": GameData.Age.STONE,
				"goals": [
					{"type": &"own", "kind": &"granary", "count": 1}, {"type": &"own", "kind": &"storage_pit", "count": 1},
					{"type": &"stock", "resource": GameData.Res.FOOD, "count": 500}, {"type": &"stock", "resource": GameData.Res.WOOD, "count": 300},
				],
			},
			{
				"title": "Das Lager der Plünderer",
				"text": "Fremde Keulenkämpfer überfallen unsere Sammler. Ihr Lager liegt nicht weit entfernt. Bilde Krieger aus und vertreibe sie.",
				"hint": "Eine Kaserne bildet Keulenkämpfer aus. Greife mit mindestens sechs von ihnen gemeinsam an: Rahmen aufziehen, dann Rechtsklick auf den Gegner.",
				"seed": 103, "size": 72, "type": MatchSettings.MapType.INLAND, "civs": [&"egyptian", &"assyrian"], "max_age": GameData.Age.STONE, "stock": 1,
				"ai": ["none"], "without_town": [1],
				"add": [
					{"add": &"house", "player": 1, "count": 3, "near": 1}, {"add": &"barracks", "player": 1, "near": 1, "offset": Vector2i(4, 0)},
					{"add": &"clubman", "player": 1, "count": 4, "near": 1},
				],
				"goals": [{"type": &"own", "kind": &"barracks", "count": 1}, {"type": &"destroy", "player": 1}],
			},
			{
				"title": "Bessere Werkzeuge",
				"text": "Händler bringen Beile, wie sie hier noch niemand gesehen hat. Führe dein Volk in die Werkzeugzeit.",
				"hint": "Für die Werkzeugzeit brauchst du 500 Nahrung und zwei verschiedene Gebäude aus: Kaserne, Dock, Getreidespeicher, Lagergrube. Danach stehen Markt, Bauernhöfe und Schießanlage bereit.",
				"seed": 104, "size": 72, "type": MatchSettings.MapType.COASTAL, "civs": [&"egyptian"], "max_age": GameData.Age.TOOL, "villagers": 3,
				"goals": [
					{"type": &"age", "count": GameData.Age.TOOL}, {"type": &"own", "kind": &"market", "count": 1}, {"type": &"own", "kind": &"farm", "count": 2},
					{"type": &"own", "kind": &"archery_range", "count": 1},
				],
			},
			{
				"title": "Sturm aus der Wüste",
				"text": "Ein Reitervolk zieht heran. Halte dein Dorf, bis das Heer des Pharaos eintrifft.",
				"hint": "Mauern und Türme brauchen eine Forschung im Getreidespeicher. Bogenschützen hinter einer Mauer halten viel auf.",
				"seed": 105, "size": 96, "type": MatchSettings.MapType.DESERT, "civs": [&"egyptian", &"hittite"], "start_age": GameData.Age.TOOL, "max_age": GameData.Age.TOOL, "stock": 1, "villagers": 5,
				"difficulty": MatchSettings.Difficulty.EASY, "ai": ["normal"], "attack_after": 240,
				"add": [{"add": &"axeman", "player": 1, "count": 5, "near": 1, "offset": Vector2i(5, 5)}],
				"goals": [{"type": &"survive", "count": 900}, {"type": &"protect", "building": &"town_center"}],
			},
			{
				"title": "Das Zeichen der Götter",
				"text": "Zwei heilige Artefakte liegen in der Wildnis. Bringe sie in deinen Besitz und errichte ihnen einen Tempel.",
				"hint": "Ein Artefakt gehört dem, der daneben steht. Danach kannst du es wie eine Einheit bewegen. Für den Tempel brauchst du die Bronzezeit und einen Markt.",
				"seed": 106, "size": 96, "type": MatchSettings.MapType.CONTINENTAL, "civs": [&"egyptian", &"sumerian"], "start_age": GameData.Age.TOOL, "max_age": GameData.Age.BRONZE, "stock": 1,
				"difficulty": MatchSettings.Difficulty.EASY, "ai": ["passive"],
				"add": [
					{"add": &"artifact", "player": -1, "at": Vector2(0.5, 0.5)}, {"add": &"artifact", "player": -1, "at": Vector2(0.62, 0.38)},
					{"add": &"lion", "player": -1, "count": 3, "at": Vector2(0.5, 0.52)},
				],
				"goals": [{"type": &"relics", "count": 2}, {"type": &"own", "kind": &"temple", "count": 1}],
			},
		],
	},
	&"aegaeis": {
		"title": "Söhne der Ägäis",
		"text": "Schiffe, Inseln und Hopliten: der Aufstieg der Städte am Meer.",
		"missions": [
			{
				"title": "Die Überfahrt",
				"text": "Auf der Nachbarinsel sammelt ein Rivale seine Flotte. Setze mit einer kleinen Schar über und zerstöre sein Dorfzentrum, bevor er stark wird.",
				"hint": "Rechtsklick auf ein Transportschiff lässt Einheiten einsteigen. Schicke das Schiff dann mit Rechtsklick an Land, dort steigen alle aus.",
				"seed": 201, "size": 96, "type": MatchSettings.MapType.LARGE_ISLANDS, "civs": [&"greek", &"minoan"], "start_age": GameData.Age.TOOL, "max_age": GameData.Age.TOOL,
				"difficulty": MatchSettings.Difficulty.EASIEST, "ai": ["passive"], "without_town": [0],
				"add": [
					{"add": &"axeman", "player": 0, "count": 10, "near": 0}, {"add": &"bowman", "player": 0, "count": 5, "near": 0, "offset": Vector2i(2, 2)},
					{"add": &"light_transport", "player": 0, "count": 3, "near": 0},
				],
				"goals": [{"type": &"destroy", "player": 1, "kind": &"town_center"}],
			},
			{
				"title": "Herren der Meere",
				"text": "Wer die Häfen hält, hält den Handel. Baue eine Flotte und brenne die Docks des Gegners nieder.",
				"hint": "Kundschafterschiffe werden mit der Bronzezeit zu Kriegsgaleeren. Fischerboote ernähren deine Stadt.",
				"seed": 202, "size": 96, "type": MatchSettings.MapType.LARGE_ISLANDS, "civs": [&"greek", &"phoenician"], "start_age": GameData.Age.TOOL, "max_age": GameData.Age.BRONZE, "stock": 1, "villagers": 4,
				"difficulty": MatchSettings.Difficulty.EASY, "ai": ["passive"],
				"add": [{"add": &"dock", "player": 1, "count": 2, "near": 1}, {"add": &"scout_ship", "player": 1, "count": 3, "near": 1}],
				"goals": [{"type": &"own", "kind": &"scout_ship", "count": 5}, {"type": &"destroy", "player": 1, "kind": &"dock"}],
			},
			{
				"title": "Vor den Mauern",
				"text": "Die Festung des Gegners hat noch niemand bezwungen. Du bekommst Steinschleudern und eine Reihe Hopliten. Zerstöre das Regierungszentrum.",
				"hint": "Steinschleudern reichen weiter als Türme. Stelle Hopliten davor, denn aus der Nähe sind sie wehrlos.",
				"seed": 203, "size": 96, "type": MatchSettings.MapType.INLAND, "civs": [&"greek", &"babylonian"], "start_age": GameData.Age.BRONZE, "max_age": GameData.Age.BRONZE, "stock": 2, "villagers": 5,
				"difficulty": MatchSettings.Difficulty.EASY, "ai": ["none"], "without_town": [1],
				"add": [
					{"add": &"stone_thrower", "player": 0, "count": 3, "near": 0}, {"add": &"hoplite", "player": 0, "count": 6, "near": 0, "offset": Vector2i(2, 2)},
					{"add": &"government_center", "player": 1, "near": 1}, {"add": &"barracks", "player": 1, "near": 1, "offset": Vector2i(-5, 0)},
					{"add": &"temple", "player": 1, "near": 1, "offset": Vector2i(0, -5)}, {"add": &"house", "player": 1, "count": 4, "near": 1, "offset": Vector2i(4, 4)},
					{"add": &"sentry_tower", "player": 1, "count": 5, "near": 1, "offset": Vector2i(6, -6)}, {"add": &"sentry_tower", "player": 1, "count": 3, "near": 1, "offset": Vector2i(-6, 6)},
					{"add": &"short_swordsman", "player": 1, "count": 8, "near": 1, "offset": Vector2i(2, 3)}, {"add": &"improved_bowman", "player": 1, "count": 6, "near": 1, "offset": Vector2i(-3, 3)},
				],
				"goals": [{"type": &"destroy", "player": 1, "kind": &"government_center"}],
			},
			{
				"title": "Bund der Städte",
				"text": "Eine verbündete Stadt bittet um Hilfe gegen zwei Nachbarn. Besiegt sie gemeinsam.",
				"hint": "Mit einem Markt kannst du deinem Verbündeten Rohstoffe schicken.",
				"seed": 204, "size": 120, "type": MatchSettings.MapType.MEDITERRANEAN, "civs": [&"greek", &"minoan", &"hittite", &"persian"], "teams": [0, 0, 1, 1],
				"start_age": GameData.Age.TOOL, "stock": 1, "difficulty": MatchSettings.Difficulty.EASY, "ai": ["normal", "normal", "normal"],
				"goals": [{"type": &"conquer"}],
			},
			{
				"title": "Der Koloss",
				"text": "Deine Stadt soll unvergessen bleiben. Errichte ein Weltwunder, auch wenn die Neider schon ihre Schwerter schleifen.",
				"hint": "Ein Weltwunder kostet je 1000 Holz, Stein und Gold. Viele Bauleute verkürzen die Bauzeit erheblich.",
				"seed": 205, "size": 120, "type": MatchSettings.MapType.CONTINENTAL, "civs": [&"greek", &"assyrian", &"persian"], "teams": [0, 1, 1], "start_age": GameData.Age.BRONZE, "stock": 2, "villagers": 7,
				"difficulty": MatchSettings.Difficulty.EASY, "ai": ["normal", "normal"], "attack_after": 480,
				"add": [{"add": &"sentry_tower", "player": 0, "count": 3, "near": 0, "offset": Vector2i(6, 6)}, {"add": &"hoplite", "player": 0, "count": 6, "near": 0, "offset": Vector2i(4, 4)}],
				"goals": [{"type": &"own", "kind": &"wonder", "count": 1}],
			},
		],
	},
	&"zwei_stroeme": {
		"title": "Zwischen zwei Strömen",
		"text": "Nomaden, Priester und Könige im Land der ersten Städte. Für erfahrene Spieler.",
		"missions": [
			{
				"title": "Ankunft",
				"text": "Nach langer Wanderung erreicht dein Volk fruchtbares Land. Gründe eine Siedlung und bestelle die Felder.",
				"hint": "Dein Holz reicht genau für ein Dorfzentrum. Setze es dorthin, wo Büsche und Wald nah beieinander liegen.",
				"seed": 301, "size": 96, "type": MatchSettings.MapType.INLAND, "civs": [&"babylonian", &"sumerian"], "is_nomad": true, "max_age": GameData.Age.TOOL,
				"difficulty": MatchSettings.Difficulty.EASY, "ai": ["passive"],
				"goals": [{"type": &"own", "kind": &"town_center", "count": 1}, {"type": &"age", "count": GameData.Age.TOOL}, {"type": &"own", "kind": &"farm", "count": 5}, {"type": &"limit", "count": 2400}],
			},
			{
				"title": "Der heilige Fund",
				"text": "Bei Ausgrabungen kam ein Artefakt ans Licht. Geleite es und den Hohepriester durch feindliches Land zum Heiligtum.",
				"hint": "Das Ziel ist auf der Karte markiert. Der Priester heilt Verletzte und kann Gegner bekehren. Stirbt er, ist die Mission verloren.",
				"seed": 302, "size": 96, "type": MatchSettings.MapType.HIGHLAND, "civs": [&"babylonian", &"assyrian"], "start_age": GameData.Age.BRONZE, "max_age": GameData.Age.BRONZE,
				"ai": ["none"], "without_town": [0, 1],
				"add": [
					{"add": &"priest", "player": 0, "near": 0}, {"add": &"artifact", "player": 0, "near": 0},
					{"add": &"cavalry", "player": 0, "count": 5, "near": 0, "offset": Vector2i(2, 2)}, {"add": &"broad_swordsman", "player": 0, "count": 6, "near": 0, "offset": Vector2i(-2, 2)},
					{"add": &"temple", "player": 0, "near": 1},
					{"add": &"axeman", "player": 1, "count": 6, "at": Vector2(0.5, 0.5)}, {"add": &"improved_bowman", "player": 1, "count": 4, "at": Vector2(0.45, 0.55)},
					{"add": &"scout", "player": 1, "count": 4, "at": Vector2(0.6, 0.4)}, {"add": &"short_swordsman", "player": 1, "count": 5, "near": 1, "offset": Vector2i(-8, -8)},
					{"add": &"lion", "player": -1, "count": 2, "at": Vector2(0.35, 0.65)},
				],
				"goals": [{"type": &"reach", "kind": &"artifact", "near": 1, "count": 1}, {"type": &"protect", "add": 0}],
			},
			{
				"title": "Das Bollwerk",
				"text": "Drei Heere ziehen gegen die heilige Stadt. Der Tempel darf nicht fallen, bis Verstärkung kommt.",
				"hint": "Babylonische Mauern und Türme halten doppelt so viel aus wie andere. Nutze das.",
				"seed": 303, "size": 120, "type": MatchSettings.MapType.INLAND, "civs": [&"babylonian", &"assyrian", &"hittite", &"persian"], "teams": [0, 1, 1, 1], "start_age": GameData.Age.BRONZE, "stock": 2, "villagers": 9,
				"difficulty": MatchSettings.Difficulty.EASY, "ai": ["normal", "normal", "normal"], "attack_after": 480,
				"add": [
					{"add": &"temple", "player": 0, "near": 0, "offset": Vector2i(-6, 0)},
					{"add": &"sentry_tower", "player": 0, "count": 4, "near": 0, "offset": Vector2i(6, 6)},
					{"add": &"hoplite", "player": 0, "count": 6, "near": 0, "offset": Vector2i(4, 4)}, {"add": &"improved_bowman", "player": 0, "count": 6, "near": 0, "offset": Vector2i(3, 6)},
				],
				"goals": [{"type": &"survive", "count": 1200}, {"type": &"protect", "add": 0}],
			},
			{
				"title": "König der vier Weltgegenden",
				"text": "Nur ein Herrscher kann das Land einen. Unterwirf alle Nachbarn.",
				"hint": "Besiege zuerst den nächsten Nachbarn, bevor die anderen die Eisenzeit erreichen.",
				"seed": 304, "size": 144, "type": MatchSettings.MapType.CONTINENTAL, "civs": [&"babylonian", &"egyptian", &"persian", &"hittite", &"shang"], "teams": [0, 1, 2, 3, 4],
				"start_age": GameData.Age.TOOL, "stock": 1, "difficulty": MatchSettings.Difficulty.MEDIUM, "ai": ["normal", "normal", "normal", "normal"],
				"goals": [{"type": &"conquer"}],
			},
		],
	},
}


static func mission(campaign: StringName, index: int) -> Dictionary:
	return CAMPAIGNS[campaign]["missions"][index]


static func mission_count(campaign: StringName) -> int:
	return CAMPAIGNS[campaign]["missions"].size()


static func create_world(campaign: StringName, index: int) -> SimWorld:
	var data: Dictionary = mission(campaign, index)
	var settings: MatchSettings = MatchSettings.new()
	settings.campaign = campaign
	settings.mission = index
	settings.title = data["title"]
	settings.briefing = data["text"]
	settings.hint = data["hint"]
	settings.map_seed = data["seed"]
	settings.map_size = data["size"]
	settings.map_type = data["type"]
	settings.victory = MatchSettings.Victory.CONQUEST
	settings.civs.assign(data["civs"])
	settings.teams.assign(data.get("teams", range(settings.civs.size())))
	settings.start_age = data.get("start_age", GameData.Age.STONE)
	settings.stock = data.get("stock", MatchSettings.Stock.LOW)
	settings.difficulty = data.get("difficulty", MatchSettings.Difficulty.EASY)
	settings.is_nomad = data.get("is_nomad", false)
	var world: SimWorld = MapGenerator.create_world(settings)
	var starts: Array[Vector2] = _start_spots(world)
	for player: int in data.get("without_town", []):
		for entity: SimEntity in world.units.values() + world.buildings.values():
			if entity.player == player:
				world.remove_entity(entity.id)
	for age: int in range(data.get("max_age", GameData.Age.IRON), GameData.Age.IRON):
		for player: SimPlayer in world.players:
			player.missing[SimAi.AGE_TECHS[age]] = true
	_set_up_computers(world, data)
	var added: Array[int] = []
	if data.get("villagers", 0) > 0:
		_add(world, starts, {"add": GameData.VILLAGER, "player": 0, "count": data["villagers"], "near": 0, "offset": Vector2i(0, 4)})
	for entry: Dictionary in data.get("add", []):
		added.append(_add(world, starts, entry))
	for goal: Dictionary in data["goals"]:
		world.goals.append(_resolved(world, starts, added, goal))
	return world


static func _start_spots(world: SimWorld) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	spots.resize(world.players.size())
	for unit: SimUnit in world.units.values():
		if unit.player >= 0:
			spots[unit.player] = unit.position
	for building: SimBuilding in world.buildings.values():
		if building.player >= 0 and building.kind == GameData.TOWN_CENTER:
			spots[building.player] = building.center()
	return spots


static func _set_up_computers(world: SimWorld, data: Dictionary) -> void:
	var modes: Array = data.get("ai", [])
	for ai: SimAi in world.ais.duplicate():
		match modes[ai.player - 1]:
			"none":
				world.ais.erase(ai)
			"passive":
				ai.is_peaceful = true
		if data.has("attack_after"):
			ai.next_attack_tick = data["attack_after"] * SimWorld.TICKS_PER_SECOND


static func _spot_of(world: SimWorld, starts: Array[Vector2], entry: Dictionary) -> Vector2i:
	var spot: Vector2 = entry["at"] * world.map.size if entry.has("at") else starts[entry["near"]]
	return Vector2i(spot.floor()) + entry.get("offset", Vector2i.ZERO)


## Places units or buildings as close to a spot as possible. Returns the id of
## the first one.
static func _add(world: SimWorld, starts: Array[Vector2], entry: Dictionary) -> int:
	var kind: StringName = entry["add"]
	var spot: Vector2i = _spot_of(world, starts, entry)
	var first: int = 0
	for index: int in entry.get("count", 1):
		var id: int = 0
		if GameData.BUILDINGS.has(kind):
			id = place_building(world, kind, entry["player"], spot)
		else:
			var layer: int = GameData.UNITS[kind].get("layer", GameData.Layer.LAND)
			var cell: Vector2i = world.map.nearest_walkable(spot + Vector2i(index % 3 - 1, index / 3), 0, layer, 60)
			if cell.x >= 0:
				id = world.add_unit(kind, entry["player"], Vector2(cell) + Vector2(0.5, 0.5)).id
		if first == 0:
			first = id
	return first


static func place_building(world: SimWorld, kind: StringName, player: int, spot: Vector2i) -> int:
	for radius: int in 40:
		for cell: Vector2i in SimMap.ring(Rect2i(spot, Vector2i.ONE), radius):
			var rect: Rect2i = SimWorld.building_rect(kind, cell)
			if world.map.in_bounds(cell) and world.map.in_bounds(rect.end) and world.can_place(kind, cell) and _keeps_distance(world, kind, rect):
				return world.add_building(kind, player, cell, true).id
	return 0


static func _keeps_distance(world: SimWorld, kind: StringName, rect: Rect2i) -> bool:
	if kind == GameData.DOCK:
		return true
	for cell: Vector2i in SimMap.ring(rect, 1):
		if world.map.occupant_at(cell) != 0 or not world.map.in_bounds(cell):
			return false
	return true


static func _resolved(world: SimWorld, starts: Array[Vector2], added: Array[int], goal: Dictionary) -> Dictionary:
	var result: Dictionary = goal.duplicate()
	if goal["type"] == &"reach":
		result["spot"] = Vector2(world.map.nearest_walkable(_spot_of(world, starts, goal))) + Vector2(0.5, 0.5)
	if goal["type"] == &"protect":
		if goal.has("add"):
			result["id"] = added[goal["add"]]
		else:
			for building: SimBuilding in world.buildings.values():
				if building.player == 0 and building.kind == goal["building"]:
					result["id"] = building.id
		result["kind"] = world.get_entity(result["id"]).kind
	return result
