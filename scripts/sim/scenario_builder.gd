class_name ScenarioBuilder
extends RefCounted

## Turns an edited map into a world that can be played, and back.

enum Mode { PERSON, GARRISON, PASSIVE, NORMAL }


## Description of a player in MatchSettings.roster.
static func default_player(index: int) -> Dictionary:
	return {"civ": CivData.CIVS.keys()[index % CivData.CIVS.size()], "team": index, "age": GameData.Age.STONE, "stock": [200, 200, 150, 0], "mode": Mode.PERSON if index == 0 else Mode.NORMAL}


static func blank(size: int, terrain: int, players: int) -> SimWorld:
	var world: SimWorld = SimWorld.new(size, players)
	world.settings.map_size = size
	for y: int in size:
		for x: int in size:
			world.map.set_terrain(Vector2i(x, y), terrain)
	_fill_roster(world, players)
	return rebuild(world, true)


static func random(settings: MatchSettings) -> SimWorld:
	var world: SimWorld = MapGenerator.create_world(settings)
	_fill_roster(world, world.players.size())
	return rebuild(world, true)


static func _fill_roster(world: SimWorld, players: int) -> void:
	world.settings.roster.clear()
	world.settings.teams.clear()
	for index: int in players:
		world.settings.roster.append(default_player(index))
		world.settings.teams.append(index)


## Copies the map into a new world. While editing nobody has bonuses,
## technologies or a computer player.
static func rebuild(source: SimWorld, is_editing: bool) -> SimWorld:
	var settings: MatchSettings = source.settings
	var world: SimWorld = SimWorld.new(source.map.size, settings.roster.size())
	world.settings = settings
	settings.teams.clear()
	for entry: Dictionary in settings.roster:
		settings.teams.append(entry["team"])
	world.rng.seed = settings.map_seed
	for index: int in source.map.terrain.size():
		world.map.set_terrain(Vector2i(index % source.map.size, index / source.map.size), source.map.terrain[index])
	world.map.heights = source.map.heights.duplicate()
	for index: int in settings.roster.size():
		_equip(world, index, is_editing)
	var ids: Dictionary[int, int] = {}
	for resource: SimResource in source.resources.values():
		var copy: SimResource = world.add_resource(resource.kind, resource.cell)
		copy.amount = resource.amount
		ids[resource.id] = copy.id
	for building: SimBuilding in source.buildings.values():
		if building.player < settings.roster.size():
			ids[building.id] = world.add_building(building.kind, building.player, building.rect.position, true).id
	for unit: SimUnit in source.units.values():
		if unit.player < settings.roster.size():
			ids[unit.id] = world.add_unit(unit.kind, unit.player, unit.position).id
	_copy_goals(source, world, ids)
	if not is_editing:
		_start_computers(world)
		_ensure_objective(world)
	return world


static func _equip(world: SimWorld, index: int, is_editing: bool) -> void:
	var player: SimPlayer = world.players[index]
	var entry: Dictionary = world.settings.roster[index]
	player.team = entry["team"]
	player.is_computer = entry["mode"] != Mode.PERSON
	if is_editing:
		# Only for the looks of the buildings.
		player.civ = entry["civ"]
		player.age = entry["age"]
		return
	player.choose_civ(entry["civ"])
	player.stock.assign(entry["stock"])
	for age: int in entry["age"]:
		world.complete_tech(index, SimAi.AGE_TECHS[age])
	if not player.is_computer:
		player.vision = SimVision.new()
		player.vision.setup(world.map.size, world.settings.is_map_revealed)


static func _copy_goals(source: SimWorld, world: SimWorld, ids: Dictionary[int, int]) -> void:
	for goal: Dictionary in source.goals:
		var copy: Dictionary = goal.duplicate()
		copy.erase("is_met")
		if copy.has("id"):
			if not ids.has(copy["id"]):
				continue
			copy["id"] = ids[copy["id"]]
		if copy.get("player", 0) < world.players.size():
			world.goals.append(copy)


static func _start_computers(world: SimWorld) -> void:
	for index: int in world.players.size():
		var mode: int = world.settings.roster[index]["mode"]
		if mode != Mode.PASSIVE and mode != Mode.NORMAL:
			continue
		var home: Vector2 = Vector2.INF
		for building: SimBuilding in world.buildings.values():
			if building.player == index and (home == Vector2.INF or building.kind == GameData.TOWN_CENTER):
				home = building.center()
		for unit: SimUnit in world.units.values():
			if unit.player == index and home == Vector2.INF:
				home = unit.position
		if home == Vector2.INF:
			continue
		var ai: SimAi = SimAi.new()
		ai.setup(world, index, world.settings.difficulty, home)
		ai.is_peaceful = mode == Mode.PASSIVE
		world.ais.append(ai)


## Conditions alone cannot be won, so all enemies have to be beaten as well.
static func _ensure_objective(world: SimWorld) -> void:
	if not world.goals.is_empty() and world.goals.all(func(goal: Dictionary) -> bool: return goal["type"] in SimGoals.CONDITIONS):
		world.goals.push_front({"type": &"conquer"})


## Reason why a map cannot be played yet, empty when all is well.
static func problem(world: SimWorld) -> String:
	for index: int in world.players.size():
		var has_people: bool = world.units.values().any(func(unit: SimUnit) -> bool: return unit.player == index)
		var has_buildings: bool = world.buildings.values().any(func(building: SimBuilding) -> bool: return building.player == index)
		if not has_people and not has_buildings:
			return "Spieler %d hat weder Einheiten noch Gebäude." % (index + 1)
	if world.goals.is_empty() and world.settings.roster.all(func(entry: Dictionary) -> bool: return entry["team"] == world.settings.roster[0]["team"]):
		return "Ohne Gegner braucht das Szenario mindestens ein Ziel."
	return ""
