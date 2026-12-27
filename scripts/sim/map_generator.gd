class_name MapGenerator
extends RefCounted

## Creates a random map with a fair starting area. The same seed always gives
## the same map.

const DEFAULT_SIZE: int = 96
const START_CLEARING: int = 11


static func create_world(map_seed: int, size: int = DEFAULT_SIZE, is_nomad: bool = false) -> SimWorld:
	var world: SimWorld = SimWorld.new(size)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = map_seed
	var start: Vector2i = Vector2i(
		rng.randi_range(size / 4, size * 3 / 4),
		rng.randi_range(size / 4, size * 3 / 4)
	)
	_paint_terrain(world, start, map_seed)
	_place_start_resources(world, start, rng)
	_place_forests(world, start, rng, map_seed)
	for _index: int in size / 12:
		_place_cluster(world, GameData.GOLD_MINE, _random_cell(rng, size), rng.randi_range(4, 7), rng)
		_place_cluster(world, GameData.STONE_MINE, _random_cell(rng, size), rng.randi_range(4, 7), rng)
		_place_cluster(world, GameData.BERRIES, _random_cell(rng, size), rng.randi_range(5, 8), rng)
	world.players[0].stock = GameData.START_STOCK.duplicate()
	if is_nomad:
		# The settlers bring exactly the wood for their first town center.
		world.players[0].stock[GameData.Res.WOOD] += GameData.BUILDINGS[GameData.TOWN_CENTER]["cost"][GameData.Res.WOOD]
	else:
		world.add_building(GameData.TOWN_CENTER, 0, start - Vector2i.ONE, true)
	for index: int in GameData.START_VILLAGERS:
		var cell: Vector2i = world.map.nearest_walkable(start + Vector2i(index - 1, 3))
		world.add_unit(GameData.VILLAGER, 0, Vector2(cell) + Vector2(0.5, 0.5))
	return world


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
		[GameData.BERRIES, 7, 1], [GameData.TREE, 14, 2], [GameData.GOLD_MINE, 5, 2],
		[GameData.TREE, 14, 2], [GameData.STONE_MINE, 5, 2],
	]
	for index: int in plan.size():
		var direction: Vector2i = directions[(turn + index * 3) % 8]
		var center: Vector2i = start + direction + direction * (plan[index][2] - 1) / 3
		_place_cluster(world, plan[index][0], center, plan[index][1], rng, Rect2i(start, Vector2i.ONE).grow(4))


## Drops resources along a random walk, leaving the reserved area empty.
static func _place_cluster(world: SimWorld, kind: StringName, center: Vector2i, count: int, rng: RandomNumberGenerator, reserved: Rect2i = Rect2i()) -> void:
	var cell: Vector2i = center
	var placed: int = 0
	for _attempt: int in count * 12:
		if placed >= count:
			return
		if world.map.is_walkable(cell) and not reserved.has_point(cell):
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
			if value > 0.17 and rng.randf() < 0.88 or rng.randf() < 0.012:
				world.add_resource(GameData.TREE, cell)
