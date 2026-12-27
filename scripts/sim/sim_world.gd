class_name SimWorld
extends RefCounted

## The complete game simulation. It knows nothing about nodes or rendering.
##
## The world advances in fixed ticks and changes only through queued commands,
## so the same seed and the same commands always give the same game. Replays and
## lockstep multiplayer rely on that: never use frame time, global randomness or
## trigonometry in here.

signal entity_added(entity: SimEntity)
signal entity_removed(entity: SimEntity)
signal building_completed(building: SimBuilding)
signal notice(player: int, key: StringName)

const TICKS_PER_SECOND: int = 20
const TICK: float = 1.0 / TICKS_PER_SECOND
const PATHS_PER_TICK: int = 12
const SEARCH_RADIUS: int = 12
const UNIT_SPACING: float = 0.45
const MAX_RETRIES: int = 4

var map: SimMap
var players: Array[SimPlayer] = []
var units: Dictionary[int, SimUnit] = {}
var buildings: Dictionary[int, SimBuilding] = {}
var resources: Dictionary[int, SimResource] = {}
var tick_count: int = 0

var _next_id: int = 1
var _commands: Array[Dictionary] = []
var _path_queue: Array[int] = []
var _slot_usage: Dictionary[Vector2i, int] = {}


func _init(map_size: int, player_count: int = 1) -> void:
	map = SimMap.new(map_size)
	for _index: int in player_count:
		players.append(SimPlayer.new())


# --- entities ---------------------------------------------------------------

func get_entity(id: int) -> SimEntity:
	if units.has(id):
		return units[id]
	if buildings.has(id):
		return buildings[id]
	return resources.get(id)


func add_unit(kind: StringName, player: int, position: Vector2) -> SimUnit:
	var unit: SimUnit = SimUnit.new()
	_register(unit, kind, player, GameData.UNITS[kind]["hp"])
	unit.position = position
	unit.previous_position = position
	units[unit.id] = unit
	players[player].population += 1
	entity_added.emit(unit)
	return unit


func add_building(kind: StringName, player: int, cell: Vector2i, is_complete: bool) -> SimBuilding:
	var building: SimBuilding = SimBuilding.new()
	_register(building, kind, player, GameData.BUILDINGS[kind]["hp"])
	building.rect = building_rect(kind, cell)
	building.hp = building.max_hp if is_complete else 1.0
	buildings[building.id] = building
	map.occupy(building.rect, building.id)
	entity_added.emit(building)
	if is_complete:
		_complete(building)
	return building


func add_resource(kind: StringName, cell: Vector2i) -> SimResource:
	var resource: SimResource = SimResource.new()
	_register(resource, kind, -1, 1)
	resource.cell = cell
	resource.amount = GameData.RESOURCES[kind]["amount"]
	resources[resource.id] = resource
	map.occupy(Rect2i(cell, Vector2i.ONE), resource.id)
	entity_added.emit(resource)
	return resource


func _register(entity: SimEntity, kind: StringName, player: int, hp: int) -> void:
	entity.id = _next_id
	_next_id += 1
	entity.kind = kind
	entity.player = player
	entity.hp = hp
	entity.max_hp = hp


func remove_entity(id: int) -> void:
	var entity: SimEntity = get_entity(id)
	if entity is SimUnit:
		_release_slot(entity as SimUnit)
		units.erase(id)
		players[entity.player].population -= 1
	elif entity is SimBuilding:
		var building: SimBuilding = entity as SimBuilding
		buildings.erase(id)
		map.occupy(building.rect, 0)
		if building.is_complete:
			players[building.player].housing -= GameData.BUILDINGS[building.kind]["population"]
		for kind: StringName in building.queue:
			players[building.player].refund(GameData.UNITS[kind]["cost"])
	elif entity is SimResource:
		resources.erase(id)
		map.occupy(Rect2i((entity as SimResource).cell, Vector2i.ONE), 0)
	else:
		return
	entity_removed.emit(entity)


# --- rules shared with the interface ----------------------------------------

static func building_rect(kind: StringName, cell: Vector2i) -> Rect2i:
	var size: int = GameData.BUILDINGS[kind]["size"]
	return Rect2i(cell, Vector2i(size, size))


func can_place(kind: StringName, cell: Vector2i) -> bool:
	return map.is_free(building_rect(kind, cell))


## Until the Bronze Age a player may only own a single town center.
func is_building_available(kind: StringName, player: int) -> bool:
	if kind != GameData.TOWN_CENTER:
		return has_building(GameData.TOWN_CENTER, player, true)
	return not has_building(GameData.TOWN_CENTER, player, false)


func has_building(kind: StringName, player: int, must_be_complete: bool) -> bool:
	for building: SimBuilding in buildings.values():
		if building.kind == kind and building.player == player and (building.is_complete or not must_be_complete):
			return true
	return false


# --- commands ---------------------------------------------------------------

## Queues a player command for the next tick. Commands contain plain data only.
func issue(command: Dictionary) -> void:
	_commands.append(command)


func _execute(command: Dictionary) -> void:
	var player: int = command["player"]
	match command["type"]:
		&"move":
			_command_move(_owned_units(command), command["position"])
		&"interact":
			for unit: SimUnit in _owned_units(command):
				_order_interact(unit, command["target"])
		&"build":
			_command_build(player, _owned_units(command), command["kind"], command["cell"])
		&"stop":
			for unit: SimUnit in _owned_units(command):
				_stop(unit)
		&"train":
			_command_train(player, command["building"], command["kind"])
		&"cancel_train":
			var building: SimBuilding = buildings.get(command["building"])
			if building != null and building.player == player and not building.queue.is_empty():
				players[player].refund(GameData.UNITS[building.queue.pop_back()]["cost"])
				if building.queue.is_empty():
					building.train_progress = 0.0
		&"delete":
			var entity: SimEntity = get_entity(command["target"])
			if entity != null and entity.player == player:
				remove_entity(entity.id)


func _owned_units(command: Dictionary) -> Array[SimUnit]:
	var result: Array[SimUnit] = []
	for id: int in command["units"]:
		var unit: SimUnit = units.get(id)
		if unit != null and unit.player == command["player"]:
			result.append(unit)
	return result


func _command_move(group: Array[SimUnit], target: Vector2) -> void:
	if group.is_empty():
		return
	var center: Vector2i = Vector2i(target.floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (map.size - 1))
	var region: int = map.region_at(center)
	if region == 0:
		center = map.nearest_walkable(center, map.region_at(group[0].cell()))
		if center.x < 0:
			return
		target = Vector2(center) + Vector2(0.5, 0.5)
		region = map.region_at(center)
	var spots: Array[Vector2] = [target]
	var radius: int = 1
	while spots.size() < group.size() and radius < 40:
		for offset: Vector2i in SimMap.ring(Rect2i(0, 0, 1, 1), radius):
			var spot: Vector2 = target + Vector2(offset) * 0.6
			if map.region_at(Vector2i(spot.floor())) == region:
				spots.append(spot)
		radius += 1
	for index: int in group.size():
		var unit: SimUnit = group[index]
		_reset_order(unit)
		unit.order = SimUnit.Order.MOVE
		_walk_to(unit, spots[mini(index, spots.size() - 1)])


func _order_interact(unit: SimUnit, target_id: int) -> void:
	var target: SimEntity = get_entity(target_id)
	if target is SimResource:
		_reset_order(unit)
		unit.order = SimUnit.Order.GATHER
		unit.gather_kind = target.kind
		unit.last_source = (target as SimResource).cell
		_go_gather(unit, target_id)
	elif target is SimBuilding and target.player == unit.player:
		var building: SimBuilding = target as SimBuilding
		if not building.is_complete:
			_reset_order(unit)
			unit.order = SimUnit.Order.BUILD
			unit.target_id = target_id
			if not _walk_to_target(unit, building.rect):
				_give_up(unit)
		elif unit.carry_amount > 0 and building.accepts(unit.carry_type):
			_reset_order(unit)
			unit.order = SimUnit.Order.DELIVER
			unit.target_id = target_id
			if _walk_to_target(unit, building.rect):
				unit.phase = SimUnit.Phase.RETURNING
			else:
				_give_up(unit)


func _command_build(player: int, group: Array[SimUnit], kind: StringName, cell: Vector2i) -> void:
	if group.is_empty() or not is_building_available(kind, player):
		return
	if not can_place(kind, cell):
		notice.emit(player, &"blocked")
		return
	var cost: Array = GameData.BUILDINGS[kind]["cost"]
	if not players[player].can_afford(cost):
		notice.emit(player, &"too_expensive")
		return
	players[player].pay(cost)
	var building: SimBuilding = add_building(kind, player, cell, false)
	for unit: SimUnit in group:
		_order_interact(unit, building.id)


func _command_train(player: int, building_id: int, kind: StringName) -> void:
	var building: SimBuilding = buildings.get(building_id)
	if building == null or building.player != player or not building.is_complete:
		return
	if kind not in GameData.BUILDINGS[building.kind]["trains"]:
		return
	var cost: Array = GameData.UNITS[kind]["cost"]
	if not players[player].can_afford(cost):
		notice.emit(player, &"too_expensive")
		return
	players[player].pay(cost)
	building.queue.append(kind)


# --- simulation -------------------------------------------------------------

func tick() -> void:
	tick_count += 1
	var commands: Array[Dictionary] = _commands
	_commands = []
	for command: Dictionary in commands:
		_execute(command)
	_process_paths()
	for unit: SimUnit in units.values():
		unit.previous_position = unit.position
		_update_unit(unit)
	_push_idle_units_apart()
	for building: SimBuilding in buildings.values():
		_update_building(building)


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
		unit.path = map.find_path(unit.position, unit.destination)
		unit.path_index = 0
	_path_queue = _path_queue.slice(handled)


func _update_unit(unit: SimUnit) -> void:
	match unit.phase:
		SimUnit.Phase.IDLE:
			if not map.is_walkable(unit.cell()):
				_walk_to(unit, unit.position)
		SimUnit.Phase.WALKING, SimUnit.Phase.RETURNING:
			if not unit.is_waiting_for_path and _advance(unit):
				_on_arrived(unit)
		SimUnit.Phase.WORKING:
			_work(unit)


## Moves along the path and returns true once its end is reached.
func _advance(unit: SimUnit) -> bool:
	var budget: float = GameData.UNITS[unit.kind]["speed"] * TICK
	while unit.path_index < unit.path.size():
		var offset: Vector2 = unit.path[unit.path_index] - unit.position
		var distance: float = offset.length()
		if distance > 0.001:
			unit.facing = offset
		var next: Vector2 = unit.path[unit.path_index] if distance <= budget else unit.position + offset / distance * budget
		if not map.is_walkable(Vector2i(next.floor())) and map.is_walkable(unit.cell()):
			# Something was built across the path.
			_walk_to(unit, unit.destination)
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
			_stop(unit)
		SimUnit.Order.GATHER, SimUnit.Order.DELIVER, SimUnit.Order.BUILD:
			var target: SimEntity = get_entity(unit.target_id)
			if target == null:
				_target_lost(unit)
				return
			var rect: Rect2i = _target_rect(target)
			if not rect.grow(1).has_point(unit.cell()):
				unit.retries += 1
				var phase: SimUnit.Phase = unit.phase
				if unit.retries > MAX_RETRIES or not _walk_to_target(unit, rect):
					_give_up(unit)
				else:
					unit.phase = phase
				return
			unit.retries = 0
			unit.facing = Vector2(rect.position) + Vector2(rect.size) * 0.5 - unit.position
			if unit.phase == SimUnit.Phase.RETURNING:
				_deposit(unit)
			else:
				unit.phase = SimUnit.Phase.WORKING


func _target_lost(unit: SimUnit) -> void:
	if unit.order != SimUnit.Order.GATHER:
		_stop(unit)
	elif unit.phase == SimUnit.Phase.RETURNING:
		_return_cargo(unit)
	else:
		_find_next_source(unit)


func _work(unit: SimUnit) -> void:
	var target: SimEntity = get_entity(unit.target_id)
	if unit.order == SimUnit.Order.BUILD:
		var building: SimBuilding = target as SimBuilding
		if building == null or building.is_complete:
			_stop(unit)
		else:
			building.builders += 1
		return
	var source: SimResource = target as SimResource
	if source == null:
		_target_lost(unit)
		return
	var data: Dictionary = GameData.RESOURCES[source.kind]
	if unit.carry_type != data["type"]:
		# As in the original, switching to another resource drops the old load.
		unit.carry_type = data["type"]
		unit.carry_amount = 0
		unit.work_progress = 0.0
	if unit.carry_amount >= GameData.UNITS[unit.kind]["carry"]:
		_return_cargo(unit)
		return
	unit.work_progress += data["rate"] * TICK
	if unit.work_progress >= 1.0:
		unit.work_progress -= 1.0
		unit.carry_amount += 1
		source.amount -= 1
		if source.amount <= 0:
			remove_entity(source.id)
		if unit.carry_amount >= GameData.UNITS[unit.kind]["carry"]:
			_return_cargo(unit)


func _return_cargo(unit: SimUnit) -> void:
	_release_slot(unit)
	var candidates: Array[SimBuilding] = []
	for building: SimBuilding in buildings.values():
		if building.player == unit.player and building.accepts(unit.carry_type):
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
	_stop(unit)


func _deposit(unit: SimUnit) -> void:
	players[unit.player].stock[unit.carry_type] += unit.carry_amount
	unit.carry_amount = 0
	if unit.order == SimUnit.Order.DELIVER:
		_stop(unit)
		return
	var source: int = map.occupant_at(unit.last_source)
	if resources.has(source) and resources[source].kind == unit.gather_kind:
		_go_gather(unit, source)
	else:
		_find_next_source(unit)


func _go_gather(unit: SimUnit, source_id: int) -> void:
	unit.target_id = source_id
	if _walk_to_target(unit, _target_rect(resources[source_id])):
		unit.last_source = resources[source_id].cell
	else:
		_find_next_source(unit)


## Continues with the closest reachable source of the same kind.
func _find_next_source(unit: SimUnit) -> void:
	_release_slot(unit)
	for radius: int in range(1, SEARCH_RADIUS + 1):
		for cell: Vector2i in SimMap.ring(Rect2i(unit.last_source, Vector2i.ONE), radius):
			var id: int = map.occupant_at(cell)
			if id == 0 or not resources.has(id) or resources[id].kind != unit.gather_kind:
				continue
			unit.target_id = id
			if _walk_to_target(unit, _target_rect(resources[id])):
				unit.last_source = cell
				return
	# Nothing left nearby: bring home what is already collected, then rest.
	if unit.carry_amount > 0:
		unit.order = SimUnit.Order.DELIVER
		_return_cargo(unit)
	else:
		_stop(unit)


func _update_building(building: SimBuilding) -> void:
	if not building.is_complete:
		if building.builders > 0:
			# One villager needs the full time, every further one helps a third (approx.).
			var speed: float = (building.builders + 2) / 3.0
			var step: float = speed * TICK / GameData.BUILDINGS[building.kind]["build_time"]
			building.progress = minf(1.0, building.progress + step)
			building.hp = minf(building.max_hp, building.hp + step * building.max_hp)
			building.builders = 0
			if building.progress >= 1.0:
				_complete(building)
		return
	if building.queue.is_empty():
		return
	var kind: StringName = building.queue[0]
	var train_time: float = GameData.UNITS[kind]["train_time"]
	building.train_progress = minf(train_time, building.train_progress + TICK)
	if building.train_progress < train_time:
		return
	var owner: SimPlayer = players[building.player]
	if owner.population >= owner.population_limit():
		if tick_count % (TICKS_PER_SECOND * 8) == 0:
			notice.emit(building.player, &"need_houses")
		return
	var exit: Vector2i = _spawn_cell(building)
	if exit.x < 0:
		return
	building.queue.pop_front()
	building.train_progress = 0.0
	add_unit(kind, building.player, Vector2(exit) + Vector2(0.5, 0.5))


func _spawn_cell(building: SimBuilding) -> Vector2i:
	for radius: int in range(1, 6):
		for offset: int in range(building.rect.size.x + radius, -1, -1):
			var cell: Vector2i = Vector2i(building.rect.position.x + offset - 1, building.rect.end.y + radius - 1)
			if map.is_walkable(cell):
				return cell
		for cell: Vector2i in SimMap.ring(building.rect, radius):
			if map.is_walkable(cell):
				return cell
	return SimUnit.NO_CELL


func _complete(building: SimBuilding) -> void:
	building.is_complete = true
	building.progress = 1.0
	building.hp = building.max_hp
	players[building.player].housing += GameData.BUILDINGS[building.kind]["population"]
	building_completed.emit(building)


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
	unit.is_waiting_for_path = false
	unit.path = PackedVector2Array()


func _stop(unit: SimUnit) -> void:
	_reset_order(unit)


func _give_up(unit: SimUnit) -> void:
	notice.emit(unit.player, &"unreachable")
	_stop(unit)


func _walk_to(unit: SimUnit, destination: Vector2) -> void:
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
	if not map.is_walkable(start):
		start = map.nearest_walkable(start)
	var region: int = map.region_at(start)
	var best: Vector2i = SimUnit.NO_CELL
	var best_cost: float = INF
	for cell: Vector2i in SimMap.ring(rect, 1):
		if not map.is_walkable(cell) or map.region_at(cell) != region:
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
	_walk_to(unit, center + inward * 0.2 + inward.orthogonal() * sideways)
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


## Keeps resting units from standing inside each other.
func _push_idle_units_apart() -> void:
	var buckets: Dictionary[Vector2i, Array] = {}
	for unit: SimUnit in units.values():
		if unit.phase == SimUnit.Phase.IDLE:
			var cell: Vector2i = unit.cell()
			if buckets.has(cell):
				buckets[cell].append(unit)
			else:
				buckets[cell] = [unit]
	for cell: Vector2i in buckets:
		for unit: SimUnit in buckets[cell]:
			for offset: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				for other: SimUnit in buckets.get(cell + offset, []):
					if other.id == unit.id or (offset == Vector2i.ZERO and other.id < unit.id):
						continue
					var gap: Vector2 = other.position - unit.position
					var distance: float = gap.length()
					if distance >= UNIT_SPACING:
						continue
					if distance < 0.001:
						gap = Vector2(1.0, 0.0) if unit.id % 2 == 0 else Vector2(0.0, 1.0)
						distance = 1.0
					var push: Vector2 = gap / distance * 0.02
					_nudge(unit, -push)
					_nudge(other, push)


func _nudge(unit: SimUnit, offset: Vector2) -> void:
	if map.is_walkable(Vector2i((unit.position + offset).floor())):
		unit.position += offset


# --- verification -----------------------------------------------------------

## Fingerprint of the state, used to detect diverging simulations.
func checksum() -> int:
	var state: Array = [tick_count, _next_id]
	for player: SimPlayer in players:
		state.append_array(player.stock)
		state.append(player.population)
	for unit: SimUnit in units.values():
		state.append_array([unit.id, unit.position, unit.order, unit.phase, unit.carry_amount])
	for building: SimBuilding in buildings.values():
		state.append_array([building.id, building.progress, building.train_progress])
	for resource: SimResource in resources.values():
		state.append_array([resource.id, resource.amount])
	return hash(state)
