extends RefCounted

## Tests for several players, map types, vision and victory.


func _duel() -> SimWorld:
	var world: SimWorld = SimWorld.new(40, 2)
	world.add_building(GameData.TOWN_CENTER, 0, Vector2i(3, 3), true)
	world.add_building(GameData.TOWN_CENTER, 1, Vector2i(33, 33), true)
	return world


func _run(world: SimWorld, seconds: float) -> void:
	for _tick: int in roundi(seconds * SimWorld.TICKS_PER_SECOND):
		world.tick()


func test_all_players_can_reach_each_other() -> bool:
	for type: int in MatchSettings.MapType.values().filter(func(value: int) -> bool: return value < MatchSettings.MapType.LARGE_ISLANDS):
		for count: int in [2, 3, 5, 8]:
			var settings: MatchSettings = MatchSettings.new()
			settings.map_seed = type * 10 + count
			settings.map_type = type
			settings.map_size = 96 if count < 5 else 144
			settings.teams.assign(range(count))
			var world: SimWorld = MapGenerator.create_world(settings)
			var regions: Dictionary[int, bool] = {}
			for unit: SimUnit in world.units.values():
				if unit.player >= 0:
					regions[world.map.region_at(unit.cell())] = true
			if regions.size() != 1 or world.players[count - 1].population != GameData.START_VILLAGERS:
				printerr("Karte getrennt: Typ %d, %d Spieler, %s" % [type, count, regions.keys()])
				return false
	return true


func test_vision_remembers_but_does_not_see() -> bool:
	var world: SimWorld = SimWorld.new(40, 2)
	var vision: SimVision = SimVision.new()
	vision.setup(40, false)
	world.players[0].vision = vision
	var scout: SimUnit = world.add_unit(&"scout", 0, Vector2(8.5, 8.5))
	_run(world, 0.5)
	var is_seen: bool = vision.is_visible(Vector2i(10, 8)) and not vision.is_explored(Vector2i(30, 30))
	scout.position = Vector2(30.5, 30.5)
	_run(world, 0.5)
	return is_seen and vision.is_visible(Vector2i(30, 30)) and vision.is_explored(Vector2i(10, 8)) and not vision.is_visible(Vector2i(10, 8))


func test_conquest_ends_the_match() -> bool:
	var world: SimWorld = _duel()
	_run(world, 2.0)
	var was_running: bool = world.winner_team == -1
	world.kill(world.buildings.values()[1])
	_run(world, 1.1)
	return was_running and world.winner_team == 0 and world.victory_reason == &"conquest" and world.players[1].is_defeated


func test_wonder_wins_after_countdown() -> bool:
	var world: SimWorld = _duel()
	var wonder: SimBuilding = world.add_building(GameData.WONDER, 1, Vector2i(20, 20), true)
	for _second: int in 100:
		SimVictory.update(world)
	var left: int = world.countdowns[&"wonder"]
	world.kill(wonder)
	SimVictory.update(world)
	var is_stopped: bool = not world.countdowns.has(&"wonder")
	world.add_building(GameData.WONDER, 1, Vector2i(20, 20), true)
	for _second: int in SimVictory.COUNTDOWN_SECONDS + 1:
		SimVictory.update(world)
	return left == SimVictory.COUNTDOWN_SECONDS - 99 and is_stopped and world.winner_team == 1


func test_artifact_changes_hands_only_when_unguarded() -> bool:
	var world: SimWorld = _duel()
	var artifact: SimUnit = world.add_unit(GameData.ARTIFACT, GameData.NATURE, Vector2(20.5, 20.5))
	var guard: SimUnit = world.add_unit(GameData.VILLAGER, 0, Vector2(21.5, 20.5))
	SimVictory.update(world)
	var is_taken: bool = artifact.player == 0 and world.countdowns.has(&"artifacts")
	world.add_unit(GameData.VILLAGER, 1, Vector2(19.5, 20.5))
	SimVictory.update(world)
	var is_kept: bool = artifact.player == 0
	world.remove_entity(guard.id)
	SimVictory.update(world)
	return is_taken and is_kept and artifact.player == 1 and world.players[1].population == 1


func test_allies_do_not_fight() -> bool:
	var world: SimWorld = SimWorld.new(24, 2)
	world.players[1].team = 0
	world.add_unit(&"clubman", 0, Vector2(8.5, 8.5))
	var ally: SimUnit = world.add_unit(&"clubman", 1, Vector2(10.5, 8.5))
	_run(world, 4.0)
	return ally.hp == ally.max_hp and not world.can_interact(world.units.values()[0], ally)


func test_score_counts_kills_goods_and_ages() -> bool:
	var world: SimWorld = _duel()
	world.players[0].kills = 5
	world.players[0].gathered[GameData.Res.WOOD] = 500
	world.players[0].age = 2
	var score: Dictionary = SimVictory.score(world, 0)
	return score["military"] == 10 and score["economy"] >= 10 and score["technology"] >= 50 and score["total"] > 0


func test_save_store_lists_loads_and_deletes() -> bool:
	var world: SimWorld = _duel()
	var name: String = "test %d" % Time.get_ticks_usec()
	var is_listed: bool = SaveStore.save(world, name) and SaveStore.list().has(name)
	var loaded: SimWorld = SaveStore.load_world(name)
	SaveStore.delete(name)
	return is_listed and loaded != null and loaded.units.size() == world.units.size() and not SaveStore.list().has(name)


func test_secret_words_of_the_original() -> bool:
	var world: SimWorld = SimWorld.new(30, 2)
	world.add_building(GameData.TOWN_CENTER, 0, Vector2i(3, 3), true)
	world.add_building(GameData.TOWN_CENTER, 1, Vector2i(20, 20), true)
	world.players[0].vision = SimVision.new()
	world.players[0].vision.setup(30, false)
	for text: String in ["Pepperoni Pizza", " NO FOG ", "steroids"]:
		world.issue({"type": SimCheats.COMMAND, "player": 0, "code": SimCheats.recognise(text)})
	world.issue({"type": &"train", "player": 0, "building": world.buildings.keys()[0], "kind": GameData.VILLAGER})
	for _tick: int in 10:
		world.tick()
	var has_helped: bool = world.players[0].stock[GameData.Res.FOOD] == 950 and world.players[0].vision.is_visible(Vector2i(29, 29)) and world.units.size() == 1
	world.issue({"type": SimCheats.COMMAND, "player": 0, "code": "diediedie"})
	for _tick: int in 25:
		world.tick()
	return has_helped and world.winner_team == 0 and SimCheats.recognise("hallo") == "" and not SimCommand.is_valid(world, {"type": SimCheats.COMMAND, "code": "steroids"})
