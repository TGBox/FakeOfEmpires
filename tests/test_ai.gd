extends RefCounted

## Tests for computer players and saved games.


func _match(map_seed: int, difficulty: int) -> SimWorld:
	var settings: MatchSettings = MatchSettings.new()
	settings.map_seed = map_seed
	settings.difficulty = difficulty
	return MapGenerator.create_world(settings)


func _run(world: SimWorld, seconds: float) -> void:
	for _tick: int in roundi(seconds * SimWorld.TICKS_PER_SECOND):
		world.tick()


func test_computer_builds_an_economy() -> bool:
	var world: SimWorld = _match(5, MatchSettings.Difficulty.HARD)
	_run(world, 420.0)
	var villagers: int = 0
	for unit: SimUnit in world.units.values():
		villagers += int(unit.player == 1 and unit.kind == GameData.VILLAGER)
	return villagers >= 12 and world.has_building(&"barracks", 1) and world.players[1].gathered[0] > 500


func test_saved_match_continues_identically() -> bool:
	var world: SimWorld = _match(9, MatchSettings.Difficulty.HARDEST)
	for index: int in 6:
		world.add_unit(&"bowman", index % 2, Vector2(48 + index, 48))
	_run(world, 60.0)
	var path: String = "user://test/spielstand.sav"
	if SimSave.write_file(world, path) != OK:
		return false
	var copy: SimWorld = SimSave.read_file(path)
	DirAccess.remove_absolute(path)
	if copy == null or copy.checksum() != world.checksum():
		printerr("Spielstand weicht schon beim Laden ab")
		return false
	_run(world, 60.0)
	_run(copy, 60.0)
	return copy.checksum() == world.checksum() and copy.players[0].vision.state == world.players[0].vision.state


func test_foreign_file_is_rejected() -> bool:
	return SimSave.from_data({"format": -1}) == null and SimSave.read_file("user://test/gibt_es_nicht.sav") == null


func test_computer_lands_on_another_island() -> bool:
	var settings: MatchSettings = MatchSettings.new()
	settings.map_seed = 7
	settings.map_size = 72
	settings.map_type = MatchSettings.MapType.SMALL_ISLANDS
	settings.difficulty = MatchSettings.Difficulty.HARDEST
	settings.stock = MatchSettings.Stock.HIGH
	settings.start_age = GameData.Age.TOOL
	var world: SimWorld = MapGenerator.create_world(settings)
	var ai: SimAi = world.ais[0]
	ai.next_attack_tick = 0
	world.players[1].stock[GameData.Res.WOOD] = 6000
	for index: int in 12:
		world.add_unit(&"axeman", 1, Vector2(world.map.nearest_walkable(Vector2i(ai.home) + Vector2i(index % 4 + 2, index / 4 + 2))) + Vector2(0.5, 0.5))
	for index: int in 7:
		world.add_unit(GameData.VILLAGER, 1, Vector2(world.map.nearest_walkable(Vector2i(ai.home) + Vector2i(-3, index - 3))) + Vector2(0.5, 0.5))
	var village: Vector2 = (world.buildings.values()[0] as SimBuilding).center()
	for _second: int in 420:
		_run(world, 1.0)
		# Labels change whenever the regions are computed again.
		var island: int = SimAiNavy.ground_region(world, village)
		for unit: SimUnit in world.units.values():
			if unit.player == 1 and unit.layer == GameData.Layer.LAND and world.map.region_at(unit.cell()) == island:
				return true
	return false
