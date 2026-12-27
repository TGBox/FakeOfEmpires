extends RefCounted

## Every mission can be built, starts undecided and can be won.


func test_every_mission_can_be_built() -> bool:
	for campaign: StringName in Campaigns.CAMPAIGNS:
		for index: int in Campaigns.mission_count(campaign):
			var world: SimWorld = Campaigns.create_world(campaign, index)
			var data: Dictionary = Campaigns.mission(campaign, index)
			for _tick: int in 25:
				world.tick()
			var expected: Dictionary[StringName, int] = {}
			for entry: Dictionary in data.get("add", []):
				expected[entry["add"]] = expected.get(entry["add"], 0) + entry.get("count", 1)
			for entity: SimEntity in world.units.values() + world.buildings.values():
				if expected.has(entity.kind):
					expected[entity.kind] -= 1
			if world.winner_team != -1 or expected.values().any(func(left: int) -> bool: return left > 0):
				printerr("%s %d: Sieger %d, es fehlt %s" % [campaign, index, world.winner_team, expected])
				return false
	return true


func _world() -> SimWorld:
	var world: SimWorld = SimWorld.new(24, 2)
	world.add_building(GameData.TOWN_CENTER, 0, Vector2i(3, 3), true)
	world.add_building(GameData.TOWN_CENTER, 1, Vector2i(16, 16), true)
	return world


func test_all_goals_win() -> bool:
	var world: SimWorld = _world()
	world.goals.assign([{"type": &"own", "kind": &"house", "count": 1}, {"type": &"kills", "count": 2}])
	world.add_building(GameData.HOUSE, 0, Vector2i(8, 3), true)
	SimVictory.update(world)
	var is_open: bool = world.winner_team == -1 and world.goals[0]["is_met"] and not world.goals[1].get("is_met", false)
	world.players[0].kills = 2
	SimVictory.update(world)
	return is_open and world.winner_team == 0 and world.victory_reason == &"goals"


func test_broken_condition_loses() -> bool:
	var world: SimWorld = _world()
	var priest: SimUnit = world.add_unit(GameData.PRIEST, 0, Vector2(8.5, 8.5))
	world.goals.assign([{"type": &"survive", "count": 60}, {"type": &"protect", "id": priest.id}])
	SimVictory.update(world)
	var is_open: bool = world.winner_team == -1
	world.kill(priest)
	SimVictory.update(world)
	return is_open and world.winner_team == 1


func test_reach_counts_units_at_the_spot() -> bool:
	var world: SimWorld = _world()
	var goal: Dictionary = {"type": &"reach", "kind": GameData.ARTIFACT, "spot": Vector2(10.0, 10.0), "count": 1}
	world.add_unit(GameData.VILLAGER, 0, Vector2(10.5, 10.5))
	var is_wrong_kind: bool = SimGoals.is_reached(world, goal)
	world.add_unit(GameData.ARTIFACT, 0, Vector2(11.5, 10.5))
	return not is_wrong_kind and SimGoals.is_reached(world, goal)


func test_edited_map_becomes_a_scenario() -> bool:
	var map: SimWorld = ScenarioBuilder.blank(72, SimMap.Terrain.GRASS, 2)
	MapEditing.paint(map, Rect2i(0, 0, 10, 72), SimMap.Terrain.WATER)
	var is_put: bool = MapEditing.put(map, GameData.TOWN_CENTER, 0, Vector2i(20, 20)) and MapEditing.put(map, GameData.TOWN_CENTER, 1, Vector2i(50, 50))
	is_put = is_put and MapEditing.put(map, GameData.PRIEST, 0, Vector2i(26, 20)) and MapEditing.put(map, GameData.TREE, 0, Vector2i(30, 30))
	is_put = is_put and not MapEditing.put(map, GameData.TREE, 0, Vector2i(30, 30)) and not MapEditing.put(map, GameData.HOUSE, 0, Vector2i(3, 3))
	map.settings.roster[0]["age"] = GameData.Age.BRONZE
	map.settings.roster[1]["mode"] = ScenarioBuilder.Mode.PASSIVE
	map.goals.append({"type": &"protect", "id": MapEditing.entity_at(map, Vector2i(26, 20)), "kind": GameData.PRIEST})
	var world: SimWorld = ScenarioBuilder.rebuild(SimSave.from_data(SimSave.to_data(map)), false)
	for _tick: int in 25:
		world.tick()
	return is_put and world.winner_team == -1 and world.goals.size() == 2 and world.players[0].age == GameData.Age.BRONZE and world.ais.size() == 1 \
		and world.ais[0].is_peaceful and world.get_entity(world.goals[1]["id"]).kind == GameData.PRIEST and world.resources.size() == 1


func test_hills_keep_gentle_slopes() -> bool:
	var map: SimWorld = ScenarioBuilder.blank(72, SimMap.Terrain.GRASS, 1)
	for level: int in range(1, 4):
		MapEditing.set_level(map, Rect2i(30, 30, 3, 3), level, true)
	MapEditing.put(map, GameData.HOUSE, 0, Vector2i(31, 31))
	var is_blocked: bool = not MapEditing.set_level(map, Rect2i(32, 32, 1, 1), 1, false)
	return is_blocked and map.map.height_at(Vector2(31.5, 31.5)) == 3.0 and map.map.height_at(Vector2(28.0, 31.0)) == 1.0 and map.map.height_at(Vector2(27.0, 31.0)) == 0.0
