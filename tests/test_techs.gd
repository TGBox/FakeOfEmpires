extends RefCounted

## Tests for ages, technologies and what they unlock.


func _rich_world() -> SimWorld:
	var world: SimWorld = SimWorld.new(40)
	world.players[0].stock = [9000, 9000, 9000, 9000]
	world.add_building(GameData.TOWN_CENTER, 0, Vector2i(10, 10), true)
	return world


func _run(world: SimWorld, seconds: float) -> void:
	for _tick: int in roundi(seconds * SimWorld.TICKS_PER_SECOND):
		world.tick()


func _research(world: SimWorld, tech: StringName) -> void:
	for building: SimBuilding in world.buildings.values():
		if building.kind == GameData.TECHS[tech]["at"]:
			world.issue({"type": &"research", "player": 0, "building": building.id, "tech": tech})
			_run(world, GameData.TECHS[tech]["time"] + 0.2)
			return


func test_tables_are_consistent() -> bool:
	var kinds: Dictionary = GameData.UNITS.merged(GameData.BUILDINGS)
	for tech: StringName in GameData.TECHS:
		var data: Dictionary = GameData.TECHS[tech]
		if not GameData.BUILDINGS.has(data["at"]) or data["cost"].size() != 4:
			push_error("Bad technology: %s" % tech)
			return false
		for key: String in ["needs", "also"]:
			if data.has(key) and not GameData.TECHS.has(data[key]):
				push_error("Unknown requirement of %s" % tech)
				return false
		for effect: Dictionary in data["effects"]:
			for old: StringName in effect.get("upgrade", {}):
				if not kinds.has(old) or not kinds.has(effect["upgrade"][old]):
					push_error("Unknown upgrade in %s" % tech)
					return false
			for field: String in effect.get("player", {}):
				if SimPlayer.new().get(field) == null:
					push_error("Unknown field in %s" % tech)
					return false
	for kind: StringName in GameData.BUILDINGS:
		var data: Dictionary = GameData.BUILDINGS[kind].merged(GameData.BUILDING_DEFAULTS)
		for unit: StringName in data["trains"]:
			if not GameData.UNITS.has(unit):
				return false
		if data["needs"] != &"" and not GameData.BUILDINGS.has(data["needs"]):
			return false
		if data["requires"] != &"" and not GameData.TECHS.has(data["requires"]):
			return false
	for kind: StringName in GameData.UNITS:
		var needed: StringName = GameData.UNITS[kind].get("requires", &"")
		if needed != &"" and not GameData.TECHS.has(needed):
			return false
	return true


## Plays through the ages and researches everything, as a player could.
func test_whole_tech_tree_can_be_researched() -> bool:
	var world: SimWorld = _rich_world()
	var owner: SimPlayer = world.players[0]
	var column: int = 0
	for round_index: int in 12:
		for kind: StringName in GameData.BUILDINGS:
			var is_base: bool = GameData.BUILDINGS[kind].get("tags", []).is_empty() and kind not in [&"wonder", &"farm", &"dock"]
			if is_base and not world.has_building(kind, 0) and world.is_building_available(kind, 0):
				world.add_building(kind, 0, Vector2i(1 + column % 9 * 4, 20 + column / 9 * 4), true)
				column += 1
			if kind == &"dock" and not world.has_building(kind, 0):
				world.add_building(kind, 0, Vector2i(1, 34), true)
		for tech: StringName in GameData.TECHS:
			owner.stock = [9000, 9000, 9000, 9000]
			if world.is_tech_available(tech, 0):
				_research(world, tech)
	for tech: StringName in GameData.TECHS:
		if not owner.techs.has(tech):
			push_error("Never became available: %s" % tech)
			return false
	return owner.age == GameData.Age.IRON


func test_age_needs_two_buildings() -> bool:
	var world: SimWorld = _rich_world()
	world.add_building(&"barracks", 0, Vector2i(2, 2), true)
	world.add_building(&"barracks", 0, Vector2i(6, 2), true)
	var is_blocked: bool = not world.is_tech_available(&"tool_age", 0)
	world.add_building(GameData.GRANARY, 0, Vector2i(2, 6), true)
	_research(world, &"tool_age")
	return is_blocked and world.players[0].age == GameData.Age.TOOL and world.is_building_available(&"market", 0)


func test_axe_upgrades_existing_and_new_units() -> bool:
	var world: SimWorld = _rich_world()
	var barracks: SimBuilding = world.add_building(&"barracks", 0, Vector2i(2, 2), true)
	var veteran: SimUnit = world.add_unit(&"clubman", 0, Vector2(20, 20))
	veteran.hp = 30
	world.complete_tech(0, &"tool_age")
	_research(world, &"axe")
	world.issue({"type": &"train", "player": 0, "building": barracks.id, "kind": &"clubman"})
	_run(world, 28.0)
	return veteran.kind == &"axeman" and veteran.hp == 40 and world.units.values()[-1].kind == &"axeman" and world.units.size() == 2


func test_attack_and_armor_techs_only_touch_their_class() -> bool:
	var player: SimPlayer = SimPlayer.new()
	player.apply_tech(&"toolworking")
	player.apply_tech(&"leather_infantry")
	player.apply_tech(&"woodworking")
	return (
		player.stats(&"axeman")["attack"] == 7 and player.stats(&"bowman")["attack"] == 3
		and player.stats(&"war_elephant")["attack"] == 15 and player.stats(&"axeman")["armor"] == 2
		and player.stats(&"cavalry")["armor"] == 0 and player.stats(&"bowman")["range"] == 6.0
		and player.stats(&"watch_tower")["range"] == 6.0 and GameData.UNITS[&"axeman"]["attack"] == 5
	)


func test_cancelled_research_can_start_again() -> bool:
	var world: SimWorld = _rich_world()
	var granary: SimBuilding = world.add_building(GameData.GRANARY, 0, Vector2i(2, 2), true)
	world.complete_tech(0, &"tool_age")
	world.issue({"type": &"research", "player": 0, "building": granary.id, "tech": &"watch_tower_tech"})
	_run(world, 1.0)
	var is_running: bool = not world.is_tech_available(&"watch_tower_tech", 0)
	world.issue({"type": &"cancel", "player": 0, "building": granary.id})
	_run(world, 1.0)
	return is_running and world.is_tech_available(&"watch_tower_tech", 0) and world.players[0].stock[GameData.Res.FOOD] == 9000


func test_farm_feeds_and_runs_out() -> bool:
	var world: SimWorld = _rich_world()
	world.add_building(&"market", 0, Vector2i(2, 2), true)
	world.complete_tech(0, &"tool_age")
	world.add_unit(GameData.VILLAGER, 0, Vector2(14.5, 14.5))
	world.issue({"type": &"build", "player": 0, "units": world.units.keys(), "kind": GameData.FARM, "cells": [Vector2i(13, 13)]})
	_run(world, 40.0)
	var farm: SimBuilding = world.buildings.values()[-1]
	var is_farmed: bool = farm.kind == GameData.FARM and farm.farmer_id == world.units.keys()[0]
	farm.food = 25
	var before: int = world.players[0].stock[GameData.Res.FOOD]
	_run(world, 120.0)
	return is_farmed and not world.buildings.has(farm.id) and world.players[0].stock[GameData.Res.FOOD] > before


func test_wall_line_is_built_segment_by_segment() -> bool:
	var world: SimWorld = _rich_world()
	world.complete_tech(0, &"tool_age")
	world.complete_tech(0, &"small_wall_tech")
	world.add_unit(GameData.VILLAGER, 0, Vector2(20.5, 20.5))
	world.issue({"type": &"build", "player": 0, "units": world.units.keys(), "kind": GameData.SMALL_WALL, "cells": [Vector2i(22, 20), Vector2i(23, 20), Vector2i(24, 20)]})
	_run(world, 40.0)
	for building: SimBuilding in world.buildings.values():
		if not building.is_complete:
			return false
	return world.buildings.size() == 4 and world.players[0].stock[GameData.Res.STONE] == 8985
