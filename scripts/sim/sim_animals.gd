class_name SimAnimals
extends RefCounted

## Behaviour of wild animals: gazelles flee, lions and alligators hunt people,
## elephants only defend themselves.

const THINK_TICKS: int = 10
const CHASE_LIMIT: float = 9.0


static func think(world: SimWorld, animal: SimUnit) -> void:
	if (world.tick_count + animal.id) % THINK_TICKS != 0:
		return
	var data: Dictionary = GameData.UNITS[animal.kind]
	if animal.order == SimUnit.Order.ATTACK:
		var target: SimEntity = world.get_entity(animal.target_id)
		if target != null and SimCombat.gap_to(target, animal.position) > CHASE_LIMIT:
			world.stop(animal)
		return
	var threat: SimUnit = _nearest_person(world, animal, data.get("flees_at", data.get("hunts_at", 0.0)))
	if threat != null and data.has("hunts_at"):
		world.order_attack(animal, threat.id)
	elif threat != null and animal.is_idle():
		_run(world, animal, (animal.position - threat.position).normalized() * 4.0)
	elif animal.is_idle() and world.rng.randf() < 0.02:
		_run(world, animal, Vector2(world.rng.randf_range(-2.0, 2.0), world.rng.randf_range(-2.0, 2.0)))


static func _run(world: SimWorld, animal: SimUnit, offset: Vector2) -> void:
	var goal: Vector2 = (animal.position + offset).clamp(Vector2.ONE, Vector2.ONE * (world.map.size - 1))
	if not world.map.is_walkable(Vector2i(goal.floor())):
		return
	animal.order = SimUnit.Order.MOVE
	world.walk_to(animal, goal)


static func _nearest_person(world: SimWorld, animal: SimUnit, reach: float) -> SimUnit:
	var best: SimUnit = null
	var best_distance: float = reach
	if reach <= 0.0:
		return null
	for unit: SimUnit in world.units.values():
		if unit.player < 0 or unit.layer != animal.layer or unit.kind == GameData.ARTIFACT:
			continue
		var distance: float = unit.position.distance_to(animal.position)
		if distance < best_distance:
			best = unit
			best_distance = distance
	return best


## Hunters move on to gazelles on their own, but never to dangerous animals.
static func nearest_prey(world: SimWorld, hunter: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_distance: float = SimWorld.SEARCH_RADIUS
	for unit: SimUnit in world.units.values():
		if unit.kind == &"gazelle" and unit.position.distance_to(hunter.position) < best_distance:
			best = unit
			best_distance = unit.position.distance_to(hunter.position)
	return best
