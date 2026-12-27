extends RefCounted

## Tests for fighting, hunting, priests, ships and towers.


func _arena() -> SimWorld:
	return SimWorld.new(40, 2)


func _run(world: SimWorld, seconds: float) -> void:
	for _tick: int in roundi(seconds * SimWorld.TICKS_PER_SECOND):
		world.tick()


func _interact(world: SimWorld, unit: SimUnit, target: SimEntity) -> void:
	world.issue({"type": &"interact", "player": unit.player, "units": [unit.id], "target": target.id})


func test_stronger_unit_wins_duel_with_expected_damage() -> bool:
	var world: SimWorld = _arena()
	var strong: SimUnit = world.add_unit(&"short_swordsman", 0, Vector2(10, 10))
	var weak: SimUnit = world.add_unit(&"clubman", 1, Vector2(12, 10))
	_run(world, 20.0)
	# 40 hit points at 7 per strike take 6 strikes; each club strike does 3 - 1.
	return not world.units.has(weak.id) and strong.hp >= 60 - 2 * 7 and strong.hp < 60 and strong.is_idle()


func test_armor_never_prevents_all_damage() -> bool:
	var world: SimWorld = _arena()
	var target: SimUnit = world.add_unit(&"centurion", 1, Vector2(10, 10))
	SimCombat.strike(world, target, 0, 0, 3, {}, {}, false)
	return target.hp == 159


func test_cavalry_bonus_against_barracks_infantry() -> bool:
	var world: SimWorld = _arena()
	var axeman: SimUnit = world.add_unit(&"axeman", 1, Vector2(10, 10))
	var stats: Dictionary = world.players[0].stats(&"cavalry")
	SimCombat.strike(world, axeman, 0, 0, stats["attack"], stats["bonus"], stats["multiplier"], false)
	return axeman.hp == 50 - 13


func test_archer_hits_from_a_distance() -> bool:
	var world: SimWorld = _arena()
	var archer: SimUnit = world.add_unit(&"bowman", 0, Vector2(10, 10))
	var house: SimBuilding = world.add_building(GameData.HOUSE, 1, Vector2i(20, 9), true)
	_interact(world, archer, house)
	_run(world, 12.0)
	return house.hp < 75 and archer.position.x < 16.0 and archer.position.x > 14.0


func test_catapult_hurts_everyone_nearby() -> bool:
	var world: SimWorld = _arena()
	var thrower: SimUnit = world.add_unit(&"catapult", 0, Vector2(5, 10))
	var enemy: SimUnit = world.add_unit(&"centurion", 1, Vector2(15, 10))
	var friend: SimUnit = world.add_unit(&"villager", 0, Vector2(15.6, 10))
	world.issue({"type": &"stop", "player": 1, "units": [enemy.id]})
	SimCombat.shoot(world, thrower, thrower.position, enemy, world.stats_of(thrower))
	_run(world, 0.2)
	enemy.position = Vector2(15, 10)
	friend.position = Vector2(15.6, 10)
	world.projectiles[0].elapsed = 99.0
	world.tick()
	return enemy.hp <= 160 - 52 and not world.units.has(friend.id)


func test_tower_defends_itself() -> bool:
	var world: SimWorld = _arena()
	world.add_building(&"watch_tower", 1, Vector2i(10, 10), true)
	var intruder: SimUnit = world.add_unit(GameData.VILLAGER, 0, Vector2(14, 11))
	_run(world, 5.0)
	return intruder.hp < 25


func test_soldiers_destroy_building() -> bool:
	var world: SimWorld = _arena()
	var house: SimBuilding = world.add_building(GameData.HOUSE, 1, Vector2i(20, 20), true)
	for index: int in 6:
		_interact(world, world.add_unit(&"axeman", 0, Vector2(15 + index * 0.6, 15)), house)
	_run(world, 20.0)
	return world.buildings.is_empty() and world.map.is_walkable(Vector2i(20, 20)) and world.players[1].housing == 0


func test_hunter_brings_meat_home() -> bool:
	var world: SimWorld = _arena()
	world.add_building(GameData.STORAGE_PIT, 0, Vector2i(10, 10), true)
	var hunter: SimUnit = world.add_unit(GameData.VILLAGER, 0, Vector2(14.5, 12.5))
	var prey: SimUnit = world.add_unit(&"gazelle", GameData.NATURE, Vector2(18.5, 12.5))
	_interact(world, hunter, prey)
	_run(world, 90.0)
	return not world.units.has(prey.id) and world.players[0].stock[GameData.Res.FOOD] >= 10


func test_lion_attacks_and_villager_fights_back() -> bool:
	var world: SimWorld = _arena()
	var lion: SimUnit = world.add_unit(&"lion", GameData.NATURE, Vector2(10, 10))
	var villager: SimUnit = world.add_unit(GameData.VILLAGER, 0, Vector2(12, 10))
	_run(world, 8.0)
	return villager.hp < 25 and (lion.hp < 20 or not world.units.has(lion.id))


func test_priest_converts_after_at_least_three_chants() -> bool:
	var world: SimWorld = _arena()
	var priest: SimUnit = world.add_unit(GameData.PRIEST, 0, Vector2(10, 10))
	var villager: SimUnit = world.add_unit(GameData.VILLAGER, 1, Vector2(16, 10))
	_interact(world, priest, villager)
	_run(world, 2.8)
	var is_loyal: bool = villager.player == 1
	_run(world, 60.0)
	return is_loyal and villager.player == 0 and world.players[0].population == 2 and world.players[1].population == 0


func test_buildings_need_monotheism() -> bool:
	var world: SimWorld = _arena()
	var priest: SimUnit = world.add_unit(GameData.PRIEST, 0, Vector2(10, 10))
	var house: SimBuilding = world.add_building(GameData.HOUSE, 1, Vector2i(13, 10), true)
	_interact(world, priest, house)
	_run(world, 1.0)
	var is_refused: bool = priest.is_idle()
	world.complete_tech(0, &"monotheism")
	_interact(world, priest, house)
	_run(world, 80.0)
	return is_refused and house.player == 0 and world.players[0].housing == 4 and world.players[1].housing == 0


func test_priest_heals() -> bool:
	var world: SimWorld = _arena()
	var priest: SimUnit = world.add_unit(GameData.PRIEST, 0, Vector2(10, 10))
	var patient: SimUnit = world.add_unit(&"axeman", 0, Vector2(13, 10))
	patient.hp = 10
	_interact(world, priest, patient)
	_run(world, 25.0)
	return patient.hp == 50 and priest.is_idle()


func _coast() -> SimWorld:
	var world: SimWorld = _arena()
	for y: int in 40:
		for x: int in range(15, 30):
			world.map.set_terrain(Vector2i(x, y), SimMap.Terrain.WATER)
	return world


func test_dock_only_at_the_shore() -> bool:
	var world: SimWorld = _coast()
	return (
		world.can_place(GameData.DOCK, Vector2i(15, 10)) and not world.can_place(GameData.DOCK, Vector2i(20, 10))
		and not world.can_place(GameData.DOCK, Vector2i(5, 10)) and not world.can_place(GameData.HOUSE, Vector2i(16, 10))
	)


func test_villager_builds_dock_and_boat_fishes() -> bool:
	var world: SimWorld = _coast()
	world.players[0].stock = [0, 200, 0, 0]
	world.add_building(GameData.TOWN_CENTER, 0, Vector2i(5, 5), true)
	world.add_unit(GameData.VILLAGER, 0, Vector2(12.5, 11.5))
	world.issue({"type": &"build", "player": 0, "units": world.units.keys(), "kind": GameData.DOCK, "cells": [Vector2i(15, 10)]})
	_run(world, 60.0)
	var dock: SimBuilding = world.buildings.values()[-1]
	world.issue({"type": &"train", "player": 0, "building": dock.id, "kind": &"fishing_boat"})
	_run(world, 21.0)
	var boat: SimUnit = world.units.values()[-1]
	_interact(world, boat, world.add_resource(GameData.FISH, Vector2i(22, 14)))
	_run(world, 60.0)
	return dock.is_complete and boat.kind == &"fishing_boat" and world.players[0].stock[GameData.Res.FOOD] >= 15


func test_transport_carries_units_across() -> bool:
	var world: SimWorld = _coast()
	var ship: SimUnit = world.add_unit(&"light_transport", 0, Vector2(17.5, 20.5))
	var soldier: SimUnit = world.add_unit(&"axeman", 0, Vector2(12.5, 20.5))
	_interact(world, soldier, ship)
	_run(world, 8.0)
	var is_aboard: bool = ship.cargo.size() == 1 and not world.units.has(soldier.id) and world.players[0].population == 2
	world.issue({"type": &"move", "player": 0, "units": [ship.id], "position": Vector2(31.5, 20.5)})
	_run(world, 20.0)
	return is_aboard and world.units.has(soldier.id) and soldier.position.x > 30.0


func test_battle_is_deterministic() -> bool:
	var checksums: Array[int] = []
	for _round: int in 2:
		var world: SimWorld = MapGenerator.create_world(MatchSettings.new())
		for index: int in 8:
			world.add_unit(&"axeman", index % 2, world.units.values()[(index % 2) * 3].position + Vector2(index, 1))
		var army: Array[int] = []
		var camp: SimBuilding = null
		for unit: SimUnit in world.units.values():
			if unit.player == 0:
				army.append(unit.id)
		for building: SimBuilding in world.buildings.values():
			if building.player == 1:
				camp = building
		world.issue({"type": &"interact", "player": 0, "units": army, "target": camp.id})
		_run(world, 60.0)
		checksums.append(world.checksum())
	return checksums[0] == checksums[1]


func test_only_useful_targets_can_be_used() -> bool:
	var world: SimWorld = SimWorld.new(24, 2)
	var villager: SimUnit = world.add_unit(GameData.VILLAGER, 0, Vector2(5.5, 5.5))
	var soldier: SimUnit = world.add_unit(&"clubman", 0, Vector2(6.5, 5.5))
	var priest: SimUnit = world.add_unit(GameData.PRIEST, 0, Vector2(7.5, 5.5))
	var enemy: SimUnit = world.add_unit(&"clubman", 1, Vector2(9.5, 5.5))
	var tree: SimResource = world.add_resource(GameData.TREE, Vector2i(3, 3))
	return (
		world.can_interact(villager, tree) and not world.can_interact(soldier, tree)
		and world.can_interact(soldier, enemy) and not world.can_interact(soldier, villager)
		and world.can_interact(priest, villager) and not world.can_interact(priest, priest)
	)


func test_attack_alarm_is_not_repeated_at_once() -> bool:
	var world: SimWorld = SimWorld.new(24, 2)
	var alarms: Array[int] = []
	world.notice.connect(func(player: int, key: StringName) -> void:
		if key == &"under_attack":
			alarms.append(player))
	var house: SimBuilding = world.add_building(GameData.HOUSE, 1, Vector2i(10, 10), true)
	for _blow: int in 5:
		SimCombat.strike(world, house, 0, 0, 5, {}, {}, false)
	return alarms == [1]


func test_higher_ground_strikes_harder() -> bool:
	var world: SimWorld = SimWorld.new(24, 2)
	for y: int in 25:
		for x: int in 25:
			world.map.heights[y * 25 + x] = clampi(12 - x, 0, 3)
	var tower: SimBuilding = world.add_building(&"watch_tower", 0, Vector2i(6, 6), true)
	var target: SimUnit = world.add_unit(&"war_elephant", 1, Vector2(12.6, 7.0))
	var seen: Dictionary = {}
	for _shot: int in 60:
		world.projectiles.clear()
		SimCombat.shoot(world, tower, tower.center(), target, world.stats_of(tower))
		seen[world.projectiles[0].attack] = true
	return seen.has(3) and seen.has(9) and is_equal_approx(world.map.height_at(Vector2(9.5, 3.0)), 2.5) and not world.map.is_flat(Rect2i(8, 3, 3, 3))
