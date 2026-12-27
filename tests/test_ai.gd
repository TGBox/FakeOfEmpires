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
