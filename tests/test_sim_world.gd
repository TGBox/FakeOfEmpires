extends RefCounted

## Tests for the game rules, driven only through player commands.


func _village() -> SimWorld:
	var world: SimWorld = SimWorld.new(24)
	world.players[0].stock = [200, 200, 150, 0]
	world.add_building(GameData.TOWN_CENTER, 0, Vector2i(10, 10), true)
	world.add_unit(GameData.VILLAGER, 0, Vector2(9.5, 14.5))
	return world


func _run(world: SimWorld, seconds: float) -> void:
	for _tick: int in roundi(seconds * SimWorld.TICKS_PER_SECOND):
		world.tick()


func _first_unit(world: SimWorld) -> SimUnit:
	return world.units.values()[0]


func _order(world: SimWorld, type: StringName, data: Dictionary) -> void:
	data.merge({"type": type, "player": 0, "units": world.units.keys()})
	world.issue(data)


func test_gathering_brings_every_resource_home() -> bool:
	for kind: StringName in [GameData.TREE, GameData.BERRIES, GameData.STONE_MINE, GameData.GOLD_MINE]:
		var world: SimWorld = _village()
		var type: int = GameData.RESOURCES[kind]["type"]
		var before: int = world.players[0].stock[type]
		var source: SimResource = world.add_resource(kind, Vector2i(6, 14))
		_order(world, &"interact", {"target": source.id})
		_run(world, 45.0)
		var gained: int = world.players[0].stock[type] - before
		if gained < 10 or gained % 10 != 0 or source.amount + gained + _first_unit(world).carry_amount != GameData.RESOURCES[kind]["amount"]:
			return false
	return true


func test_gatherer_moves_on_and_finally_rests() -> bool:
	var world: SimWorld = _village()
	var first: SimResource = world.add_resource(GameData.TREE, Vector2i(6, 14))
	var second: SimResource = world.add_resource(GameData.TREE, Vector2i(5, 16))
	first.amount = 5
	second.amount = 12
	_order(world, &"interact", {"target": first.id})
	_run(world, 90.0)
	return world.resources.is_empty() and world.players[0].stock[GameData.Res.WOOD] == 217 and _first_unit(world).is_idle()


func test_granary_does_not_accept_wood() -> bool:
	var world: SimWorld = _village()
	var granary: SimBuilding = world.add_building(GameData.GRANARY, 0, Vector2i(2, 2), true)
	return granary.accepts(GameData.BERRIES) and not granary.accepts(GameData.TREE)


func test_house_costs_wood_and_raises_population_limit() -> bool:
	var world: SimWorld = _village()
	_order(world, &"build", {"kind": GameData.HOUSE, "cells": [Vector2i(5, 14)]})
	_run(world, 10.0)
	var is_unfinished: bool = world.players[0].housing == 4 and world.players[0].stock[GameData.Res.WOOD] == 170
	_run(world, 20.0)
	return is_unfinished and world.players[0].housing == 8 and _first_unit(world).is_idle()


func test_cannot_build_on_occupied_ground_or_without_wood() -> bool:
	var world: SimWorld = _village()
	_order(world, &"build", {"kind": GameData.HOUSE, "cells": [Vector2i(11, 11)]})
	_run(world, 0.1)
	world.players[0].stock[GameData.Res.WOOD] = 29
	_order(world, &"build", {"kind": GameData.HOUSE, "cells": [Vector2i(5, 14)]})
	_run(world, 0.1)
	return world.buildings.size() == 1 and world.players[0].stock[GameData.Res.WOOD] == 29


func test_only_one_town_center() -> bool:
	var world: SimWorld = _village()
	var is_blocked: bool = not world.is_building_available(GameData.TOWN_CENTER, 0)
	world.remove_entity(world.buildings.keys()[0])
	_order(world, &"build", {"kind": GameData.TOWN_CENTER, "cells": [Vector2i(5, 16)]})
	_run(world, 75.0)
	return is_blocked and world.has_building(GameData.TOWN_CENTER, 0, true)


func test_builder_inside_foundation_steps_out() -> bool:
	var world: SimWorld = _village()
	_order(world, &"build", {"kind": GameData.GRANARY, "cells": [Vector2i(8, 13)]})
	_run(world, 45.0)
	return world.has_building(GameData.GRANARY, 0, true) and world.map.is_walkable(_first_unit(world).cell())


func test_training_waits_for_houses() -> bool:
	var world: SimWorld = _village()
	world.players[0].stock[GameData.Res.FOOD] = 200
	for _index: int in 4:
		world.issue({"type": &"train", "player": 0, "building": world.buildings.keys()[0], "kind": GameData.VILLAGER})
	_run(world, 90.0)
	var is_capped: bool = world.players[0].population == 4 and world.players[0].stock[GameData.Res.FOOD] == 0
	world.add_building(GameData.HOUSE, 0, Vector2i(2, 2), true)
	_run(world, 1.0)
	return is_capped and world.players[0].population == 5


func test_cancelled_training_is_refunded() -> bool:
	var world: SimWorld = _village()
	var id: int = world.buildings.keys()[0]
	world.issue({"type": &"train", "player": 0, "building": id, "kind": GameData.VILLAGER})
	world.issue({"type": &"cancel", "player": 0, "building": id})
	_run(world, 25.0)
	return world.players[0].stock[GameData.Res.FOOD] == 200 and world.units.size() == 1


func test_group_move_reaches_goal_without_overlap() -> bool:
	var world: SimWorld = _village()
	for index: int in 11:
		world.add_unit(GameData.VILLAGER, 0, Vector2(2.5 + index, 16.5))
	_order(world, &"move", {"position": Vector2(18.5, 4.5)})
	_run(world, 40.0)
	for unit: SimUnit in world.units.values():
		if not unit.is_idle() or unit.position.distance_to(Vector2(18.5, 4.5)) > 3.0:
			return false
		for other: SimUnit in world.units.values():
			if other != unit and other.position.distance_to(unit.position) < 0.35:
				return false
	return true


func test_unreachable_target_makes_unit_rest() -> bool:
	var world: SimWorld = _village()
	var tree: SimResource = world.add_resource(GameData.GOLD_MINE, Vector2i(3, 3))
	for cell: Vector2i in SimMap.ring(Rect2i(3, 3, 1, 1), 1):
		world.map.set_terrain(cell, SimMap.Terrain.WATER)
	_order(world, &"interact", {"target": tree.id})
	_run(world, 2.0)
	return _first_unit(world).is_idle()


func test_same_seed_and_commands_give_same_game() -> bool:
	var checksums: Array[int] = []
	for _run_index: int in 2:
		var world: SimWorld = MapGenerator.create_world(MatchSettings.single_player(1234))
		var target: int = world.resources.keys()[0]
		_order(world, &"interact", {"target": target})
		_run(world, 20.0)
		_order(world, &"move", {"position": Vector2(30, 30)})
		_run(world, 10.0)
		checksums.append(world.checksum())
	return checksums[0] == checksums[1]


func test_every_start_offers_all_resources() -> bool:
	for map_seed: int in range(1, 26):
		var world: SimWorld = MapGenerator.create_world(MatchSettings.single_player(map_seed))
		var villager: SimUnit = _first_unit(world)
		var region: int = world.map.region_at(villager.cell())
		var found: Dictionary = {}
		for resource: SimResource in world.resources.values():
			if resource.kind == GameData.FISH or Vector2(resource.cell).distance_to(villager.position) > 18.0:
				continue
			for cell: Vector2i in SimMap.ring(Rect2i(resource.cell, Vector2i.ONE), 1):
				if world.map.region_at(cell) == region:
					found[resource.kind] = true
		if world.players[0].population != GameData.START_VILLAGERS or found.size() != 4 or region == 0:
			push_error("Unfair start for seed %d: region %d, %s" % [map_seed, region, found.keys()])
			return false
	return true
