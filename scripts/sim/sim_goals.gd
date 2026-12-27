class_name SimGoals
extends RefCounted

## Goals of scenarios. A match with goals is won when all of them are reached.
##
## Types: conquer, destroy {player, kind}, own {kind, count}, stock {resource,
## count}, age {count}, survive {count: seconds}, reach {kind, spot, count},
## relics {count}, kills {count}, protect {id}, limit {count: seconds}.
## The last two are conditions: they fail the scenario instead of winning it.

const CONDITIONS: Array[StringName] = [&"protect", &"limit"]
const REACH_RADIUS: float = 4.0
const PERSON: int = 0


## Runs once per second.
static func update(world: SimWorld) -> void:
	var is_won: bool = true
	for index: int in world.goals.size():
		var goal: Dictionary = world.goals[index]
		if goal["type"] in CONDITIONS:
			if not _holds(world, goal):
				world.finish(enemy_team(world), &"goals")
				return
			continue
		var is_met: bool = goal.get("is_met", false)
		# Things that can be lost again are checked every time.
		if not is_met or goal["type"] in [&"own", &"relics", &"stock"]:
			var is_met_now: bool = is_reached(world, goal)
			if is_met_now != is_met:
				goal["is_met"] = is_met_now
				world.goal_changed.emit(index)
			is_met = is_met_now
		is_won = is_won and is_met
	if is_won:
		world.finish(world.players[PERSON].team, &"goals")


static func enemy_team(world: SimWorld) -> int:
	for player: SimPlayer in world.players:
		if player.team != world.players[PERSON].team:
			return player.team
	return SimWorld.NOBODY


static func _holds(world: SimWorld, goal: Dictionary) -> bool:
	if goal["type"] == &"limit":
		return world.tick_count < goal["count"] * SimWorld.TICKS_PER_SECOND
	return is_alive(world, goal["id"])


## True also for passengers of a transport ship.
static func is_alive(world: SimWorld, id: int) -> bool:
	if world.get_entity(id) != null:
		return true
	for unit: SimUnit in world.units.values():
		if unit.cargo.any(func(passenger: SimUnit) -> bool: return passenger.id == id):
			return true
	return false


static func is_reached(world: SimWorld, goal: Dictionary) -> bool:
	return progress(world, goal) >= goal.get("count", 1)


## How far a goal has come, compared with its count.
static func progress(world: SimWorld, goal: Dictionary) -> int:
	var person: SimPlayer = world.players[PERSON]
	match goal["type"]:
		&"conquer":
			return int(world.players.all(func(player: SimPlayer) -> bool: return player.team == person.team or player.is_defeated))
		&"destroy":
			for building: SimBuilding in world.buildings.values():
				if building.player == goal["player"] and (goal.get("kind", &"") == &"" or building.kind == goal["kind"]):
					if not world.has_tag(building, &"wall"):
						return 0
			return 1
		&"own":
			return _count_own(world, goal["kind"])
		&"stock":
			return person.stock[goal["resource"]]
		&"age":
			return person.age
		&"survive":
			return world.tick_count / SimWorld.TICKS_PER_SECOND
		&"kills":
			return person.kills
		&"relics":
			var relics: int = 0
			for relic: SimEntity in world.relics():
				relics += int(relic.player == PERSON)
			return relics
		&"reach":
			var arrived: int = 0
			for unit: SimUnit in world.units.values():
				if unit.player == PERSON and (goal.get("kind", &"") == &"" or unit.kind == goal["kind"]) and unit.position.distance_to(goal["spot"]) <= REACH_RADIUS:
					arrived += 1
			return arrived
	return 0


## Upgraded versions count as well.
static func _count_own(world: SimWorld, kind: StringName) -> int:
	var current: StringName = world.players[PERSON].current_kind(kind)
	var count: int = 0
	for unit: SimUnit in world.units.values():
		count += int(unit.player == PERSON and (unit.kind == kind or unit.kind == current))
	for building: SimBuilding in world.buildings.values():
		count += int(building.player == PERSON and building.is_complete and (building.kind == kind or building.kind == current))
	return count
