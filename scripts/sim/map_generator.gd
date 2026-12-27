class_name MapGenerator
extends RefCounted

## Creates a random map with a fair starting area. The same seed always gives
## the same map.

const DEFAULT_SIZE: int = 96
const START_CLEARING: int = 11
const VILLAGE_CLEARING: int = 5

enum Mode { NORMAL, NOMAD, PRACTICE }


static func create_world(map_seed: int, size: int = DEFAULT_SIZE, mode: Mode = Mode.NORMAL) -> SimWorld:
	var world: SimWorld = SimWorld.new(size, 2 if mode == Mode.PRACTICE else 1)
	world.rng.seed = map_seed
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = map_seed
	var start: Vector2i = Vector2i(
		rng.randi_range(size / 4, size * 3 / 4),
		rng.randi_range(size / 4, size * 3 / 4)
	)
	_paint_terrain(world, start, map_seed)
	_place_start_resources(world, start, rng)
	if mode == Mode.PRACTICE:
		_place_enemy_camp(world, start)
	_place_forests(world, start, rng, map_seed)
	for _index: int in size / 12:
		_place_cluster(world, GameData.GOLD_MINE, _random_cell(rng, size), rng.randi_range(4, 7), rng)
		_place_cluster(world, GameData.STONE_MINE, _random_cell(rng, size), rng.randi_range(4, 7), rng)
		_place_cluster(world, GameData.BERRIES, _random_cell(rng, size), rng.randi_range(5, 8), rng)
	_place_fish(world, rng)
	world.players[0].stock = GameData.START_STOCK.duplicate()
	if mode == Mode.NOMAD:
		# The settlers bring exactly the wood for their first town center.
		world.players[0].stock[GameData.Res.WOOD] += GameData.BUILDINGS[GameData.TOWN_CENTER]["cost"][GameData.Res.WOOD]
	else:
		world.add_building(GameData.TOWN_CENTER, 0, start - Vector2i.ONE, true)
	for index: int in GameData.START_VILLAGERS:
		var cell: Vector2i = world.map.nearest_walkable(start + Vector2i(index - 1, 3))
		world.add_unit(GameData.VILLAGER, 0, Vector2(cell) + Vector2(0.5, 0.5))
	_place_animals(world, start, rng)
	if mode == Mode.PRACTICE:
		_prepare_practice(world, start)
	return world


## Practice matches start in the Bronze Age with a small army and full stores.
static func _prepare_practice(world: SimWorld, start: Vector2i) -> void:
	for player: int in 2:
		for tech: StringName in [&"tool_age", &"bronze_age", &"axe", &"shortsword", &"watch_tower_tech"]:
			world.complete_tech(player, tech)
	world.players[0].stock = [2000, 2000, 1000, 1500]
	for corner: Vector2i in [Vector2i(-6, -5), Vector2i(-3, -6), Vector2i(3, -6), Vector2i(-7, -2)]:
		if world.can_place(GameData.HOUSE, start + corner):
			world.add_building(GameData.HOUSE, 0, start + corner, true)
	var kinds: Array[StringName] = [&"axeman", &"axeman", &"axeman", &"axeman", &"short_swordsman", &"short_swordsman", &"bowman", &"bowman", &"bowman", &"priest"]
	for index: int in kinds.size():
		var cell: Vector2i = world.map.nearest_walkable(start + Vector2i(index % 5 - 2, 4 + index / 5))
		world.add_unit(kinds[index], 0, Vector2(cell) + Vector2(0.5, 0.5))


## A small village whose people only defend themselves.
static func _place_enemy_camp(world: SimWorld, start: Vector2i) -> void:
	var region: int = world.map.region_at(start)
	var best: Vector2i = Vector2i(-1, -1)
	for y: int in range(8, world.map.size - 8, 2):
		for x: int in range(8, world.map.size - 8, 2):
			var cell: Vector2i = Vector2i(x, y)
			if world.map.region_at(cell) != region or not world.map.is_free(Rect2i(cell, Vector2i.ONE).grow(5)):
				continue
			var error: int = absi((cell - start).length_squared() - 30 * 30)
			if best.x < 0 or error < absi((best - start).length_squared() - 30 * 30):
				best = cell
	if best.x < 0:
		return
	world.add_building(GameData.TOWN_CENTER, 1, best + Vector2i(-1, -1), true)
	world.add_building(&"barracks", 1, best + Vector2i(-5, -1), true)
	world.add_building(GameData.HOUSE, 1, best + Vector2i(3, -3), true)
	world.add_building(GameData.HOUSE, 1, best + Vector2i(3, 0), true)
	world.add_building(&"watch_tower", 1, best + Vector2i(0, 4), true)
	for index: int in 9:
		var kind: StringName = [&"clubman", &"clubman", &"bowman"][index % 3]
		world.add_unit(kind, 1, Vector2(best) + Vector2(index % 5 - 1.5, 3.0 + index / 5 * 0.6))


static func _place_fish(world: SimWorld, rng: RandomNumberGenerator) -> void:
	for y: int in world.map.size:
		for x: int in world.map.size:
			if world.map.terrain_at(Vector2i(x, y)) == SimMap.Terrain.WATER and rng.randf() < 0.025:
				world.add_resource(GameData.FISH, Vector2i(x, y))


## Gazelles graze near every start; dangerous animals keep their distance.
static func _place_animals(world: SimWorld, start: Vector2i, rng: RandomNumberGenerator) -> void:
	var region: int = world.map.region_at(start + Vector2i(0, 3))
	var near: Vector2i = start + [Vector2i(9, 4), Vector2i(-9, 4), Vector2i(4, -9), Vector2i(-4, 9)][rng.randi_range(0, 3)]
	_place_herd(world, &"gazelle", near, 5, region, rng)
	for kind: StringName in [&"gazelle", &"gazelle", &"gazelle", &"elephant", &"elephant", &"lion", &"lion", &"lion", &"alligator", &"alligator"]:
		var spot: Vector2i = _random_cell(rng, world.map.size)
		if (spot - start).length_squared() < 18 * 18:
			continue
		var count: int = {&"gazelle": 5, &"elephant": 2, &"lion": 1, &"alligator": 1}[kind]
		if kind == &"alligator" and not _is_near_water(world, spot):
			continue
		_place_herd(world, kind, spot, count, region, rng)


static func _is_near_water(world: SimWorld, cell: Vector2i) -> bool:
	return world.map.nearest_walkable(cell, 0, GameData.Layer.WATER, 4).x >= 0


static func _place_herd(world: SimWorld, kind: StringName, center: Vector2i, count: int, region: int, rng: RandomNumberGenerator) -> void:
	for _index: int in count:
		var cell: Vector2i = world.map.nearest_walkable(center + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)), region)
		if cell.x >= 0:
			world.add_unit(kind, GameData.NATURE, Vector2(cell) + Vector2(rng.randf_range(0.2, 0.8), rng.randf_range(0.2, 0.8)))


static func _random_cell(rng: RandomNumberGenerator, size: int) -> Vector2i:
	return Vector2i(rng.randi_range(3, size - 4), rng.randi_range(3, size - 4))


static func _paint_terrain(world: SimWorld, start: Vector2i, map_seed: int) -> void:
	var height: FastNoiseLite = _noise(map_seed, 0.022)
	var dryness: FastNoiseLite = _noise(map_seed + 1, 0.035)
	for y: int in world.map.size:
		for x: int in world.map.size:
			var cell: Vector2i = Vector2i(x, y)
			var level: float = height.get_noise_2d(x, y)
			var is_near_start: bool = (cell - start).length_squared() < (START_CLEARING + 4) * (START_CLEARING + 4)
			var type: int = SimMap.Terrain.GRASS
			if level < -0.3 and not is_near_start:
				type = SimMap.Terrain.WATER
			elif level < -0.24 or dryness.get_noise_2d(x, y) > 0.16:
				type = SimMap.Terrain.DESERT
			world.map.set_terrain(cell, type)


static func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = frequency
	noise.fractal_octaves = 3
	return noise


## Every start has berries, wood, gold and stone within a short walk.
static func _place_start_resources(world: SimWorld, start: Vector2i, rng: RandomNumberGenerator) -> void:
	var directions: Array[Vector2i] = [
		Vector2i(7, 0), Vector2i(5, 6), Vector2i(-1, 8), Vector2i(-6, 5),
		Vector2i(-8, 0), Vector2i(-6, -6), Vector2i(0, -8), Vector2i(6, -5),
	]
	var turn: int = rng.randi_range(0, 7)
	var plan: Array = [
		[GameData.BERRIES, 7, 1], [GameData.GOLD_MINE, 5, 2], [GameData.STONE_MINE, 5, 2],
		[GameData.TREE, 14, 2], [GameData.TREE, 14, 2],
	]
	var centers: Array[Vector2i] = []
	for index: int in plan.size():
		var direction: Vector2i = directions[(turn + index * 3) % 8]
		var center: Vector2i = start + direction + direction * (plan[index][2] - 1) / 3
		_place_cluster(world, plan[index][0], center, plan[index][1], rng, Rect2i(start, Vector2i.ONE).grow(4))
		centers.append(center)
	for center: Vector2i in centers:
		_clear_path(world, start, center)


## Fells trees between two points so that nothing at the start is walled in.
static func _clear_path(world: SimWorld, from: Vector2i, to: Vector2i) -> void:
	var steps: int = (to - from).length() as int * 3
	for step: int in steps:
		var cell: Vector2i = Vector2i((Vector2(from) + Vector2(to - from) * step / steps).round())
		for offset: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN]:
			var resource: SimResource = world.resources.get(world.map.occupant_at(cell + offset))
			if resource != null and resource.kind == GameData.TREE and cell + offset != to:
				world.remove_entity(resource.id)


## Drops resources along a random walk, leaving the reserved area empty.
static func _place_cluster(world: SimWorld, kind: StringName, center: Vector2i, count: int, rng: RandomNumberGenerator, reserved: Rect2i = Rect2i()) -> void:
	var cell: Vector2i = center
	var placed: int = 0
	for _attempt: int in count * 12:
		if placed >= count:
			return
		if world.map.is_walkable(cell) and not reserved.has_point(cell) and (kind != GameData.TREE or _may_grow_tree(world, cell)):
			world.add_resource(kind, cell)
			placed += 1
		cell += SimMap.NEIGHBOURS[rng.randi_range(0, 3)]
		if (cell - center).length_squared() > 9:
			cell = center


static func _place_forests(world: SimWorld, start: Vector2i, rng: RandomNumberGenerator, map_seed: int) -> void:
	var density: FastNoiseLite = _noise(map_seed + 2, 0.06)
	for y: int in world.map.size:
		for x: int in world.map.size:
			var cell: Vector2i = Vector2i(x, y)
			if (cell - start).length_squared() < START_CLEARING * START_CLEARING or not world.map.is_walkable(cell):
				continue
			var value: float = density.get_noise_2d(x, y)
			if (value > 0.17 and rng.randf() < 0.88 or rng.randf() < 0.012) and _may_grow_tree(world, cell):
				world.add_resource(GameData.TREE, cell)


## Trees keep one tile away from other resources so they never wall them in,
## and leave room around villages.
static func _may_grow_tree(world: SimWorld, cell: Vector2i) -> bool:
	for building: SimBuilding in world.buildings.values():
		if building.rect.grow(VILLAGE_CLEARING).has_point(cell):
			return false
	for neighbour: Vector2i in SimMap.ring(Rect2i(cell, Vector2i.ONE), 1):
		var resource: SimResource = world.resources.get(world.map.occupant_at(neighbour))
		if resource != null and resource.kind != GameData.TREE:
			return false
	return true
