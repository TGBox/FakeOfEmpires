class_name SimVictory
extends RefCounted

## Decides who is defeated and who wins: by conquest, or by keeping a wonder,
## all artifacts or all ruins for 2000 years.

const REASONS: Array[StringName] = [&"wonder", &"artifacts", &"ruins"]
## 2000 years last about 15 minutes.
const COUNTDOWN_SECONDS: int = 900
const CAPTURE_RADIUS: float = 2.5


## Runs once per second.
static func update(world: SimWorld) -> void:
	_capture_relics(world)
	if world.winner_team >= 0:
		return
	_check_defeats(world)
	if not world.goals.is_empty():
		if world.winner_team < 0:
			SimGoals.update(world)
		return
	if world.winner_team < 0 and world.settings.victory == MatchSettings.Victory.STANDARD:
		_check_countdowns(world)


## Artifacts and ruins belong to whoever is near once their owner has left.
static func _capture_relics(world: SimWorld) -> void:
	for relic: SimEntity in world.relics():
		var center: Vector2 = SimCombat.center_of(relic)
		var nearest: int = -1
		var nearest_distance: float = CAPTURE_RADIUS + (1.0 if relic is SimBuilding else 0.0)
		var is_guarded: bool = false
		for unit: SimUnit in world.units.values():
			if unit.player < 0 or unit.kind == GameData.ARTIFACT:
				continue
			var distance: float = unit.position.distance_to(center)
			if distance > CAPTURE_RADIUS + (1.0 if relic is SimBuilding else 0.0):
				continue
			if unit.player == relic.player:
				is_guarded = true
				break
			if distance < nearest_distance:
				nearest = unit.player
				nearest_distance = distance
		if not is_guarded and nearest >= 0:
			world.change_owner(relic, nearest)
			world.notice.emit(nearest, &"relic_captured")


static func _check_defeats(world: SimWorld) -> void:
	var is_alive: Array[bool] = []
	is_alive.resize(world.players.size())
	for unit: SimUnit in world.units.values():
		if unit.player >= 0 and unit.kind != GameData.ARTIFACT:
			is_alive[unit.player] = true
	for building: SimBuilding in world.buildings.values():
		if building.player >= 0 and not building.kind in [GameData.RUINS, GameData.FARM] and not world.has_tag(building, &"wall"):
			is_alive[building.player] = true
	var teams: Dictionary[int, bool] = {}
	for player: int in world.players.size():
		var owner: SimPlayer = world.players[player]
		if not is_alive[player] and not owner.is_defeated:
			owner.is_defeated = true
			world.player_defeated.emit(player)
		if not owner.is_defeated:
			teams[owner.team] = true
	if not world.goals.is_empty():
		if not teams.has(world.players[SimGoals.PERSON].team):
			world.finish(SimGoals.enemy_team(world), &"conquest")
		return
	if world.players.size() > 1 and teams.size() == 1:
		world.finish(teams.keys()[0], &"conquest")
	elif teams.is_empty():
		world.finish(SimWorld.NOBODY, &"conquest")


static func _check_countdowns(world: SimWorld) -> void:
	var holders: Dictionary[StringName, int] = {&"wonder": -1, &"artifacts": -1, &"ruins": -1}
	var teams: Dictionary[StringName, Dictionary] = {&"artifacts": {}, &"ruins": {}}
	for relic: SimEntity in world.relics():
		var team: int = world.players[relic.player].team if relic.player >= 0 else -1
		teams[&"artifacts" if relic is SimUnit else &"ruins"][team] = true
	for reason: StringName in teams:
		if teams[reason].size() == 1:
			holders[reason] = teams[reason].keys()[0]
	for building: SimBuilding in world.buildings.values():
		if building.kind == GameData.WONDER and building.is_complete:
			var team: int = world.players[building.player].team
			# The oldest wonder keeps its countdown.
			if holders[&"wonder"] < 0 or team == world.countdown_teams.get(&"wonder", -1):
				holders[&"wonder"] = team
	for reason: StringName in REASONS:
		if holders[reason] < 0:
			world.countdown_teams.erase(reason)
			world.countdowns.erase(reason)
		elif world.countdown_teams.get(reason, -1) != holders[reason]:
			world.countdown_teams[reason] = holders[reason]
			world.countdowns[reason] = COUNTDOWN_SECONDS
			world.countdown_started.emit(reason, holders[reason])
		else:
			world.countdowns[reason] -= 1
			if world.countdowns[reason] <= 0:
				world.finish(holders[reason], reason)
				return


## Points in the style of the original's achievements (weights approx.).
static func score(world: SimWorld, player: int) -> Dictionary:
	var owner: SimPlayer = world.players[player]
	var gathered: int = 0
	for amount: int in owner.gathered:
		gathered += amount
	var wonders: int = 0
	var relics: int = 0
	for building: SimBuilding in world.buildings.values():
		wonders += int(building.player == player and building.kind == GameData.WONDER and building.is_complete)
	for relic: SimEntity in world.relics():
		relics += int(relic.player == player)
	var result: Dictionary = {
		"military": maxi(0, owner.kills * 2 - owner.losses + owner.razed * 3 + owner.conversions * 3),
		"economy": gathered / 50 + owner.population + relics * 10 + wonders * 100,
		"technology": owner.techs.size() * 2 + owner.age * 25,
	}
	result["total"] = result["military"] + result["economy"] + result["technology"]
	return result
