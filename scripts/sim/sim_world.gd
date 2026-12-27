class_name SimWorld
extends RefCounted

## The complete game simulation. It knows nothing about nodes or rendering.
##
## The world advances in fixed ticks and changes only through queued commands,
## so the same seed and the same commands always give the same game. Replays and
## lockstep multiplayer rely on that: never use frame time, global randomness or
## trigonometry in here.
##
## Fighting and priests live in SimCombat, animals in SimAnimals.

signal entity_added(entity: SimEntity)
signal entity_removed(entity: SimEntity)
signal entity_died(entity: SimEntity)
## Kind or owner changed.
signal entity_changed(entity: SimEntity)
signal building_completed(building: SimBuilding)
signal tech_completed(player: int, tech: StringName)
signal player_defeated(player: int)
signal countdown_started(reason: StringName, team: int)
signal match_finished(team: int, reason: StringName)
## A goal of a scenario was reached or lost again.
signal goal_changed(index: int)
## Something audible: gather, strike, shot, impact or chant, and what caused it.
signal sounded(event: StringName, source: StringName, position: Vector2)
signal notice(player: int, key: StringName)

const NOBODY: int = 99
const TICKS_PER_SECOND: int = 20
const TICK: float = 1.0 / TICKS_PER_SECOND
## Command that hands a player over to the computer.
const ABANDON: StringName = &"abandon"
const HURRY: float = 100.0
const PATHS_PER_TICK: int = 8
const SEARCH_RADIUS: int = 12
const UNIT_SPACING: float = 0.45
const SHIP_SPACING: float = 0.9
const MAX_RETRIES: int = 4
const BOARDING_REACH: float = 1.8

var map: SimMap
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var players: Array[SimPlayer] = []
## Owner of the animals; never learns anything.
var nature: SimPlayer = SimPlayer.new()
var units: Dictionary[int, SimUnit] = {}
var buildings: Dictionary[int, SimBuilding] = {}
var resources: Dictionary[int, SimResource] = {}
var projectiles: Array[SimProjectile] = []
var ais: Array[SimAi] = []
var tick_count: int = 0
var settings: MatchSettings = MatchSettings.new()
## Team that has won, NOBODY for a draw, -1 while the match is running.
var winner_team: int = -1
var victory_reason: StringName = &""
## Seconds left and team for each kind of victory that is counting down.
var countdowns: Dictionary[StringName, int] = {}
var countdown_teams: Dictionary[StringName, int] = {}

var _next_id: int = 1
## Goals of a scenario; empty for a normal match. See SimGoals.
var goals: Array[Dictionary] = []
var _commands: Array[Dictionary] = []
var _path_queue: Array[int] = []
var _slot_usage: Dictionary[Vector2i, int] = {}


func _init(map_size: int, player_count: int = 1) -> void:
	map = SimMap.new(map_size)
	rng.seed = 1
	for index: int in player_count:
		var player: SimPlayer = SimPlayer.new()
		player.team = index
		players.append(player)


# --- entities ---------------------------------------------------------------

func get_entity(id: int) -> SimEntity:
	if units.has(id):
		return units[id]
	if buildings.has(id):
		return buildings[id]
	return resources.get(id)


func is_hostile(first: int, second: int) -> bool:
	if first < 0 or second < 0:
		return first != second
	return players[first].team != players[second].team


## All artifacts and ruins.
func relics() -> Array[SimEntity]:
	var result: Array[SimEntity] = []
	for unit: SimUnit in units.values():
		if unit.kind == GameData.ARTIFACT:
			result.append(unit)
	for building: SimBuilding in buildings.values():
		if building.kind == GameData.RUINS:
			result.append(building)
	return result


func finish(team: int, reason: StringName) -> void:
	winner_team = team
	victory_reason = reason
	match_finished.emit(team, reason)


func owner_of(entity: SimEntity) -> SimPlayer:
	return players[entity.player] if entity.player >= 0 else nature


## Current stats of a unit or building, including its owner's technologies.
func stats_of(entity: SimEntity) -> Dictionary:
	return owner_of(entity).stats(entity.kind)


func has_tag(entity: SimEntity, tag: StringName) -> bool:
	return not entity is SimResource and tag in stats_of(entity)["tags"]


func add_unit(kind: StringName, player: int, position: Vector2) -> SimUnit:
	var unit: SimUnit = SimUnit.new()
	unit.player = player
	_register(unit, kind, stats_or_nature(player, kind)["hp"])
	unit.layer = stats_of(unit)["layer"]
	unit.position = position
	unit.previous_position = position
	units[unit.id] = unit
	owner_of(unit).population += _population_of(unit)
	entity_added.emit(unit)
	return unit


## Room a unit and its passengers need; artifacts need none.
func _population_of(unit: SimUnit) -> int:
	return 0 if unit.kind == GameData.ARTIFACT else 1 + unit.cargo.size()


func stats_or_nature(player: int, kind: StringName) -> Dictionary:
	return (players[player] if player >= 0 else nature).stats(kind)


func add_building(kind: StringName, player: int, cell: Vector2i, is_complete: bool) -> SimBuilding:
	var building: SimBuilding = SimBuilding.new()
	building.player = player
	_register(building, kind, stats_or_nature(player, kind)["hp"])
	building.rect = building_rect(kind, cell)
	building.hp = building.max_hp if is_complete else 1.0
	buildings[building.id] = building
	map.occupy(building.rect, building.id, kind == GameData.FARM)
	entity_added.emit(building)
	if is_complete:
		_complete(building)
	return building


func add_resource(kind: StringName, cell: Vector2i) -> SimResource:
	var resource: SimResource = SimResource.new()
	_register(resource, kind, 1)
	resource.cell = cell
	resource.amount = GameData.RESOURCES[kind]["amount"]
	resources[resource.id] = resource
	map.occupy(Rect2i(cell, Vector2i.ONE), resource.id, kind == GameData.CARCASS)
	entity_added.emit(resource)
	return resource


func _register(entity: SimEntity, kind: StringName, hp: int) -> void:
	entity.id = _next_id
	_next_id += 1
	entity.kind = kind
	entity.hp = hp
	entity.max_hp = hp


func remove_entity(id: int) -> void:
	var entity: SimEntity = get_entity(id)
	if entity is SimUnit:
		var unit: SimUnit = entity as SimUnit
		_reset_order(unit)
		units.erase(id)
		owner_of(unit).population -= _population_of(unit)
	elif entity is SimBuilding:
		var building: SimBuilding = entity as SimBuilding
		buildings.erase(id)
		map.occupy(building.rect, 0)
		var owner: SimPlayer = owner_of(building)
		if building.is_complete:
			owner.housing -= owner.stats(building.kind)["population"]
		while not building.queue.is_empty():
			_cancel_last(building)
	elif entity is SimResource:
		resources.erase(id)
		map.occupy(Rect2i((entity as SimResource).cell, Vector2i.ONE), 0)
	else:
		return
	entity_removed.emit(entity)


## Removes a unit or building that lost its last hit point.
func kill(entity: SimEntity) -> void:
	entity_died.emit(entity)
	remove_entity(entity.id)
	if entity is SimUnit and has_tag(entity, &"animal"):
		_leave_carcass(entity as SimUnit)


func _leave_carcass(animal: SimUnit) -> void:
	var cell: Vector2i = SimUnit.NO_CELL
	for radius: int in 4:
		for candidate: Vector2i in SimMap.ring(Rect2i(animal.cell(), Vector2i.ONE), radius):
			if map.in_bounds(candidate) and map.is_free(Rect2i(candidate, Vector2i.ONE)):
				cell = candidate
				break
		if cell != SimUnit.NO_CELL:
			break
	if cell == SimUnit.NO_CELL:
		return
	var carcass: SimResource = add_resource(GameData.CARCASS, cell)
	carcass.animal = animal.kind
	carcass.amount = GameData.UNITS[animal.kind]["food"]
	carcass.decay = GameData.UNITS[animal.kind]["decay"]
	entity_changed.emit(carcass)
	for unit: SimUnit in units.values():
		if unit.order == SimUnit.Order.GATHER and unit.target_id == animal.id:
			unit.last_source = cell
			_go_gather(unit, carcass.id)


# --- rules shared with the interface ----------------------------------------

static func building_rect(kind: StringName, cell: Vector2i) -> Rect2i:
	var size: int = GameData.BUILDINGS[kind].get("size", GameData.BUILDING_DEFAULTS["size"])
	return Rect2i(cell, Vector2i(size, size))


func can_place(kind: StringName, cell: Vector2i) -> bool:
	var rect: Rect2i = building_rect(kind, cell)
	if kind != GameData.DOCK:
		# Only walls follow the slopes.
		return map.is_free(rect) and (rect.size.x == 1 or map.is_flat(rect))
	# Docks stand in the water with one side at the shore.
	var touches_land: bool = false
	var touches_water: bool = false
	for neighbour: Vector2i in SimMap.ring(rect, 1):
		touches_land = touches_land or map.is_walkable(neighbour)
		touches_water = touches_water or map.is_walkable(neighbour, GameData.Layer.WATER)
	return touches_land and touches_water and map.is_free(rect, GameData.Layer.WATER)


## Nobody can build where they have never been.
func is_known_ground(player: int, kind: StringName, cell: Vector2i) -> bool:
	var vision: SimVision = players[player].vision
	return vision == null or (vision.is_explored(cell) and vision.is_explored(building_rect(kind, cell).end - Vector2i.ONE))


func is_building_available(kind: StringName, player: int) -> bool:
	var data: Dictionary = GameData.BUILDINGS[kind].merged(GameData.BUILDING_DEFAULTS)
	var owner: SimPlayer = players[player]
	if owner.missing.has(kind) or owner.age < data["age"] or (data["requires"] != &"" and not owner.techs.has(data["requires"])):
		return false
	if kind == GameData.TOWN_CENTER:
		return not has_building(kind, player, false) or has_building(&"government_center", player)
	return has_building(GameData.TOWN_CENTER, player) and (data["needs"] == &"" or has_building(data["needs"], player))


func is_unit_available(kind: StringName, player: int) -> bool:
	var data: Dictionary = GameData.UNITS[kind].merged(GameData.UNIT_DEFAULTS)
	var owner: SimPlayer = players[player]
	return not owner.missing.has(kind) and owner.age >= data["age"] and (data["requires"] == &"" or owner.techs.has(data["requires"]))


## True when a technology belongs to the current age and is not known yet, even
## if two buildings or another technology are still missing.
func is_tech_visible(tech: StringName, player: int) -> bool:
	var data: Dictionary = GameData.TECHS[tech]
	var owner: SimPlayer = players[player]
	if owner.missing.has(tech) or owner.techs.has(tech) or owner.researching.has(tech):
		return false
	if data["effects"].size() > 0 and data["effects"][0].has("advance"):
		return owner.age == data["age"]
	return owner.age >= data["age"] and (not data.has("needs") or owner.techs.has(data["needs"]))


func is_tech_available(tech: StringName, player: int) -> bool:
	if not is_tech_visible(tech, player):
		return false
	var data: Dictionary = GameData.TECHS[tech]
	if data["effects"].size() > 0 and data["effects"][0].has("advance"):
		return count_age_buildings(data["effects"][0]["advance"], player) >= 2
	return not data.has("also") or players[player].techs.has(data["also"])


## Different finished buildings that count towards advancing to an age.
func count_age_buildings(age: int, player: int) -> int:
	var count: int = 0
	for kind: StringName in GameData.AGE_BUILDINGS[age]:
		count += int(has_building(kind, player))
	return count


func has_building(kind: StringName, player: int, must_be_complete: bool = true) -> bool:
	for building: SimBuilding in buildings.values():
		if building.kind == kind and building.player == player and (building.is_complete or not must_be_complete):
			return true
	return false


func carry_limit(unit: SimUnit) -> int:
	var limit: int = stats_of(unit)["carry"]
	if unit.kind == GameData.VILLAGER and unit.carry_type >= 0:
		limit += owner_of(unit).gather_carry[unit.carry_type]
	return limit


# --- commands ---------------------------------------------------------------

## Queues a player command for the next tick. Commands contain plain data only.
func issue(command: Dictionary) -> void:
	_commands.append(command)


func _execute(command: Dictionary) -> void:
	var player: int = command["player"]
	match command["type"]:
		&"move":
			var group: Array[SimUnit] = _owned_units(command)
			for layer: int in 2:
				_command_move(group.filter(func(unit: SimUnit) -> bool: return unit.layer == layer), command["position"], layer)
		&"interact":
			for unit: SimUnit in _owned_units(command):
				_order_interact(unit, command["target"])
		&"build":
			_command_build(player, _owned_units(command), command["kind"], command["cells"])
		&"stop":
			for unit: SimUnit in _owned_units(command):
				stop(unit)
		&"hold":
			for unit: SimUnit in _owned_units(command):
				stop(unit)
				unit.is_holding = true
		&"goods":
			for unit: SimUnit in _owned_units(command):
				if command["resource"] in [GameData.Res.FOOD, GameData.Res.WOOD, GameData.Res.STONE]:
					unit.trade_type = command["resource"]
		&"tribute":
			SimTrade.pay_tribute(self, player, command["receiver"], command["resource"], command["amount"])
		&"train":
			_command_train(player, command["building"], command["kind"])
		&"research":
			_command_research(player, command["building"], command["tech"])
		&"cancel":
			var building: SimBuilding = buildings.get(command["building"])
			if building != null and building.player == player and not building.queue.is_empty():
				_cancel_last(building)
		SimCheats.COMMAND:
			SimCheats.apply(self, player, command["code"])
		ABANDON:
			_hand_over(player)
		&"delete":
			var entity: SimEntity = get_entity(command["target"])
			if entity != null and entity.player == player and not entity.kind in GameData.RELICS:
				kill(entity)


## Somebody has left a network match.
func _hand_over(index: int) -> void:
	var player: SimPlayer = players[index]
	if player.is_computer or player.is_defeated:
		return
	player.is_computer = true
	var home: Vector2 = Vector2.INF
	for building: SimBuilding in buildings.values():
		if building.player == index and (home == Vector2.INF or building.kind == GameData.TOWN_CENTER):
			home = building.center()
	for unit: SimUnit in units.values():
		if unit.player == index and home == Vector2.INF:
			home = unit.position
	if home == Vector2.INF:
		return
	var stock: Array[int] = player.stock.duplicate()
	var ai: SimAi = SimAi.new()
	ai.setup(self, index, settings.difficulty, home)
	# Taking over does not change what is in store.
	player.stock = stock
	ais.append(ai)


func _owned_units(command: Dictionary) -> Array[SimUnit]:
	var result: Array[SimUnit] = []
	for id: int in command["units"]:
		var unit: SimUnit = units.get(id)
		if unit != null and unit.player == command["player"]:
			unit.is_holding = unit.is_holding and command["type"] == &"goods"
			result.append(unit)
	return result


func _command_move(group: Array[SimUnit], target: Vector2, layer: int) -> void:
	if group.is_empty():
		return
	var center: Vector2i = Vector2i(target.floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (map.size - 1))
	if layer == GameData.Layer.WATER and map.is_walkable(center):
		# Transports sent ashore put their passengers on land.
		for ship: SimUnit in group:
			if not ship.cargo.is_empty():
				_reset_order(ship)
				ship.order = SimUnit.Order.UNLOAD
				walk_to(ship, target)
		group = group.filter(func(unit: SimUnit) -> bool: return unit.order != SimUnit.Order.UNLOAD)
		if group.is_empty():
			return
	var region: int = map.region_at(center, layer)
	if region == 0:
		center = map.nearest_walkable(center, map.region_at(group[0].cell(), layer), layer)
		if center.x < 0:
			return
		target = Vector2(center) + Vector2(0.5, 0.5)
		region = map.region_at(center, layer)
	var spacing: float = 0.6 if layer == GameData.Layer.LAND else 1.1
	var spots: Array[Vector2] = [target]
	var radius: int = 1
	while spots.size() < group.size() and radius < 40:
		for offset: Vector2i in SimMap.ring(Rect2i(0, 0, 1, 1), radius):
			var spot: Vector2 = target + Vector2(offset) * spacing
			if map.region_at(Vector2i(spot.floor()), layer) == region:
				spots.append(spot)
		radius += 1
	for index: int in group.size():
		var unit: SimUnit = group[index]
		_reset_order(unit)
		unit.order = SimUnit.Order.MOVE
		walk_to(unit, spots[mini(index, spots.size() - 1)])


## Whether a unit has something to do with a target. If not, it just walks there.
func can_interact(unit: SimUnit, target: SimEntity) -> bool:
	if target == null or target == unit:
		return false
	var is_villager: bool = unit.kind == GameData.VILLAGER
	if target is SimResource:
		return is_villager or (target.kind == GameData.FISH and has_tag(unit, &"fisher"))
	if target.kind in GameData.RELICS:
		return false
	if SimTrade.can_trade(self, unit, target):
		return true
	if target.player != unit.player and not is_hostile(unit.player, target.player):
		return unit.kind == GameData.PRIEST and target is SimUnit
	if target.player != unit.player:
		if unit.kind == GameData.PRIEST:
			return target.player != GameData.NATURE
		return is_villager or stats_of(unit)["attack"] > 0
	if target is SimUnit:
		var is_boarding: bool = stats_of(target)["capacity"] > 0 and unit.layer == GameData.Layer.LAND
		return is_boarding or (unit.kind == GameData.PRIEST and unit.layer == (target as SimUnit).layer)
	var building: SimBuilding = target as SimBuilding
	if unit.carry_amount > 0 and building.accepts(unit.carry_kind):
		return true
	return is_villager and (not building.is_complete or building.hp < building.max_hp or building.kind == GameData.FARM)


## Right click on something: the unit does whatever fits its kind and the target.
func _order_interact(unit: SimUnit, target_id: int) -> void:
	var target: SimEntity = get_entity(target_id)
	if target == null or target == unit:
		return
	if not can_interact(unit, target):
		return
	if target is SimResource:
		_order_gather(unit, target)
	elif SimTrade.can_trade(self, unit, target):
		SimTrade.order(self, unit, target)
	elif not is_hostile(unit.player, target.player):
		_order_help(unit, target)
	elif unit.kind == GameData.PRIEST:
		SimCombat.order_convert(self, unit, target)
	elif unit.kind == GameData.VILLAGER and target.player == GameData.NATURE:
		_reset_order(unit)
		unit.order = SimUnit.Order.GATHER
		unit.gather_kind = GameData.CARCASS
		unit.target_id = target_id
		unit.last_source = (target as SimUnit).cell()
	elif stats_of(unit)["attack"] > 0:
		order_attack(unit, target_id)


func order_attack(unit: SimUnit, target_id: int) -> void:
	_reset_order(unit)
	unit.order = SimUnit.Order.ATTACK
	unit.target_id = target_id


func _order_gather(unit: SimUnit, target: SimEntity) -> void:
	var is_fisher: bool = has_tag(unit, &"fisher")
	if unit.kind != GameData.VILLAGER and not (is_fisher and target.kind == GameData.FISH):
		return
	_reset_order(unit)
	unit.order = SimUnit.Order.GATHER
	unit.gather_kind = target.kind
	unit.last_source = _target_rect(target).position
	_go_gather(unit, target.id)


func _order_help(unit: SimUnit, target: SimEntity) -> void:
	if target is SimUnit:
		if unit.kind == GameData.PRIEST and unit.layer == (target as SimUnit).layer:
			_reset_order(unit)
			unit.order = SimUnit.Order.HEAL
			unit.target_id = target.id
		elif stats_of(target)["capacity"] > 0 and unit.layer == GameData.Layer.LAND:
			_reset_order(unit)
			unit.order = SimUnit.Order.BOARD
			unit.target_id = target.id
		return
	var building: SimBuilding = target as SimBuilding
	if unit.carry_amount > 0 and building.accepts(unit.carry_kind):
		_reset_order(unit)
		unit.order = SimUnit.Order.DELIVER
		unit.target_id = building.id
		if _walk_to_target(unit, building.rect):
			unit.phase = SimUnit.Phase.RETURNING
		else:
			give_up(unit)
	elif unit.kind != GameData.VILLAGER:
		return
	elif not building.is_complete or building.hp < building.max_hp:
		_reset_order(unit)
		unit.order = SimUnit.Order.BUILD
		unit.target_id = building.id
		if not _walk_to_target(unit, building.rect):
			give_up(unit)
	elif building.kind == GameData.FARM:
		_order_gather(unit, building)


## Several cells are only used for walls, which are drawn as a line.
func _command_build(player: int, group: Array[SimUnit], kind: StringName, cells: Array) -> void:
	group = group.filter(func(unit: SimUnit) -> bool: return unit.kind == GameData.VILLAGER)
	if group.is_empty() or not is_building_available(kind, player):
		return
	var owner: SimPlayer = players[player]
	kind = owner.current_kind(kind)
	var cost: Array = owner.stats(kind)["cost"]
	var first: SimBuilding = null
	for cell: Vector2i in cells:
		if not can_place(kind, cell) or not is_known_ground(player, kind, cell):
			if cells.size() == 1:
				notice.emit(player, &"blocked")
			continue
		if not owner.can_afford(cost):
			notice.emit(player, &"too_expensive")
			break
		owner.pay(cost)
		var building: SimBuilding = add_building(kind, player, cell, false)
		if first == null:
			first = building
	if first != null:
		for unit: SimUnit in group:
			_order_help_build(unit, first)


func _order_help_build(unit: SimUnit, building: SimBuilding) -> void:
	_reset_order(unit)
	unit.order = SimUnit.Order.BUILD
	unit.target_id = building.id
	if not _walk_to_target(unit, building.rect):
		give_up(unit)


func _command_train(player: int, building_id: int, kind: StringName) -> void:
	var building: SimBuilding = buildings.get(building_id)
	if building == null or building.player != player or not building.is_complete:
		return
	if kind not in players[player].stats(building.kind)["trains"] or not is_unit_available(kind, player):
		return
	_enqueue(building, kind, players[player].stats(players[player].current_kind(kind))["cost"])


func _command_research(player: int, building_id: int, tech: StringName) -> void:
	var building: SimBuilding = buildings.get(building_id)
	if building == null or building.player != player or not building.is_complete:
		return
	if GameData.TECHS[tech]["at"] != building.kind or not is_tech_available(tech, player):
		return
	if _enqueue(building, tech, GameData.TECHS[tech]["cost"]):
		players[player].researching[tech] = true


func _enqueue(building: SimBuilding, item: StringName, cost: Array) -> bool:
	var owner: SimPlayer = owner_of(building)
	if not owner.can_afford(cost):
		notice.emit(building.player, &"too_expensive")
		return false
	owner.pay(cost)
	building.queue.append(item)
	return true


func _cancel_last(building: SimBuilding) -> void:
	var item: StringName = building.queue.pop_back()
	var owner: SimPlayer = owner_of(building)
	if GameData.TECHS.has(item):
		owner.researching.erase(item)
		owner.refund(GameData.TECHS[item]["cost"])
	else:
		owner.refund(owner.stats(owner.current_kind(item))["cost"])
	if building.queue.is_empty():
		building.train_progress = 0.0


# --- simulation -------------------------------------------------------------

func tick() -> void:
	tick_count += 1
	var commands: Array[Dictionary] = _commands
	_commands = []
	for command: Dictionary in commands:
		_execute(command)
	if winner_team < 0:
		for ai: SimAi in ais:
			ai.update(self)
	_process_paths()
	for unit: SimUnit in units.values():
		unit.previous_position = unit.position
	for unit: SimUnit in units.values():
		# Units may die or board a ship while others are being updated.
		if units.has(unit.id):
			_update_unit(unit)
	if tick_count % 2 == 0:
		_push_units_apart()
	SimCombat.update_projectiles(self)
	for building: SimBuilding in buildings.values():
		if buildings.has(building.id):
			_update_building(building)
	if tick_count % TICKS_PER_SECOND == 0:
		_rot_carcasses()
		SimVictory.update(self)
	update_vision()


func update_vision(is_first: bool = false) -> void:
	for index: int in players.size():
		var player: SimPlayer = players[index]
		if player.vision == null or (not is_first and (tick_count + index) % SimVision.UPDATE_TICKS != 0):
			continue
		var watchers: Array[int] = [index]
		if player.has_writing:
			for ally: int in players.size():
				if ally != index and players[ally].team == player.team:
					watchers.append(ally)
		player.vision.update(self, watchers)


func _process_paths() -> void:
	var budget: int = PATHS_PER_TICK
	var handled: int = 0
	while handled < _path_queue.size() and budget > 0:
		var unit: SimUnit = units.get(_path_queue[handled])
		handled += 1
		if unit == null or not unit.is_waiting_for_path:
			continue
		budget -= 1
		unit.is_waiting_for_path = false
		unit.path = map.find_path(unit.position, unit.destination, unit.layer)
		unit.path_index = 0
	_path_queue = _path_queue.slice(handled)


func _update_unit(unit: SimUnit) -> void:
	unit.cooldown = maxf(0.0, unit.cooldown - TICK)
	if unit.kind == GameData.PRIEST:
		unit.faith = minf(100.0, unit.faith + owner_of(unit).faith_rate * TICK)
	if unit.player == GameData.NATURE and unit.kind != GameData.ARTIFACT:
		SimAnimals.think(self, unit)
	match unit.order:
		SimUnit.Order.ATTACK:
			SimCombat.update_attack(self, unit)
			return
		SimUnit.Order.CONVERT, SimUnit.Order.HEAL:
			SimCombat.update_priest(self, unit)
			return
		SimUnit.Order.BOARD:
			_update_boarding(unit)
			return
		SimUnit.Order.GATHER:
			if units.has(unit.target_id):
				SimCombat.update_hunt(self, unit)
				return
	match unit.phase:
		SimUnit.Phase.IDLE:
			if unit.order == SimUnit.Order.GATHER:
				_find_next_source(unit)
			elif not map.is_walkable(unit.cell(), unit.layer):
				walk_to(unit, unit.position)
			elif unit.player != GameData.NATURE:
				SimCombat.look_for_enemies(self, unit)
		SimUnit.Phase.WALKING, SimUnit.Phase.RETURNING:
			if not unit.is_waiting_for_path and advance(unit):
				_on_arrived(unit)
		SimUnit.Phase.WORKING:
			_work(unit)


## Moves along the path and returns true once its end is reached.
func advance(unit: SimUnit) -> bool:
	var budget: float = stats_of(unit)["speed"] * TICK
	while unit.path_index < unit.path.size():
		var offset: Vector2 = unit.path[unit.path_index] - unit.position
		var distance: float = offset.length()
		if distance > 0.001:
			unit.facing = offset
		var next: Vector2 = unit.path[unit.path_index] if distance <= budget else unit.position + offset / distance * budget
		if not map.is_walkable(Vector2i(next.floor()), unit.layer) and map.is_walkable(unit.cell(), unit.layer):
			# Something was built across the path.
			walk_to(unit, unit.destination)
			return false
		unit.position = next
		if distance > budget:
			return false
		budget -= distance
		unit.path_index += 1
	return true


func _on_arrived(unit: SimUnit) -> void:
	match unit.order:
		SimUnit.Order.NONE, SimUnit.Order.MOVE:
			stop(unit)
		SimUnit.Order.UNLOAD:
			_unload(unit)
		SimUnit.Order.GATHER, SimUnit.Order.DELIVER, SimUnit.Order.BUILD, SimUnit.Order.TRADE:
			var target: SimEntity = get_entity(unit.target_id)
			if target == null:
				_target_lost(unit)
				return
			var rect: Rect2i = _target_rect(target)
			if not rect.grow(1).has_point(unit.cell()):
				unit.retries += 1
				var phase: SimUnit.Phase = unit.phase
				if unit.retries > MAX_RETRIES or not _walk_to_target(unit, rect):
					give_up(unit)
				else:
					unit.phase = phase
				return
			unit.retries = 0
			unit.facing = Vector2(rect.position) + Vector2(rect.size) * 0.5 - unit.position
			if unit.facing.length_squared() < 0.05:
				unit.facing = Vector2(1.0, 1.0)
			if unit.order == SimUnit.Order.TRADE:
				SimTrade.arrive(self, unit)
			elif unit.phase == SimUnit.Phase.RETURNING:
				_deposit(unit)
			else:
				unit.phase = SimUnit.Phase.WORKING


func _target_lost(unit: SimUnit) -> void:
	if unit.order == SimUnit.Order.BUILD:
		stop(unit)
	elif unit.phase == SimUnit.Phase.RETURNING:
		_return_cargo(unit)
	else:
		_find_next_source(unit)


func _work(unit: SimUnit) -> void:
	var target: SimEntity = get_entity(unit.target_id)
	if unit.order == SimUnit.Order.BUILD:
		_work_on_building(unit, target as SimBuilding)
		return
	var farm: SimBuilding = target as SimBuilding
	var source: SimResource = target as SimResource
	if source == null and farm == null:
		_target_lost(unit)
		return
	var type: int = GameData.Res.FOOD if farm != null else GameData.RESOURCES[source.kind]["type"]
	var rate: float = GameData.FARM_RATE if farm != null else GameData.RESOURCES[source.kind]["rate"]
	if target.kind == GameData.CARCASS:
		rate *= owner_of(unit).hunt_rate
	if unit.carry_kind != target.kind:
		if unit.carry_type != type:
			# As in the original, switching to another resource drops the old load.
			unit.carry_amount = 0
		unit.carry_type = type
		unit.carry_kind = target.kind
		unit.work_progress = 0.0
	if unit.carry_amount >= carry_limit(unit):
		_return_cargo(unit)
		return
	unit.work_progress += rate * owner_of(unit).gather_rate[type] * TICK
	if unit.work_progress < 1.0:
		return
	unit.work_progress -= 1.0
	unit.carry_amount += 1
	sounded.emit(&"gather", target.kind, unit.position)
	if farm != null:
		farm.food -= 1
		if farm.food <= 0:
			notice.emit(farm.player, &"farm_exhausted")
			remove_entity(farm.id)
	else:
		source.amount -= 1
		if source.amount <= 0:
			remove_entity(source.id)
	if unit.carry_amount >= carry_limit(unit):
		_return_cargo(unit)


func _work_on_building(unit: SimUnit, building: SimBuilding) -> void:
	if building != null and (not building.is_complete or building.hp < building.max_hp):
		building.builders += 1
		return
	if building != null and building.kind == GameData.FARM and building.farmer_id == 0:
		_order_gather(unit, building)
		return
	if building != null and has_tag(building, &"wall"):
		var next: SimBuilding = null
		for other: SimBuilding in buildings.values():
			if other.player == unit.player and not other.is_complete and has_tag(other, &"wall"):
				if next == null or other.center().distance_squared_to(unit.position) < next.center().distance_squared_to(unit.position):
					next = other
		if next != null:
			_order_help_build(unit, next)
			return
	stop(unit)


func _return_cargo(unit: SimUnit) -> void:
	_release_slot(unit)
	var candidates: Array[SimBuilding] = []
	for building: SimBuilding in buildings.values():
		if building.player == unit.player and building.accepts(unit.carry_kind):
			candidates.append(building)
	candidates.sort_custom(func(a: SimBuilding, b: SimBuilding) -> bool:
		var first: float = a.center().distance_squared_to(unit.position)
		var second: float = b.center().distance_squared_to(unit.position)
		return first < second if first != second else a.id < b.id
	)
	for building: SimBuilding in candidates:
		unit.target_id = building.id
		if _walk_to_target(unit, building.rect):
			unit.phase = SimUnit.Phase.RETURNING
			return
	notice.emit(unit.player, &"no_drop_site")
	stop(unit)


func _deposit(unit: SimUnit) -> void:
	owner_of(unit).stock[unit.carry_type] += unit.carry_amount
	owner_of(unit).gathered[unit.carry_type] += unit.carry_amount
	unit.carry_amount = 0
	if unit.order == SimUnit.Order.DELIVER:
		stop(unit)
		return
	var source: SimEntity = get_entity(map.occupant_at(unit.last_source))
	if source != null and source.kind == unit.gather_kind:
		_go_gather(unit, source.id)
	else:
		_find_next_source(unit)


func _go_gather(unit: SimUnit, source_id: int) -> void:
	var source: SimEntity = get_entity(source_id)
	if source is SimBuilding:
		var farm: SimBuilding = source as SimBuilding
		if farm.player == unit.player and farm.is_complete and farm.farmer_id in [0, unit.id]:
			_release_slot(unit)
			farm.farmer_id = unit.id
			unit.target_id = farm.id
			unit.last_source = farm.rect.position
			unit.phase = SimUnit.Phase.WALKING
			walk_to(unit, farm.center())
		else:
			_find_next_source(unit)
		return
	unit.target_id = source_id
	if _walk_to_target(unit, _target_rect(source)):
		unit.last_source = (source as SimResource).cell
	else:
		_find_next_source(unit)


## Continues with the closest reachable source of the same kind.
func _find_next_source(unit: SimUnit) -> void:
	_release_slot(unit)
	if unit.gather_kind == GameData.FARM:
		for building: SimBuilding in buildings.values():
			if building.kind == GameData.FARM and building.player == unit.player and building.is_complete and building.farmer_id == 0 and building.center().distance_to(unit.position) < SEARCH_RADIUS:
				_go_gather(unit, building.id)
				return
	else:
		for radius: int in range(0, SEARCH_RADIUS + 1):
			for cell: Vector2i in SimMap.ring(Rect2i(unit.last_source, Vector2i.ONE), radius):
				var id: int = map.occupant_at(cell)
				if id == 0 or not resources.has(id) or resources[id].kind != unit.gather_kind:
					continue
				unit.target_id = id
				if _walk_to_target(unit, _target_rect(resources[id])):
					unit.last_source = cell
					return
	if unit.gather_kind == GameData.CARCASS and unit.carry_amount == 0:
		var prey: SimUnit = SimAnimals.nearest_prey(self, unit)
		if prey != null:
			unit.target_id = prey.id
			unit.phase = SimUnit.Phase.WALKING
			return
	# Nothing left nearby: bring home what is already collected, then rest.
	if unit.carry_amount > 0:
		unit.order = SimUnit.Order.DELIVER if unit.gather_kind != GameData.CARCASS else SimUnit.Order.GATHER
		_return_cargo(unit)
	else:
		stop(unit)


func _rot_carcasses() -> void:
	for carcass: SimResource in resources.values():
		if carcass.kind != GameData.CARCASS:
			continue
		carcass.decay_progress += carcass.decay
		var lost: int = floori(carcass.decay_progress)
		carcass.decay_progress -= lost
		carcass.amount -= lost
		if carcass.amount <= 0:
			remove_entity(carcass.id)


# --- transport ships --------------------------------------------------------

func _update_boarding(unit: SimUnit) -> void:
	var ship: SimUnit = units.get(unit.target_id)
	if ship == null or ship.cargo.size() >= stats_of(ship)["capacity"]:
		stop(unit)
		return
	if ship.is_idle() and SimCombat.gap_to(ship, unit.position) > BOARDING_REACH and unit.retries == 0:
		# The ship meets its passengers at the shore.
		ship.order = SimUnit.Order.MOVE
		walk_to(ship, unit.position)
	elif not ship.is_idle():
		unit.retries = mini(unit.retries, 1)
	if SimCombat.approach(self, unit, ship, BOARDING_REACH):
		_reset_order(unit)
		units.erase(unit.id)
		ship.cargo.append(unit)
		entity_removed.emit(unit)


func _unload(ship: SimUnit) -> void:
	while not ship.cargo.is_empty():
		var exit: Vector2i = map.nearest_walkable(ship.cell(), 0, GameData.Layer.LAND, 3)
		if exit.x < 0:
			notice.emit(ship.player, &"no_landing")
			break
		var unit: SimUnit = ship.cargo.pop_back()
		unit.position = Vector2(exit) + Vector2(0.5, 0.5)
		unit.previous_position = unit.position
		units[unit.id] = unit
		entity_added.emit(unit)
	stop(ship)


# --- buildings --------------------------------------------------------------

func _update_building(building: SimBuilding) -> void:
	if building.builders > 0:
		_construct(building)
		building.builders = 0
	if not building.is_complete:
		return
	if building.farmer_id != 0:
		var farmer: SimUnit = units.get(building.farmer_id)
		if farmer == null or farmer.order != SimUnit.Order.GATHER or farmer.gather_kind != GameData.FARM or farmer.last_source != building.rect.position:
			building.farmer_id = 0
	SimCombat.update_tower(self, building)
	if not building.queue.is_empty():
		_update_queue(building)


func _construct(building: SimBuilding) -> void:
	var owner: SimPlayer = owner_of(building)
	# One villager needs the full time, every further one helps a third (approx.).
	var speed: float = (building.builders + 2) / 3.0 * owner.build_speed * (HURRY if owner.is_hurried else 1.0)
	var step: float = speed * TICK / owner.stats(building.kind)["build_time"]
	if building.is_complete:
		# Repairs cost half of the most important material (approx.).
		var cost: Array = owner.stats(building.kind)["cost"]
		var type: int = cost.find(cost.max())
		building.repair_debt += step * cost[type] * 0.5
		if building.repair_debt >= 1.0:
			if owner.stock[type] < 1:
				return
			owner.stock[type] -= 1
			building.repair_debt -= 1.0
		building.hp = minf(building.max_hp, building.hp + step * building.max_hp)
		return
	building.progress = minf(1.0, building.progress + step)
	building.hp = minf(building.max_hp, building.hp + step * building.max_hp)
	if building.progress >= 1.0:
		_complete(building)


func _complete(building: SimBuilding) -> void:
	var owner: SimPlayer = owner_of(building)
	building.is_complete = true
	building.progress = 1.0
	owner.housing += owner.stats(building.kind)["population"]
	if building.kind == GameData.FARM:
		building.food = owner.farm_food
	building_completed.emit(building)


## Seconds the first item in the queue takes.
func queue_time(building: SimBuilding) -> float:
	var item: StringName = building.queue[0]
	if GameData.TECHS.has(item):
		return GameData.TECHS[item]["time"]
	return owner_of(building).stats(item)["train_time"]


func _update_queue(building: SimBuilding) -> void:
	var item: StringName = building.queue[0]
	var needed: float = queue_time(building)
	building.train_progress = minf(needed, building.train_progress + TICK * (HURRY if owner_of(building).is_hurried else 1.0))
	if building.train_progress < needed:
		return
	var owner: SimPlayer = owner_of(building)
	if GameData.TECHS.has(item):
		building.queue.pop_front()
		building.train_progress = 0.0
		complete_tech(building.player, item)
		return
	if owner.population >= owner.population_limit():
		if tick_count % (TICKS_PER_SECOND * 8) == 0:
			notice.emit(building.player, &"need_houses")
		return
	var kind: StringName = owner.current_kind(item)
	var exit: Vector2i = _spawn_cell(building, owner.stats(kind)["layer"])
	if exit.x < 0:
		return
	building.queue.pop_front()
	building.train_progress = 0.0
	add_unit(kind, building.player, Vector2(exit) + Vector2(0.5, 0.5))


func _spawn_cell(building: SimBuilding, layer: int) -> Vector2i:
	for radius: int in range(1, 6):
		for offset: int in range(building.rect.size.x + radius, -1, -1):
			var cell: Vector2i = Vector2i(building.rect.position.x + offset - 1, building.rect.end.y + radius - 1)
			if map.is_walkable(cell, layer):
				return cell
		for cell: Vector2i in SimMap.ring(building.rect, radius):
			if map.is_walkable(cell, layer):
				return cell
	return SimUnit.NO_CELL


## Applies a technology and upgrades everything the player already owns.
func complete_tech(player: int, tech: StringName) -> void:
	var owner: SimPlayer = players[player]
	owner.apply_tech(tech)
	for unit: SimUnit in units.values():
		if unit.player == player:
			_apply_upgrades(unit)
			for passenger: SimUnit in unit.cargo:
				_apply_upgrades(passenger)
	for building: SimBuilding in buildings.values():
		if building.player == player:
			_apply_upgrades(building)
	tech_completed.emit(player, tech)


func _apply_upgrades(entity: SimEntity) -> void:
	var owner: SimPlayer = owner_of(entity)
	var kind: StringName = owner.current_kind(entity.kind)
	var is_changed: bool = kind != entity.kind
	entity.kind = kind
	var max_hp: float = owner.stats(kind)["hp"]
	if entity.hp > 1.0 or entity is SimUnit:
		entity.hp = maxf(1.0, entity.hp + max_hp - entity.max_hp)
	entity.max_hp = max_hp
	if is_changed and get_entity(entity.id) != null:
		entity_changed.emit(entity)


## Priests can win over units and buildings of another player.
func change_owner(entity: SimEntity, player: int) -> void:
	var old_owner: SimPlayer = owner_of(entity)
	var new_owner: SimPlayer = players[player]
	if entity is SimUnit:
		var unit: SimUnit = entity as SimUnit
		_reset_order(unit)
		old_owner.population -= _population_of(unit)
		new_owner.population += _population_of(unit)
		for passenger: SimUnit in unit.cargo:
			passenger.player = player
	else:
		var building: SimBuilding = entity as SimBuilding
		while not building.queue.is_empty():
			_cancel_last(building)
		if building.is_complete:
			var population: int = GameData.BUILDINGS[building.kind].get("population", 0)
			old_owner.housing -= population
			new_owner.housing += population
	entity.player = player
	entity_changed.emit(entity)


# --- movement helpers -------------------------------------------------------

func _target_rect(target: SimEntity) -> Rect2i:
	if target is SimBuilding:
		return (target as SimBuilding).rect
	return Rect2i((target as SimResource).cell, Vector2i.ONE)


func _reset_order(unit: SimUnit) -> void:
	_release_slot(unit)
	unit.order = SimUnit.Order.NONE
	unit.phase = SimUnit.Phase.IDLE
	unit.target_id = 0
	unit.retries = 0
	unit.chants = 0
	unit.is_waiting_for_path = false
	unit.path = PackedVector2Array()
	unit.path_index = 0


func stop(unit: SimUnit) -> void:
	_reset_order(unit)


func give_up(unit: SimUnit) -> void:
	notice.emit(unit.player, &"unreachable")
	stop(unit)


func walk_to(unit: SimUnit, destination: Vector2) -> void:
	unit.destination = destination
	if unit.phase != SimUnit.Phase.RETURNING:
		unit.phase = SimUnit.Phase.WALKING
	if not unit.is_waiting_for_path:
		unit.is_waiting_for_path = true
		_path_queue.append(unit.id)


## Reserves a free reachable tile beside the target and walks there.
func _walk_to_target(unit: SimUnit, rect: Rect2i) -> bool:
	_release_slot(unit)
	var start: Vector2i = unit.cell()
	if not map.is_walkable(start, unit.layer):
		start = map.nearest_walkable(start, 0, unit.layer)
	var region: int = map.region_at(start, unit.layer)
	var best: Vector2i = SimUnit.NO_CELL
	var best_cost: float = INF
	for cell: Vector2i in SimMap.ring(rect, 1):
		if not map.is_walkable(cell, unit.layer) or map.region_at(cell, unit.layer) != region:
			continue
		var cost: float = (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(unit.position) + 2.0 * _slot_usage.get(cell, 0)
		if cost < best_cost:
			best_cost = cost
			best = cell
	if best == SimUnit.NO_CELL:
		return false
	var usage: int = _slot_usage.get(best, 0)
	_slot_usage[best] = usage + 1
	unit.slot = best
	unit.phase = SimUnit.Phase.WALKING
	# Stand close to the target; units sharing a tile spread out sideways.
	var center: Vector2 = Vector2(best) + Vector2(0.5, 0.5)
	var nearest: Vector2 = center.clamp(Vector2(rect.position), Vector2(rect.end))
	var inward: Vector2 = (nearest - center).normalized()
	var sideways: float = [0.0, 0.3, -0.3][usage % 3]
	walk_to(unit, center + inward * 0.2 + inward.orthogonal() * sideways)
	return true


func _release_slot(unit: SimUnit) -> void:
	if unit.slot == SimUnit.NO_CELL:
		return
	var usage: int = _slot_usage.get(unit.slot, 0) - 1
	if usage > 0:
		_slot_usage[unit.slot] = usage
	else:
		_slot_usage.erase(unit.slot)
	unit.slot = SimUnit.NO_CELL


## Keeps units from standing inside each other. Walking units shove resting ones
## aside instead of being blocked by them; working villagers stay where they are.
func _push_units_apart() -> void:
	var buckets: Dictionary[Vector2i, Array] = {}
	for unit: SimUnit in units.values():
		if unit.phase != SimUnit.Phase.WORKING:
			var cell: Vector2i = unit.cell()
			if buckets.has(cell):
				buckets[cell].append(unit)
			else:
				buckets[cell] = [unit]
	for cell: Vector2i in buckets:
		for unit: SimUnit in buckets[cell]:
			for offset: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				for other: SimUnit in buckets.get(cell + offset, []):
					if offset != Vector2i.ZERO or other.id > unit.id:
						_separate(unit, other)


func _separate(unit: SimUnit, other: SimUnit) -> void:
	if unit.layer != other.layer:
		return
	var spacing: float = UNIT_SPACING if unit.layer == GameData.Layer.LAND else SHIP_SPACING
	var gap: Vector2 = other.position - unit.position
	var distance: float = gap.length()
	if distance >= spacing:
		return
	if distance < 0.001:
		gap = Vector2(1.0, 0.0) if unit.id % 2 == 0 else Vector2(0.0, 1.0)
		distance = 1.0
	var is_unit_moving: bool = unit.phase in [SimUnit.Phase.WALKING, SimUnit.Phase.RETURNING]
	var is_other_moving: bool = other.phase in [SimUnit.Phase.WALKING, SimUnit.Phase.RETURNING]
	var push: Vector2 = gap / distance * 0.04
	if is_unit_moving == is_other_moving or not is_unit_moving:
		_nudge(unit, -push)
	if is_unit_moving == is_other_moving or not is_other_moving:
		_nudge(other, push)


func _nudge(unit: SimUnit, offset: Vector2) -> void:
	if map.is_walkable(Vector2i((unit.position + offset).floor()), unit.layer):
		unit.position += offset


# --- verification -----------------------------------------------------------

## Fingerprint of the state, used to detect diverging simulations.
func checksum() -> int:
	var state: Array = [tick_count, _next_id, rng.state, projectiles.size()]
	for player: SimPlayer in players:
		state.append_array(player.stock)
		state.append_array([player.population, player.age, player.techs.size()])
	for unit: SimUnit in units.values():
		state.append_array([unit.id, unit.player, unit.position, unit.order, unit.phase, unit.hp, unit.carry_amount])
	for building: SimBuilding in buildings.values():
		state.append_array([building.id, building.hp, building.progress, building.train_progress])
	for resource: SimResource in resources.values():
		state.append_array([resource.id, resource.amount])
	return hash(state)
