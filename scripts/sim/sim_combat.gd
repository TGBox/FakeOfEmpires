class_name SimCombat
extends RefCounted

## Rules for fighting, hunting, shooting and priests. All functions are static
## and work on the world they are given.

const ALARM_PAUSE_TICKS: int = 15 * SimWorld.TICKS_PER_SECOND
const HILL_ADVANTAGE: float = 0.9
const HILL_CHANCE: float = 0.25
const MELEE_REACH: float = 0.75
const SEARCH_TICKS: int = 10
const CHANT_SECONDS: float = 1.5
const CHANTS_NEEDED: int = 3
const CHANT_CHANCE: float = 0.3
const HEAL_PER_SECOND: float = 2.5
## Extra attack of villagers against walls and towers after Siegecraft (approx.).
const SIEGECRAFT_BONUS: int = 10
const MISSILE_SPEEDS: Dictionary = {&"arrow": 9.0, &"spear": 7.0, &"bolt": 9.0, &"stone": 6.0}


# --- distances --------------------------------------------------------------

## Point of the target that is closest to a position.
static func aim_point(target: SimEntity, from: Vector2) -> Vector2:
	if target is SimUnit:
		return (target as SimUnit).position
	var rect: Rect2i = (target as SimBuilding).rect
	return from.clamp(Vector2(rect.position) + Vector2.ONE * 0.01, Vector2(rect.end) - Vector2.ONE * 0.01)


static func center_of(entity: SimEntity) -> Vector2:
	return (entity as SimUnit).position if entity is SimUnit else (entity as SimBuilding).center()


static func gap_to(target: SimEntity, from: Vector2) -> float:
	return aim_point(target, from).distance_to(from) - (0.1 if target is SimUnit else 0.0)


## Walks towards a target; returns true while it is within reach.
static func approach(world: SimWorld, unit: SimUnit, target: SimEntity, reach: float) -> bool:
	var gap: float = gap_to(target, unit.position)
	if gap <= reach:
		if unit.phase != SimUnit.Phase.FIGHTING:
			unit.phase = SimUnit.Phase.FIGHTING
			unit.is_waiting_for_path = false
			unit.retries = 0
		var direction: Vector2 = aim_point(target, unit.position) - unit.position
		if direction.length_squared() > 0.0001:
			unit.facing = direction
		return true
	if unit.is_holding:
		world.stop(unit)
		return false
	var goal: Vector2 = aim_point(target, unit.position)
	if unit.phase != SimUnit.Phase.WALKING or unit.destination.distance_to(goal) > maxf(0.6, gap * 0.2):
		world.walk_to(unit, goal)
	elif not unit.is_waiting_for_path and world.advance(unit):
		unit.retries += 1
		if unit.retries > SimWorld.MAX_RETRIES:
			world.give_up(unit)
		else:
			world.walk_to(unit, goal)
	return false


# --- attacking --------------------------------------------------------------

static func is_enemy(world: SimWorld, unit: SimEntity, other: SimEntity) -> bool:
	return other.player >= 0 and world.is_hostile(unit.player, other.player) and not other.kind in GameData.RELICS


## Resting soldiers attack enemies that come into sight.
static func look_for_enemies(world: SimWorld, unit: SimUnit) -> void:
	if (world.tick_count + unit.id) % SEARCH_TICKS != 0 or unit.kind == GameData.VILLAGER:
		return
	var stats: Dictionary = world.stats_of(unit)
	if stats["attack"] <= 0:
		return
	var enemy: SimEntity = nearest_enemy(world, unit, unit.position, search_radius(unit, stats), stats["min_range"])
	if enemy != null:
		world.order_attack(unit, enemy.id)


## Units that stand their ground ignore everything out of reach.
static func search_radius(unit: SimUnit, stats: Dictionary) -> float:
	if unit.is_holding:
		return maxf(stats["range"], MELEE_REACH + 0.1)
	return maxf(stats["los"], stats["range"])


static func nearest_enemy(world: SimWorld, seeker: SimEntity, from: Vector2, reach: float, min_range: float) -> SimEntity:
	var best: SimEntity = null
	var best_gap: float = reach
	for other: SimUnit in world.units.values():
		if not is_enemy(world, seeker, other):
			continue
		var gap: float = other.position.distance_to(from)
		if gap < best_gap and gap >= min_range and _can_reach(world, seeker, other):
			best = other
			best_gap = gap
	if best != null:
		return best
	for building: SimBuilding in world.buildings.values():
		if building.is_complete and is_enemy(world, seeker, building) and world.has_tag(building, &"tower"):
			var gap: float = gap_to(building, from)
			if gap < best_gap and gap >= min_range:
				best = building
				best_gap = gap
	return best


## Swordsmen do not chase ships.
static func _can_reach(world: SimWorld, seeker: SimEntity, target: SimUnit) -> bool:
	return not seeker is SimUnit or (seeker as SimUnit).layer == target.layer or world.stats_of(seeker)["range"] > 0.0


static func update_attack(world: SimWorld, unit: SimUnit) -> void:
	var target: SimEntity = world.get_entity(unit.target_id)
	if target == null or target is SimResource or not world.is_hostile(unit.player, target.player):
		world.stop(unit)
		if unit.player >= 0 and unit.kind != GameData.VILLAGER:
			var stats: Dictionary = world.stats_of(unit)
			var next: SimEntity = nearest_enemy(world, unit, unit.position, search_radius(unit, stats), stats["min_range"])
			if next != null:
				world.order_attack(unit, next.id)
		return
	var stats: Dictionary = world.stats_of(unit)
	var reach: float = stats["range"] if stats["range"] > 0.0 else MELEE_REACH
	if not approach(world, unit, target, reach) or unit.cooldown > 0.0:
		return
	if gap_to(target, unit.position) < stats["min_range"]:
		return
	unit.cooldown = stats["reload"]
	if stats["missile"] == &"":
		world.sounded.emit(&"strike", unit.kind, unit.position)
	if stats["missile"] != &"":
		shoot(world, unit, unit.position, target, stats)
	elif stats["area"] > 0.0:
		_trample(world, unit, target, stats)
	else:
		strike(world, target, unit.id, unit.player, _from_above(world, unit.position, target, stats["attack"]), stats["bonus"], stats["multiplier"], false)


## War elephants hurt every enemy around them.
static func _trample(world: SimWorld, unit: SimUnit, target: SimEntity, stats: Dictionary) -> void:
	if target is SimBuilding:
		strike(world, target, unit.id, unit.player, stats["attack"], {}, {}, false)
	for other: SimUnit in world.units.values():
		if (other == target or is_enemy(world, unit, other)) and other.layer == unit.layer and gap_to(other, unit.position) <= stats["area"]:
			strike(world, other, unit.id, unit.player, stats["attack"], {}, {}, false)


## Damage is attack minus armour, but at least one hit point.
## Fighters on higher ground sometimes strike three times as hard (approx.).
static func _from_above(world: SimWorld, from: Vector2, target: SimEntity, attack: int) -> int:
	if world.map.height_at(from) - world.map.height_at(center_of(target)) < HILL_ADVANTAGE:
		return attack
	return attack * 3 if world.rng.randf() < HILL_CHANCE else attack


static func strike(world: SimWorld, target: SimEntity, attacker_id: int, attacker_player: int, attack: int, bonus: Dictionary, multiplier: Dictionary, is_piercing: bool) -> void:
	if world.get_entity(target.id) == null or target.kind in GameData.RELICS:
		return
	var stats: Dictionary = world.stats_of(target)
	var amount: float = attack
	for tag: StringName in stats["tags"]:
		amount += bonus.get(tag, 0)
		amount *= multiplier.get(tag, 1.0)
	var attacker: SimUnit = world.units.get(attacker_id)
	if attacker != null and attacker.kind == GameData.VILLAGER and world.owner_of(attacker).has_siegecraft:
		if world.has_tag(target, &"wall") or world.has_tag(target, &"tower"):
			amount += SIEGECRAFT_BONUS
	target.hp -= maxf(1.0, amount - stats["pierce" if is_piercing else "armor"])
	if target.player >= 0 and world.is_hostile(attacker_player, target.player) and attacker_player >= 0:
		_raise_alarm(world, world.players[target.player])
	if target.hp <= 0.0:
		_count_kill(world, target, attacker_player)
		world.kill(target)
	elif target is SimUnit and attacker != null and world.is_hostile(attacker.player, target.player):
		_retaliate(world, target as SimUnit, attacker)


static func _count_kill(world: SimWorld, target: SimEntity, killer: int) -> void:
	if target.player < 0:
		return
	if target is SimUnit:
		world.players[target.player].losses += 1
	if killer >= 0 and world.is_hostile(killer, target.player):
		if target is SimUnit:
			world.players[killer].kills += 1
		else:
			world.players[killer].razed += 1


static func _raise_alarm(world: SimWorld, player: SimPlayer) -> void:
	if world.tick_count >= player.next_alarm:
		player.next_alarm = world.tick_count + ALARM_PAUSE_TICKS
		world.notice.emit(world.players.find(player), &"under_attack")


static func _retaliate(world: SimWorld, unit: SimUnit, attacker: SimUnit) -> void:
	var is_free: bool = unit.is_idle() or unit.kind == GameData.VILLAGER and unit.phase == SimUnit.Phase.WORKING
	if unit.player == GameData.NATURE:
		is_free = unit.order != SimUnit.Order.ATTACK
	if is_free and world.stats_of(unit)["attack"] > 0 and _can_reach(world, unit, attacker):
		world.order_attack(unit, attacker.id)


# --- missiles ---------------------------------------------------------------

static func shoot(world: SimWorld, shooter: SimEntity, from: Vector2, target: SimEntity, stats: Dictionary) -> void:
	var missile: SimProjectile = SimProjectile.new()
	missile.kind = stats["missile"]
	missile.origin = from
	missile.goal = aim_point(target, from)
	missile.duration = maxf(0.1, from.distance_to(missile.goal) / MISSILE_SPEEDS[missile.kind])
	if target is SimUnit and (world.owner_of(shooter).has_ballistics or missile.kind == &"spear"):
		var velocity: Vector2 = ((target as SimUnit).position - (target as SimUnit).previous_position) / SimWorld.TICK
		missile.goal += velocity * missile.duration
	missile.shooter_id = shooter.id
	missile.player = shooter.player
	missile.target_id = target.id
	missile.attack = _from_above(world, from, target, stats["attack"])
	missile.area = stats.get("area", 0.0)
	missile.bonus = stats.get("bonus", {})
	missile.multiplier = stats.get("multiplier", {})
	world.projectiles.append(missile)
	world.sounded.emit(&"shot", missile.kind, from)


static func update_projectiles(world: SimWorld) -> void:
	var flying: Array[SimProjectile] = []
	for missile: SimProjectile in world.projectiles:
		missile.elapsed += SimWorld.TICK
		if missile.elapsed < missile.duration:
			flying.append(missile)
		elif missile.area > 0.0:
			_explode(world, missile)
		else:
			# Without Ballistics, arrows miss targets that have moved on.
			var target: SimEntity = world.get_entity(missile.target_id)
			if target != null and not target is SimResource and gap_to(target, missile.goal) <= 0.6:
				strike(world, target, missile.shooter_id, missile.player, missile.attack, missile.bonus, missile.multiplier, true)
	world.projectiles = flying


## Stones hit everyone nearby, including the thrower's own people.
static func _explode(world: SimWorld, missile: SimProjectile) -> void:
	world.sounded.emit(&"impact", missile.kind, missile.goal)
	for unit: SimUnit in world.units.values():
		if unit.id != missile.shooter_id and gap_to(unit, missile.goal) <= missile.area:
			strike(world, unit, missile.shooter_id, missile.player, missile.attack, missile.bonus, missile.multiplier, false)
	for building: SimBuilding in world.buildings.values():
		if world.is_hostile(missile.player, building.player) and gap_to(building, missile.goal) <= missile.area:
			strike(world, building, missile.shooter_id, missile.player, missile.attack, missile.bonus, missile.multiplier, false)


static func update_tower(world: SimWorld, tower: SimBuilding) -> void:
	tower.cooldown = maxf(0.0, tower.cooldown - SimWorld.TICK)
	var stats: Dictionary = world.stats_of(tower)
	if stats["attack"] <= 0 or tower.cooldown > 0.0 or (world.tick_count + tower.id) % 4 != 0:
		return
	var reach: float = stats["range"] + tower.rect.size.x * 0.5
	var target: SimEntity = world.units.get(tower.target_id)
	if target == null or not is_enemy(world, tower, target) or gap_to(target, tower.center()) > reach:
		target = nearest_enemy(world, tower, tower.center(), reach, 0.0)
	if target == null:
		return
	tower.target_id = target.id
	tower.cooldown = stats["reload"]
	shoot(world, tower, tower.center(), target, stats)


# --- hunting ----------------------------------------------------------------

static func update_hunt(world: SimWorld, unit: SimUnit) -> void:
	var prey: SimUnit = world.units[unit.target_id]
	unit.last_source = prey.cell()
	if approach(world, unit, prey, GameData.HUNTING["range"]) and unit.cooldown <= 0.0:
		unit.cooldown = GameData.HUNTING["reload"]
		shoot(world, unit, unit.position, prey, GameData.HUNTING)


# --- priests ----------------------------------------------------------------

static func can_convert(world: SimWorld, priest: SimUnit, target: SimEntity) -> bool:
	if target.player < 0 or target.kind in [GameData.TOWN_CENTER, GameData.WONDER, GameData.ARTIFACT, GameData.RUINS]:
		return false
	return world.owner_of(priest).has_monotheism or not (target is SimBuilding or target.kind == GameData.PRIEST)


static func order_convert(world: SimWorld, priest: SimUnit, target: SimEntity) -> void:
	if target.player < 0:
		return
	if not can_convert(world, priest, target):
		world.notice.emit(priest.player, &"cannot_convert")
		return
	world.stop(priest)
	priest.order = SimUnit.Order.CONVERT
	priest.target_id = target.id


static func update_priest(world: SimWorld, priest: SimUnit) -> void:
	var target: SimEntity = world.get_entity(priest.target_id)
	if target == null or target is SimResource:
		world.stop(priest)
	elif priest.order == SimUnit.Order.HEAL:
		if target.hp >= target.max_hp:
			world.stop(priest)
		elif approach(world, priest, target, 1.0):
			target.hp = minf(target.max_hp, target.hp + HEAL_PER_SECOND * SimWorld.TICK)
	elif not world.is_hostile(priest.player, target.player):
		world.stop(priest)
	else:
		_convert(world, priest, target)


static func _convert(world: SimWorld, priest: SimUnit, target: SimEntity) -> void:
	# Buildings can only be converted from right beside them.
	var reach: float = MELEE_REACH if target is SimBuilding else world.stats_of(priest)["range"]
	if not approach(world, priest, target, reach) or priest.faith < 100.0 or priest.cooldown > 0.0:
		return
	priest.cooldown = CHANT_SECONDS
	priest.chants += 1
	world.sounded.emit(&"chant", priest.kind, priest.position)
	if priest.chants < CHANTS_NEEDED:
		return
	var chance: float = CHANT_CHANCE * (1.0 + world.owner_of(priest).conversion_bonus)
	if world.has_tag(target, &"chariot") or world.has_tag(target, &"ship"):
		chance *= 0.5
	if world.rng.randf() >= chance:
		return
	priest.faith = 0.0
	world.owner_of(priest).conversions += 1
	world.change_owner(target, priest.player)
	world.stop(priest)
