class_name SimAi
extends RefCounted

## Computer player. It only uses the same commands as a person, but knows the
## whole map. Part of the simulation, so it has to stay deterministic.

const THINK_TICKS: int = 20
const DROP_DISTANCE: float = 7.0
## Per difficulty: villagers per age, army for the first attack, seconds before
## it, seconds between decisions and how much every attack grows.
const SKILL: Array[Dictionary] = [
	{"villagers": [8, 12, 14, 16], "army": 5, "patience": 1500, "pause": 6, "growth": 1, "stock": 1.0},
	{"villagers": [11, 16, 19, 21], "army": 7, "patience": 1020, "pause": 3, "growth": 2, "stock": 1.0},
	{"villagers": [14, 20, 24, 26], "army": 9, "patience": 720, "pause": 2, "growth": 2, "stock": 1.0},
	{"villagers": [17, 24, 27, 28], "army": 11, "patience": 540, "pause": 1, "growth": 3, "stock": 1.0},
	{"villagers": [19, 26, 28, 28], "army": 12, "patience": 420, "pause": 1, "growth": 3, "stock": 1.25},
]
const AGE_TECHS: Array[StringName] = [&"tool_age", &"bronze_age", &"iron_age"]
## Buildings in the order in which they are wanted, by age.
const BUILD_ORDER: Array = [
	[&"barracks", &"storage_pit", &"granary"],
	[&"market", &"archery_range", &"stable"],
	[&"temple", &"government_center", &"academy", &"siege_workshop"],
	[&"siege_workshop", &"academy"],
]
const RESEARCH: Array[StringName] = [
	&"axe", &"toolworking", &"woodworking", &"gold_mining", &"domestication", &"leather_infantry",
	&"wheel", &"shortsword", &"improved_bow", &"artisanship", &"plow", &"metalworking", &"scale_infantry",
	&"leather_archers", &"leather_cavalry", &"composite_bow", &"broadsword", &"bronze_shield", &"nobility", &"architecture",
	&"scale_cavalry", &"scale_archers", &"astrology", &"watch_tower_tech", &"catapult_tech", &"metallurgy", &"longsword",
	&"craftsmanship", &"irrigation", &"coinage", &"phalanx_tech", &"heavy_cavalry_tech", &"chain_infantry", &"chain_cavalry",
	&"iron_shield", &"ballistics", &"alchemy", &"engineering", &"aristocracy", &"siegecraft", &"stone_mining", &"fanaticism",
	&"legion_tech", &"centurion_tech", &"cataphract_tech", &"helepolis_tech", &"heavy_catapult_tech",
]
## Units worth training, best first.
const ARMY: Array[StringName] = [
	&"war_elephant", &"hoplite", &"cavalry", &"stone_thrower", &"horse_archer", &"short_swordsman", &"chariot_archer",
	&"chariot", &"improved_bowman", &"ballista", &"priest", &"scout", &"bowman", &"clubman",
]

var player: int = 0
var difficulty: int = 1
var home: Vector2 = Vector2.ZERO
var wave: int = 0
var is_attacking: bool = false
var is_in_danger: bool = false
## Villagers at the last count.
var villager_count: int = 0
var next_attack_tick: int = 0
var next_scold_tick: int = 0
## Counts trained units so that the army becomes a mix.
var trained: int = 0

## Never attacks, only defends itself. Used by scenarios.
var is_peaceful: bool = false
## No enemy can be reached on foot.
var is_cut_off: bool = false
## Water beside the chosen place for the dock; 0 while none is known.
var sea_region: int = 0
var dock_cell: Vector2i = Vector2i.ZERO
var has_shore: bool = true
var next_sea_check_tick: int = 0
var landing: int = SimAiNavy.Landing.NONE
var landing_tick: int = 0


func setup(world: SimWorld, new_player: int, new_difficulty: int, start: Vector2) -> void:
	player = new_player
	difficulty = new_difficulty
	home = start
	next_attack_tick = _skill()["patience"] * SimWorld.TICKS_PER_SECOND
	var owner: SimPlayer = world.players[player]
	for type: int in GameData.RESOURCE_COUNT:
		owner.stock[type] = roundi(owner.stock[type] * _skill()["stock"])


## Soldiers that an attack should have.
func army_wanted() -> int:
	return _skill()["army"] + wave * _skill()["growth"]


## Open water beside the dock.
func sea_cell(world: SimWorld) -> Vector2i:
	return world.map.nearest_walkable(dock_cell, 0, GameData.Layer.WATER)


func _skill() -> Dictionary:
	return SKILL[difficulty]


func update(world: SimWorld) -> void:
	var owner: SimPlayer = world.players[player]
	if (world.tick_count + player * 7) % (THINK_TICKS * _skill()["pause"]) != 0 or owner.is_defeated:
		return
	var state: Dictionary = _survey(world)
	var intruder: SimUnit = _find_intruder(world)
	is_in_danger = intruder != null
	villager_count = state["villagers"].size()
	_train_villagers(world, owner, state)
	_build(world, owner, state)
	_assign_villagers(world, owner, state)
	_research(world, owner, state)
	_train_army(world, owner, state)
	_command_army(world, owner, state, intruder)
	SimAiNavy.update(world, self, owner, state)


## Everything this player owns, sorted once per decision.
func _survey(world: SimWorld) -> Dictionary:
	var villagers: Array[SimUnit] = []
	var army: Array[SimUnit] = []
	var ships: Array[SimUnit] = []
	for unit: SimUnit in world.units.values():
		if unit.player != player:
			continue
		if unit.kind == GameData.VILLAGER:
			villagers.append(unit)
		elif unit.layer == GameData.Layer.LAND and unit.kind != GameData.ARTIFACT:
			army.append(unit)
		elif unit.layer == GameData.Layer.WATER:
			ships.append(unit)
	var buildings: Dictionary[StringName, Array] = {}
	var sites: Array[SimBuilding] = []
	var queued: int = 0
	for building: SimBuilding in world.buildings.values():
		if building.player != player:
			continue
		if not buildings.has(building.kind):
			buildings[building.kind] = []
		buildings[building.kind].append(building)
		if not building.is_complete:
			sites.append(building)
		queued += building.queue.size()
	if buildings.has(GameData.TOWN_CENTER):
		home = (buildings[GameData.TOWN_CENTER][0] as SimBuilding).center()
	return {"villagers": villagers, "army": army, "ships": ships, "buildings": buildings, "sites": sites, "queued": queued}


func _issue(world: SimWorld, type: StringName, data: Dictionary) -> void:
	data["type"] = type
	data["player"] = player
	world.issue(data)


func _count(state: Dictionary, kind: StringName) -> int:
	return state["buildings"].get(kind, []).size()


## Finished building of a kind with the shortest queue, or null.
func _idle_building(state: Dictionary, kind: StringName, max_queue: int = 0) -> SimBuilding:
	for building: SimBuilding in state["buildings"].get(kind, []):
		if building.is_complete and building.queue.size() <= max_queue:
			return building
	return null


## True when the price can be paid without touching what the next age needs.
func _can_spend(world: SimWorld, owner: SimPlayer, cost: Array) -> bool:
	if not owner.can_afford(cost):
		return false
	if villager_count < 5 and cost[GameData.Res.FOOD] > 0 and owner.stock[GameData.Res.FOOD] - cost[GameData.Res.FOOD] < 100:
		return false
	if is_in_danger or owner.age >= GameData.Age.IRON or not world.is_tech_available(AGE_TECHS[owner.age], player):
		return true
	var saved: Array = GameData.TECHS[AGE_TECHS[owner.age]]["cost"]
	for type: int in GameData.RESOURCE_COUNT:
		if cost[type] > 0 and owner.stock[type] - cost[type] < saved[type]:
			return false
	return true


# --- economy ----------------------------------------------------------------

func _train_villagers(world: SimWorld, owner: SimPlayer, state: Dictionary) -> void:
	if state["villagers"].size() >= _skill()["villagers"][owner.age]:
		return
	var center: SimBuilding = _idle_building(state, GameData.TOWN_CENTER)
	if center != null and owner.can_afford(owner.stats(GameData.VILLAGER)["cost"]):
		_issue(world, &"train", {"building": center.id, "kind": GameData.VILLAGER})


func _build(world: SimWorld, owner: SimPlayer, state: Dictionary) -> void:
	var sites: Array[SimBuilding] = state["sites"]
	for site: SimBuilding in sites:
		_send_builders(world, state, site)
	if sites.size() >= 2 or state["villagers"].is_empty():
		return
	if _count(state, GameData.TOWN_CENTER) == 0:
		_place(world, owner, state, GameData.TOWN_CENTER, home, true)
		return
	var room: int = owner.population_limit() - owner.population - state["queued"]
	var is_building_house: bool = sites.any(func(site: SimBuilding) -> bool: return site.kind == GameData.HOUSE)
	if room < 3 and owner.housing < GameData.POPULATION_CAP and not is_building_house:
		_place(world, owner, state, GameData.HOUSE, home, true)
		return
	if _build_drop_site(world, owner, state):
		return
	if state["villagers"].size() < 8:
		return
	var needs_field: bool = world.is_building_available(GameData.FARM, player) and _count(state, GameData.FARM) < _wanted_farms(world, owner, state)
	if needs_field and owner.stock[GameData.Res.FOOD] < 150:
		# Hunger comes before every new workshop.
		_place(world, owner, state, GameData.FARM, home, true)
		return
	for age: int in owner.age + 1:
		for kind: StringName in BUILD_ORDER[age]:
			if _count(state, kind) == 0 and world.is_building_available(kind, player):
				_place(world, owner, state, kind, home, true)
				return
	if needs_field:
		_place(world, owner, state, GameData.FARM, home, false)
		return
	if owner.age >= GameData.Age.BRONZE and _count(state, &"barracks") < 2:
		_place(world, owner, state, &"barracks", home, false)
	elif owner.age == GameData.Age.IRON and difficulty >= MatchSettings.Difficulty.MEDIUM and _count(state, GameData.WONDER) == 0 \
			and world.settings.victory == MatchSettings.Victory.STANDARD and state["army"].size() >= 12:
		_place(world, owner, state, GameData.WONDER, home, false)
	elif world.is_building_available(&"watch_tower", player) and _count_towers(state) < owner.age:
		_place(world, owner, state, &"watch_tower", home, false)


func _count_towers(state: Dictionary) -> int:
	return _count(state, &"watch_tower") + _count(state, &"sentry_tower") + _count(state, &"guard_tower")


func _wanted_farms(world: SimWorld, owner: SimPlayer, state: Dictionary) -> int:
	if _nearest_source(world, GameData.BERRIES, home, 16.0) != null:
		return 2
	# Spare wood goes into fields, because food runs short first.
	var is_wood_plentiful: bool = owner.stock[GameData.Res.WOOD] > 400
	return mini(4 + owner.age * 2 + (4 if is_wood_plentiful else 0), state["villagers"].size() / (2 if is_wood_plentiful else 3))


## Wood, gold, stone and berries far from any drop site get their own one.
func _build_drop_site(world: SimWorld, owner: SimPlayer, state: Dictionary) -> bool:
	for kind: StringName in [GameData.BERRIES, GameData.TREE, GameData.GOLD_MINE]:
		if kind == GameData.GOLD_MINE and owner.age < GameData.Age.TOOL:
			continue
		var source: SimResource = _nearest_source(world, kind, home, 22.0 if kind == GameData.BERRIES else 40.0)
		if source == null:
			continue
		var spot: Vector2 = Vector2(source.cell) + Vector2(0.5, 0.5)
		var building_kind: StringName = GameData.GRANARY if kind == GameData.BERRIES else GameData.STORAGE_PIT
		if _count(state, building_kind) >= (2 if kind == GameData.BERRIES else 5) or _drop_distance(state, kind, spot) <= DROP_DISTANCE:
			continue
		if owner.can_afford(GameData.BUILDINGS[building_kind]["cost"]):
			return _place(world, owner, state, building_kind, spot, true)
		return state["villagers"].size() >= 6
	return false


func _drop_distance(state: Dictionary, kind: StringName, spot: Vector2) -> float:
	var best: float = INF
	for buildings: Array in state["buildings"].values():
		for building: SimBuilding in buildings:
			if kind in GameData.BUILDINGS[building.kind].get("accepts", []):
				best = minf(best, building.center().distance_to(spot))
	return best


## Looks for free ground around a point and leaves gaps between buildings.
func _place(world: SimWorld, owner: SimPlayer, state: Dictionary, kind: StringName, near: Vector2, is_urgent: bool) -> bool:
	if not world.is_building_available(kind, player):
		return false
	var current: StringName = owner.current_kind(kind)
	var cost: Array = owner.stats(current)["cost"]
	if not (owner.can_afford(cost) if is_urgent else _can_spend(world, owner, cost)):
		return false
	var size: int = SimWorld.building_rect(kind, Vector2i.ZERO).size.x
	var middle: Vector2i = Vector2i(near.floor()) - Vector2i.ONE * (size / 2)
	var region: int = world.map.region_at(world.map.nearest_walkable(Vector2i(near.floor())))
	for radius: int in range(1 if near != home else 3, 18):
		var cells: Array[Vector2i] = SimMap.ring(Rect2i(middle, Vector2i.ONE), radius)
		var offset: int = world.rng.randi_range(0, cells.size() - 1)
		for index: int in cells.size():
			var cell: Vector2i = cells[(index + offset) % cells.size()]
			var rect: Rect2i = SimWorld.building_rect(kind, cell)
			if world.can_place(kind, cell) and world.map.region_at(cell) == region and _has_gap(world, rect):
				var builders: Array[int] = _pick_builders(state, rect.get_center(), 5 if kind == GameData.WONDER else 2)
				if builders.is_empty():
					return false
				_issue(world, &"build", {"units": builders, "kind": kind, "cells": [cell]})
				return true
	return false


func _has_gap(world: SimWorld, rect: Rect2i) -> bool:
	for cell: Vector2i in SimMap.ring(rect, 1):
		var id: int = world.map.occupant_at(cell)
		if id != 0 and (world.buildings.has(id) or world.resources.has(id) and world.resources[id].kind != GameData.TREE):
			return false
	return true


func _pick_builders(state: Dictionary, spot: Vector2, count: int) -> Array[int]:
	var candidates: Array[SimUnit] = state["villagers"].filter(func(unit: SimUnit) -> bool: return unit.order != SimUnit.Order.BUILD)
	candidates.sort_custom(func(a: SimUnit, b: SimUnit) -> bool:
		var first: float = a.position.distance_squared_to(spot)
		var second: float = b.position.distance_squared_to(spot)
		return first < second if first != second else a.id < b.id
	)
	var result: Array[int] = []
	for unit: SimUnit in candidates.slice(0, count):
		result.append(unit.id)
	return result


func _send_builders(world: SimWorld, state: Dictionary, site: SimBuilding) -> void:
	for unit: SimUnit in state["villagers"]:
		if unit.order == SimUnit.Order.BUILD and unit.target_id == site.id:
			return
	var builders: Array[int] = _pick_builders(state, site.center(), 2)
	if not builders.is_empty():
		_issue(world, &"interact", {"units": builders, "target": site.id})


## Share of the villagers per resource type: food, wood, stone, gold.
func _demand(owner: SimPlayer) -> Array[float]:
	var shares: Array[float] = [0.6, 0.4, 0.0, 0.0]
	match owner.age:
		GameData.Age.TOOL:
			shares = [0.62, 0.3, 0.0, 0.08]
		GameData.Age.BRONZE:
			shares = [0.42, 0.25, 0.05, 0.28]
		GameData.Age.IRON:
			shares = [0.38, 0.22, 0.1, 0.3]
	if owner.age < GameData.Age.BRONZE and owner.stock[GameData.Res.WOOD] > 150:
		shares = [0.85, 0.15, 0.0, 0.0]
	if is_cut_off:
		# Ships are made of wood.
		shares[GameData.Res.WOOD] += 0.15
	for type: int in GameData.RESOURCE_COUNT:
		# Plenty of something means that others are needed more.
		if owner.stock[type] > 1200:
			shares[type] *= 0.25
	return shares


func _assign_villagers(world: SimWorld, owner: SimPlayer, state: Dictionary) -> void:
	var working: Array[int] = [0, 0, 0, 0]
	var idle: Array[SimUnit] = []
	for unit: SimUnit in state["villagers"]:
		if unit.is_idle():
			idle.append(unit)
		elif unit.order == SimUnit.Order.GATHER:
			working[_type_of(unit.gather_kind)] += 1
	var shares: Array[float] = _demand(owner)
	var total: float = shares[0] + shares[1] + shares[2] + shares[3]
	var count: int = state["villagers"].size()
	if idle.is_empty() and world.tick_count >= next_scold_tick:
		# Now and then somebody changes from a crowded trade to a missing one.
		next_scold_tick = world.tick_count + 15 * SimWorld.TICKS_PER_SECOND
		for type: int in GameData.RESOURCE_COUNT:
			if working[type] > ceili(shares[type] / total * count) + 1:
				for unit: SimUnit in state["villagers"]:
					if unit.order == SimUnit.Order.GATHER and _type_of(unit.gather_kind) == type and unit.carry_amount == 0:
						idle.append(unit)
						working[type] -= 1
						break
				break
	for unit: SimUnit in idle:
		var types: Array[int] = [0, 1, 2, 3]
		types.sort_custom(func(a: int, b: int) -> bool:
			var first: float = shares[a] / total * count - working[a]
			var second: float = shares[b] / total * count - working[b]
			return first > second if first != second else a < b
		)
		for type: int in types:
			var target: SimEntity = _source_for(world, state, unit, type) if shares[type] > 0.0 else null
			if target != null:
				_issue(world, &"interact", {"units": [unit.id], "target": target.id})
				working[type] += 1
				break


func _type_of(gather_kind: StringName) -> int:
	return GameData.Res.FOOD if gather_kind == GameData.FARM else GameData.RESOURCES[gather_kind]["type"]


func _source_for(world: SimWorld, state: Dictionary, unit: SimUnit, type: int) -> SimEntity:
	match type:
		GameData.Res.WOOD:
			return _source_near_drop_site(world, state, GameData.TREE)
		GameData.Res.STONE:
			return _source_near_drop_site(world, state, GameData.STONE_MINE)
		GameData.Res.GOLD:
			return _source_near_drop_site(world, state, GameData.GOLD_MINE)
	for farm: SimBuilding in state["buildings"].get(GameData.FARM, []):
		if farm.is_complete and farm.farmer_id == 0:
			farm.farmer_id = unit.id
			return farm
	var berries: SimResource = _nearest_source(world, GameData.BERRIES, home, 22.0)
	if berries != null:
		return berries
	for animal: SimUnit in world.units.values():
		if animal.kind == &"gazelle" and animal.position.distance_to(home) < 20.0:
			return animal
	return null


## The closest source to any building that takes it.
func _source_near_drop_site(world: SimWorld, state: Dictionary, kind: StringName) -> SimResource:
	var best: SimResource = null
	var best_distance: float = INF
	for buildings: Array in state["buildings"].values():
		for building: SimBuilding in buildings:
			if building.is_complete and kind in GameData.BUILDINGS[building.kind].get("accepts", []):
				var source: SimResource = _nearest_source(world, kind, building.center(), 40.0)
				if source != null and building.center().distance_to(source.cell) < best_distance:
					best = source
					best_distance = building.center().distance_to(source.cell)
	return best


func _nearest_source(world: SimWorld, kind: StringName, spot: Vector2, reach: float) -> SimResource:
	var best: SimResource = null
	var best_distance: float = reach
	for resource: SimResource in world.resources.values():
		if resource.kind != kind:
			continue
		var distance: float = spot.distance_to(resource.cell)
		if distance < best_distance and _is_open(world, resource.cell):
			best = resource
			best_distance = distance
	return best


func _is_open(world: SimWorld, cell: Vector2i) -> bool:
	var region: int = world.map.region_at(world.map.nearest_walkable(Vector2i(home.floor())))
	for offset: Vector2i in SimMap.NEIGHBOURS:
		if world.map.region_at(cell + offset) == region:
			return true
	return false


# --- research ---------------------------------------------------------------

func _research(world: SimWorld, owner: SimPlayer, state: Dictionary) -> void:
	if owner.age < GameData.Age.IRON:
		var next_age: StringName = AGE_TECHS[owner.age]
		var center: SimBuilding = _idle_building(state, GameData.TOWN_CENTER, 1)
		var is_strong_enough: bool = state["villagers"].size() >= _skill()["villagers"][owner.age] * 0.7
		if center != null and is_strong_enough and world.is_tech_available(next_age, player) and owner.can_afford(GameData.TECHS[next_age]["cost"]):
			_issue(world, &"research", {"building": center.id, "tech": next_age})
			return
	# Weak players learn less.
	var limit: int = [6, 14, 30, 99, 99][difficulty]
	for index: int in mini(limit, RESEARCH.size()):
		var tech: StringName = RESEARCH[index]
		if not world.is_tech_available(tech, player) or not _can_spend(world, owner, GameData.TECHS[tech]["cost"]):
			continue
		var place: SimBuilding = _idle_building(state, GameData.TECHS[tech]["at"])
		if place != null:
			_issue(world, &"research", {"building": place.id, "tech": tech})
			return


# --- army -------------------------------------------------------------------

func _train_army(world: SimWorld, owner: SimPlayer, state: Dictionary) -> void:
	if owner.population + state["queued"] >= owner.population_limit():
		return
	if state["villagers"].size() < _skill()["villagers"][0] * 0.7:
		return
	if owner.age == GameData.Age.STONE and not is_in_danger:
		return
	for shift: int in ARMY.size():
		# Every third unit starts further down the list, so the army is a mix.
		var kind: StringName = ARMY[(shift + (trained % 3) * 3) % ARMY.size()]
		if not world.is_unit_available(kind, player):
			continue
		if kind == GameData.PRIEST and state["army"].filter(func(unit: SimUnit) -> bool: return unit.kind == GameData.PRIEST).size() >= 2:
			continue
		if not _can_spend(world, owner, owner.stats(owner.current_kind(kind))["cost"]):
			continue
		for place: StringName in state["buildings"]:
			var building: SimBuilding = _idle_building(state, place, 1)
			if building != null and kind in owner.stats(place)["trains"]:
				_issue(world, &"train", {"building": building.id, "kind": kind})
				trained += 1
				return


func _command_army(world: SimWorld, owner: SimPlayer, state: Dictionary, intruder: SimUnit) -> void:
	var army: Array[SimUnit] = state["army"]
	if is_cut_off:
		army = _command_landed(world, army)
	if intruder != null:
		var guards: Array[int] = []
		for unit: SimUnit in army:
			if unit.order != SimUnit.Order.ATTACK and unit.order != SimUnit.Order.CONVERT and unit.position.distance_to(home) < 30.0:
				guards.append(unit.id)
		if not guards.is_empty():
			_issue(world, &"interact", {"units": guards, "target": intruder.id})
			return
	# Without people and food there is no point in waiting any longer.
	var is_desperate: bool = state["villagers"].size() < 2 and owner.stock[GameData.Res.FOOD] < 50
	if is_attacking and army.size() < 3:
		is_attacking = false
	if is_cut_off or is_peaceful:
		is_attacking = false
	elif is_desperate and not army.is_empty():
		is_attacking = true
	elif not is_attacking and army.size() >= army_wanted() and world.tick_count >= next_attack_tick:
		is_attacking = true
		wave += 1
		next_attack_tick = world.tick_count + _skill()["patience"] / 3 * SimWorld.TICKS_PER_SECOND
	var resting: Array[int] = []
	var center: Vector2 = Vector2.ZERO
	for unit: SimUnit in army:
		if unit.is_idle():
			resting.append(unit.id)
			center += unit.position
	if resting.is_empty():
		return
	if is_attacking:
		var target: SimEntity = _find_target(world, center / resting.size(), world.map.region_at(world.units[resting[0]].cell()))
		if target != null:
			_issue(world, &"interact", {"units": resting, "target": target.id})
	else:
		# Gather in front of the village.
		var rally: Vector2 = home + (Vector2.ONE * world.map.size * 0.5 - home).normalized() * 7.0
		var late: Array[int] = resting.filter(func(id: int) -> bool: return world.units[id].position.distance_to(rally) > 6.0)
		if not late.is_empty():
			_issue(world, &"move", {"units": late, "position": rally})


## Soldiers on foreign islands attack on their own. Returns those at home.
func _command_landed(world: SimWorld, army: Array[SimUnit]) -> Array[SimUnit]:
	var region: int = SimAiNavy.ground_region(world, home)
	var at_home: Array[SimUnit] = []
	for unit: SimUnit in army:
		var here: int = world.map.region_at(unit.cell())
		if here == region or here == 0:
			at_home.append(unit)
		elif unit.is_idle():
			var target: SimEntity = _find_target(world, unit.position, here)
			if target != null:
				_issue(world, &"interact", {"units": [unit.id], "target": target.id})
	return at_home


## Enemy fighters close to one of our buildings.
func _find_intruder(world: SimWorld) -> SimUnit:
	for unit: SimUnit in world.units.values():
		if unit.player < 0 or not world.is_hostile(player, unit.player) or unit.kind == GameData.ARTIFACT or unit.layer != GameData.Layer.LAND:
			continue
		if unit.position.distance_to(home) < 14.0:
			return unit
	return null


## Wonders come first, then whatever is closest to the army. A region limits
## the search to one piece of land.
func _find_target(world: SimWorld, from: Vector2, region: int) -> SimEntity:
	var best: SimEntity = null
	var best_score: float = INF
	for building: SimBuilding in world.buildings.values():
		if building.player < 0 or not world.is_hostile(player, building.player) or world.has_tag(building, &"wall"):
			continue
		var score: float = building.center().distance_to(from) - (1000.0 if building.kind == GameData.WONDER else 0.0)
		if score < best_score and (region == 0 or SimAiNavy.ground_region(world, building.center()) == region):
			best = building
			best_score = score
	if best != null:
		return best
	for unit: SimUnit in world.units.values():
		if unit.player >= 0 and world.is_hostile(player, unit.player) and unit.layer == GameData.Layer.LAND and unit.kind != GameData.ARTIFACT and (region == 0 or world.map.region_at(unit.cell()) == region):
			return unit
	return null
