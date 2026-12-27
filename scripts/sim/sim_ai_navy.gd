class_name SimAiNavy
extends RefCounted

## The part of a computer player that deals with water: docks, fishing,
## warships and landings on islands that nobody can walk to.

enum Landing { NONE, BOARDING, SAILING }

const RESEARCH: Array[StringName] = [&"fishing_ship_tech", &"war_galley_tech", &"heavy_transport_tech", &"trireme_tech"]
const SMALLEST_SEA: int = 250
const FISHERS: int = 4
const DOCK_DISTANCE: int = 24
const CHECK_TICKS: int = 600
const BOARDING_TICKS: int = 60 * SimWorld.TICKS_PER_SECOND
const SAILING_TICKS: int = 120 * SimWorld.TICKS_PER_SECOND


static func update(world: SimWorld, ai: SimAi, owner: SimPlayer, state: Dictionary) -> void:
	if world.tick_count >= ai.next_sea_check_tick:
		ai.next_sea_check_tick = world.tick_count + CHECK_TICKS
		ai.is_cut_off = _is_cut_off(world, ai)
		if ai.sea_region == 0 and ai.has_shore:
			_look_for_shore(world, ai)
	if ai.sea_region == 0:
		return
	var docks: Array = state["buildings"].get(GameData.DOCK, [])
	if docks.is_empty():
		var is_wanted: bool = ai.is_cut_off or ai.difficulty >= MatchSettings.Difficulty.MEDIUM and owner.age >= GameData.Age.TOOL
		if is_wanted and state["villagers"].size() >= 9 and owner.can_afford(owner.stats(GameData.DOCK)["cost"]) and state["sites"].size() < 2:
			var builders: Array[int] = ai._pick_builders(state, Vector2(ai.dock_cell), 2)
			ai._issue(world, &"build", {"units": builders, "kind": GameData.DOCK, "cells": [ai.dock_cell]})
			# If something is in the way by then, look for another spot.
			ai.sea_region = 0
		return
	var dock: SimBuilding = ai._idle_building(state, GameData.DOCK)
	var fishers: Array[SimUnit] = []
	var transports: Array[SimUnit] = []
	var warships: Array[SimUnit] = []
	for ship: SimUnit in state["ships"]:
		if world.has_tag(ship, &"fisher"):
			fishers.append(ship)
		elif world.has_tag(ship, &"transport"):
			transports.append(ship)
		elif world.has_tag(ship, &"warship"):
			warships.append(ship)
	_fish(world, ai, fishers)
	_command_warships(world, ai, warships)
	if ai.is_cut_off:
		_land(world, ai, state, transports)
	if dock == null or owner.population + state["queued"] >= owner.population_limit():
		return
	if owner.age >= GameData.Age.BRONZE:
		for tech: StringName in RESEARCH:
			if world.is_tech_available(tech, ai.player) and ai._can_spend(world, owner, GameData.TECHS[tech]["cost"]):
				ai._issue(world, &"research", {"building": dock.id, "tech": tech})
				return
	if fishers.size() < FISHERS and _find_fish(world, ai, dock.center()) != null:
		_train(world, ai, owner, dock, &"fishing_boat")
	elif ai.is_cut_off and transports.size() < _transports_needed(world, ai, owner) and owner.age >= GameData.Age.TOOL:
		_train(world, ai, owner, dock, &"light_transport")
	elif owner.age >= GameData.Age.TOOL and warships.size() < (2 + owner.age * 2 if ai.is_cut_off else 2):
		_train(world, ai, owner, dock, &"scout_ship")


static func _train(world: SimWorld, ai: SimAi, owner: SimPlayer, dock: SimBuilding, kind: StringName) -> void:
	if ai._can_spend(world, owner, owner.stats(owner.current_kind(kind))["cost"]):
		ai._issue(world, &"train", {"building": dock.id, "kind": kind})


## Label of the ground around a building.
static func ground_region(world: SimWorld, spot: Vector2) -> int:
	return world.map.region_at(world.map.nearest_walkable(Vector2i(spot.floor())))


static func _is_cut_off(world: SimWorld, ai: SimAi) -> bool:
	var home: int = ground_region(world, ai.home)
	var has_enemy: bool = false
	for building: SimBuilding in world.buildings.values():
		if building.player >= 0 and world.is_hostile(ai.player, building.player) and building.kind != GameData.DOCK:
			has_enemy = true
			if ground_region(world, building.center()) == home:
				return false
	return has_enemy


## Finds the closest place for a dock at a sea that is worth sailing.
static func _look_for_shore(world: SimWorld, ai: SimAi) -> void:
	var home: int = ground_region(world, ai.home)
	var sizes: Dictionary[int, int] = {}
	for radius: int in range(6, DOCK_DISTANCE):
		for cell: Vector2i in SimMap.ring(Rect2i(Vector2i(ai.home.floor()), Vector2i.ONE), radius):
			var region: int = world.map.region_at(cell, GameData.Layer.WATER)
			if region == 0 or not world.map.in_bounds(cell + Vector2i.ONE * 2) or not world.can_place(GameData.DOCK, cell):
				continue
			if not sizes.has(region):
				sizes[region] = world.map.region_size(region, GameData.Layer.WATER)
			if sizes[region] < SMALLEST_SEA:
				continue
			for neighbour: Vector2i in SimMap.ring(Rect2i(cell, Vector2i.ONE * 3), 1):
				if world.map.region_at(neighbour) == home:
					ai.sea_region = region
					ai.dock_cell = cell
					return
	ai.has_shore = false


# --- ships ------------------------------------------------------------------

static func _find_fish(world: SimWorld, ai: SimAi, from: Vector2) -> SimResource:
	var best: SimResource = null
	var best_distance: float = 30.0
	for resource: SimResource in world.resources.values():
		if resource.kind != GameData.FISH or not _is_at_sea(world, ai, resource.cell):
			continue
		var distance: float = from.distance_to(resource.cell)
		if distance < best_distance:
			best = resource
			best_distance = distance
	return best


static func _is_at_sea(world: SimWorld, ai: SimAi, cell: Vector2i) -> bool:
	for offset: Vector2i in SimMap.NEIGHBOURS:
		if world.map.region_at(cell + offset, GameData.Layer.WATER) == world.map.region_at(ai.sea_cell(world), GameData.Layer.WATER):
			return true
	return false


static func _fish(world: SimWorld, ai: SimAi, fishers: Array[SimUnit]) -> void:
	for ship: SimUnit in fishers:
		if ship.is_idle():
			var fish: SimResource = _find_fish(world, ai, ship.position)
			if fish != null:
				ai._issue(world, &"interact", {"units": [ship.id], "target": fish.id})


## Warships hunt enemy ships and docks.
static func _command_warships(world: SimWorld, ai: SimAi, warships: Array[SimUnit]) -> void:
	var idle: Array[int] = []
	for ship: SimUnit in warships:
		if ship.is_idle():
			idle.append(ship.id)
	if idle.size() < 2:
		return
	var from: Vector2 = world.units[idle[0]].position
	var target: SimEntity = null
	var best: float = INF
	for unit: SimUnit in world.units.values():
		if unit.layer == GameData.Layer.WATER and SimCombat.is_enemy(world, world.units[idle[0]], unit) and unit.position.distance_to(from) < best:
			target = unit
			best = unit.position.distance_to(from)
	for building: SimBuilding in world.buildings.values():
		if building.kind == GameData.DOCK and SimCombat.is_enemy(world, world.units[idle[0]], building) and building.center().distance_to(from) < best:
			target = building
			best = building.center().distance_to(from)
	if target != null and not (ai.is_peaceful and best > 14.0):
		ai._issue(world, &"interact", {"units": idle, "target": target.id})


# --- landings ---------------------------------------------------------------

static func _transports_needed(world: SimWorld, ai: SimAi, owner: SimPlayer) -> int:
	var room: int = owner.stats(owner.current_kind(&"light_transport"))["capacity"]
	return clampi(ceili(float(ai.army_wanted()) / room), 1, 3)


static func _land(world: SimWorld, ai: SimAi, state: Dictionary, transports: Array[SimUnit]) -> void:
	var aboard: int = 0
	for ship: SimUnit in transports:
		aboard += ship.cargo.size()
	match ai.landing:
		Landing.NONE:
			_board(world, ai, state, transports)
		Landing.BOARDING:
			var is_boarding: bool = state["army"].any(func(unit: SimUnit) -> bool: return unit.order == SimUnit.Order.BOARD)
			if is_boarding and world.tick_count < ai.landing_tick + BOARDING_TICKS:
				return
			var beach: Vector2i = _find_beach(world, ai)
			if aboard == 0 or beach == SimUnit.NO_CELL:
				ai.landing = Landing.NONE
				ai.next_attack_tick = world.tick_count + 30 * SimWorld.TICKS_PER_SECOND
				return
			for ship: SimUnit in transports:
				if not ship.cargo.is_empty():
					ai._issue(world, &"move", {"units": [ship.id], "position": Vector2(beach) + Vector2(0.5, 0.5)})
			ai.landing = Landing.SAILING
			ai.landing_tick = world.tick_count
		Landing.SAILING:
			if aboard > 0 and world.tick_count < ai.landing_tick + SAILING_TICKS:
				return
			ai.landing = Landing.NONE
			ai.wave += 1
			ai.next_attack_tick = world.tick_count + ai._skill()["patience"] / 3 * SimWorld.TICKS_PER_SECOND
			# The empty ships come back for the next group.
			var empty: Array[int] = []
			for ship: SimUnit in transports:
				empty.append(ship.id)
			ai._issue(world, &"move", {"units": empty, "position": Vector2(ai.sea_cell(world)) + Vector2(0.5, 0.5)})


static func _board(world: SimWorld, ai: SimAi, state: Dictionary, transports: Array[SimUnit]) -> void:
	if ai.is_peaceful or transports.is_empty() or world.tick_count < ai.next_attack_tick:
		return
	var home: int = ground_region(world, ai.home)
	var soldiers: Array[SimUnit] = state["army"].filter(func(unit: SimUnit) -> bool: return world.map.region_at(unit.cell()) == home)
	if soldiers.size() < ai.army_wanted():
		return
	var next: int = 0
	for ship: SimUnit in transports:
		var room: int = world.stats_of(ship)["capacity"] - ship.cargo.size()
		var group: Array[int] = []
		while group.size() < room and next < soldiers.size():
			group.append(soldiers[next].id)
			next += 1
		if not group.is_empty():
			ai._issue(world, &"interact", {"units": group, "target": ship.id})
	ai.landing = Landing.BOARDING
	ai.landing_tick = world.tick_count


## A shore on the island of the closest enemy, near one of the buildings there.
static func _find_beach(world: SimWorld, ai: SimAi) -> Vector2i:
	var target: SimEntity = ai._find_target(world, ai.home, 0)
	if target == null:
		return SimUnit.NO_CELL
	var middle: Vector2i = Vector2i(SimCombat.center_of(target).floor())
	var region: int = ground_region(world, middle)
	var sea: int = world.map.region_at(ai.sea_cell(world), GameData.Layer.WATER)
	for radius: int in range(1, 40):
		for cell: Vector2i in SimMap.ring(Rect2i(middle, Vector2i.ONE), radius):
			if world.map.region_at(cell) != region:
				continue
			for offset: Vector2i in SimMap.NEIGHBOURS:
				if world.map.region_at(cell + offset, GameData.Layer.WATER) == sea:
					return cell
	return SimUnit.NO_CELL
