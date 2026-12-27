extends RefCounted

## Rules that keep network matches in step.


func _world() -> SimWorld:
	var settings: MatchSettings = MatchSettings.new()
	settings.map_seed = 11
	settings.map_size = 72
	settings.teams = [0, 1, 2]
	settings.humans = 2
	return MapGenerator.create_world(settings)


func test_people_share_a_map_with_computers() -> bool:
	var world: SimWorld = _world()
	return world.players[1].vision != null and not world.players[1].is_computer and world.players[2].is_computer and world.ais.size() == 1


func test_copies_of_a_world_stay_in_step() -> bool:
	var data: PackedByteArray = var_to_bytes(SimSave.to_data(_world()))
	var first: SimWorld = SimSave.from_data(bytes_to_var(data))
	var second: SimWorld = SimSave.from_data(bytes_to_var(data))
	second.settings.person = 1
	var workers: Array = first.units.values().filter(func(unit: SimUnit) -> bool: return unit.player == 1).map(func(unit: SimUnit) -> int: return unit.id)
	for tick: int in 600:
		for world: SimWorld in [first, second]:
			if tick == 20:
				world.issue({"type": &"move", "player": 1, "units": workers, "position": Vector2(36.0, 36.0)})
			if tick == 300:
				world.issue({"type": SimWorld.ABANDON, "player": 1})
			world.tick()
	return first.checksum() == second.checksum() and first.ais.size() == 2


func test_broken_commands_are_refused() -> bool:
	var world: SimWorld = _world()
	var good: Dictionary = {"type": &"move", "player": 0, "units": [1, 2], "position": Vector2(5.0, 5.0)}
	var broken: Array[Dictionary] = [
		{}, {"type": &"dance"}, {"type": &"move", "units": [1]}, {"type": &"move", "units": ["a"], "position": Vector2.ONE},
		{"type": &"move", "units": [1], "position": Vector2(-3.0, 0.0)}, {"type": &"train", "building": 1, "kind": &"dragon"},
		{"type": &"build", "units": [1], "kind": &"house", "cells": [Vector2i(500, 2)]},
		{"type": &"tribute", "receiver": 9, "resource": 0, "amount": 100}, {"type": &"tribute", "receiver": 1, "resource": 0, "amount": -100},
	]
	return SimCommand.is_valid(world, good) and not broken.any(func(command: Dictionary) -> bool: return SimCommand.is_valid(world, command))
