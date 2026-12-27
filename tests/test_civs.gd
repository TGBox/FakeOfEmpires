extends RefCounted

## Civilizations, trade, tributes and standing ground.


func _run(world: SimWorld, seconds: float) -> void:
	for _tick: int in int(seconds * SimWorld.TICKS_PER_SECOND):
		world.tick()


func test_missing_entries_exist() -> bool:
	var units: Dictionary = GameData.UNITS.merged(GameData.BUILDINGS)
	for civ: StringName in CivData.CIVS:
		for item: StringName in CivData.CIVS[civ]["missing"]:
			if not units.has(item) and not GameData.TECHS.has(item):
				push_error("%s: %s" % [civ, item])
				return false
		for effect: Dictionary in CivData.CIVS[civ]["effects"]:
			for kind: StringName in effect.get("kinds", []):
				if not units.has(kind):
					push_error("%s: %s" % [civ, kind])
					return false
	return CivData.CIVS.size() == 12


func test_bonuses_change_only_the_own_civilization() -> bool:
	var shang: SimPlayer = SimPlayer.new()
	shang.choose_civ(&"shang")
	var plain: SimPlayer = SimPlayer.new()
	var assyrian: SimPlayer = SimPlayer.new()
	assyrian.choose_civ(&"assyrian")
	return shang.stats(&"villager")["cost"][0] == 35 and plain.stats(&"villager")["cost"][0] == 50 \
		and shang.stats(&"small_wall")["hp"] == 400 and is_equal_approx(assyrian.stats(&"bowman")["reload"], 1.0) \
		and is_equal_approx(assyrian.stats(&"villager")["speed"], 1.43)


func test_missing_things_cannot_be_used() -> bool:
	var world: SimWorld = SimWorld.new(40, 1)
	world.players[0].choose_civ(&"persian")
	world.add_building(GameData.TOWN_CENTER, 0, Vector2i(3, 3), true)
	world.add_building(&"barracks", 0, Vector2i(8, 3), true)
	world.add_building(&"stable", 0, Vector2i(13, 3), true)
	world.players[0].age = GameData.Age.IRON
	return not world.is_building_available(&"academy", 0) and world.is_building_available(&"archery_range", 0) \
		and not world.is_unit_available(&"chariot", 0) and not world.is_tech_visible(&"wheel", 0) and world.is_tech_visible(&"woodworking", 0)


func _harbour() -> SimWorld:
	var world: SimWorld = SimWorld.new(48, 2)
	for y: int in 48:
		for x: int in range(10, 38):
			world.map.set_terrain(Vector2i(x, y), SimMap.Terrain.WATER)
	world.add_building(GameData.DOCK, 0, Vector2i(10, 20), true)
	world.add_building(GameData.DOCK, 1, Vector2i(34, 20), true)
	return world


func test_trade_ship_turns_wood_into_gold() -> bool:
	var world: SimWorld = _harbour()
	world.players[0].stock.assign([0, 60, 0, 0])
	var ship: SimUnit = world.add_unit(&"trade_boat", 0, Vector2(15.5, 21.5))
	world.issue({"type": &"interact", "player": 0, "units": [ship.id], "target": world.buildings.keys()[1]})
	_run(world, 50.0)
	var value: int = SimTrade.load_value(world.buildings.values()[0], world.buildings.values()[1])
	return world.players[0].stock[GameData.Res.GOLD] == value and value == 18 and world.players[0].stock[GameData.Res.WOOD] == 20


func test_tribute_costs_a_fee_without_coinage() -> bool:
	var world: SimWorld = SimWorld.new(24, 2)
	world.add_building(&"market", 0, Vector2i(3, 3), true)
	world.players[0].stock.assign([500, 0, 0, 0])
	var command: Dictionary = {"type": &"tribute", "player": 0, "receiver": 1, "resource": GameData.Res.FOOD, "amount": 100}
	world.issue(command)
	world.tick()
	var has_paid_fee: bool = world.players[0].stock[0] == 375 and world.players[1].stock[0] == 100
	world.players[0].has_coinage = true
	world.issue(command)
	world.tick()
	return has_paid_fee and world.players[0].stock[0] == 275 and world.players[1].stock[0] == 200


func test_unit_that_holds_does_not_follow() -> bool:
	var world: SimWorld = SimWorld.new(24, 2)
	var guard: SimUnit = world.add_unit(&"clubman", 0, Vector2(5.5, 5.5))
	world.issue({"type": &"hold", "player": 0, "units": [guard.id]})
	world.add_unit(GameData.VILLAGER, 1, Vector2(9.5, 5.5))
	_run(world, 5.0)
	var has_stayed: bool = guard.position.distance_to(Vector2(5.5, 5.5)) < 0.1
	world.issue({"type": &"stop", "player": 0, "units": [guard.id]})
	_run(world, 5.0)
	return has_stayed and guard.position.distance_to(Vector2(5.5, 5.5)) > 1.0
