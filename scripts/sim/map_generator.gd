class_name MapGenerator
extends RefCounted

## Creates a random map with fair starting areas. The same settings always give
## the same map.

const START_CLEARING: int = 11
const VILLAGE_CLEARING: int = 5
const HILL_DISTANCE: int = 12
const HILL_HEIGHT: int = 4
const RELIC_COUNT: int = 4
## Eight directions on a circle, written out because trigonometry may differ
## between computers.
const CIRCLE: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(0.7071, 0.7071), Vector2(0.0, 1.0), Vector2(-0.7071, 0.7071),
	Vector2(-1.0, 0.0), Vector2(-0.7071, -0.7071), Vector2(0.0, -1.0), Vector2(0.7071, -0.7071),
]


static func create_world(settings: MatchSettings) -> SimWorld:
	var size: int = settings.map_size
	var world: SimWorld = SimWorld.new(size, settings.teams.size())
	world.settings = settings
	world.rng.seed = settings.map_seed
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = settings.map_seed
	var starts: Array[Vector2i] = _choose_starts(settings, rng)
	_paint_terrain(world, starts, settings)
	for index: int in range(1, starts.size()):
		if not settings.has_islands() and world.map.region_at(starts[index]) != world.map.region_at(starts[index - 1]):
			_build_land_bridge(world, starts[index - 1], starts[index])
	_raise_hills(world, starts, settings)
	for start: Vector2i in starts:
		_place_start_resources(world, start, rng)
	if not settings.is_nomad:
		for player: int in starts.size():
			world.add_building(GameData.TOWN_CENTER, player, starts[player] - Vector2i.ONE, true)
	_place_relics(world, starts, rng)
	_place_forests(world, starts, rng, settings.map_seed)
	for index: int in range(1, starts.size()):
		if not settings.has_islands() and world.map.region_at(_ground_near(world, starts[index])) != world.map.region_at(_ground_near(world, starts[index - 1])):
			_clear_path(world, starts[index - 1], starts[index])
	for _index: int in size / 12:
		_place_cluster(world, GameData.GOLD_MINE, _random_cell(rng, size), rng.randi_range(4, 7), rng)
		_place_cluster(world, GameData.STONE_MINE, _random_cell(rng, size), rng.randi_range(4, 7), rng)
		_place_cluster(world, GameData.BERRIES, _random_cell(rng, size), rng.randi_range(5, 8), rng)
	_place_fish(world, rng)
	for player: int in starts.size():
		_equip_player(world, player, starts[player])
	_place_animals(world, starts, rng)
	return world


static func _ground_near(world: SimWorld, start: Vector2i) -> Vector2i:
	return world.map.nearest_walkable(start + Vector2i(0, 3))


## Spreads the players evenly around the middle of the map.
static func _choose_starts(settings: MatchSettings, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var count: int = settings.teams.size()
	var turn: int = rng.randi_range(0, 7)
	var radius: float = settings.map_size * 0.36
	for index: int in count:
		var direction: Vector2 = CIRCLE[(turn + index * 8 / count) % 8]
		var spot: Vector2 = Vector2.ONE * settings.map_size * 0.5 + direction * radius
		if count == 1:
			spot = Vector2(rng.randf_range(0.25, 0.75), rng.randf_range(0.25, 0.75)) * settings.map_size
		spot += Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
		result.append(Vector2i(spot).clamp(Vector2i.ONE * 11, Vector2i.ONE * (settings.map_size - 12)))
	return result


static func _resolve_civ(settings: MatchSettings, player: int) -> StringName:
	if settings.civs[player] != CivData.RANDOM:
		return settings.civs[player]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = settings.map_seed * 31 + player
	return CivData.CIVS.keys()[rng.randi_range(0, CivData.CIVS.size() - 1)]


static func _equip_player(world: SimWorld, player: int, start: Vector2i) -> void:
	var settings: MatchSettings = world.settings
	var owner: SimPlayer = world.players[player]
	owner.team = settings.teams[player]
	if player < settings.civs.size():
		owner.choose_civ(_resolve_civ(settings, player))
	owner.stock.assign(MatchSettings.STOCKS[settings.stock])
	owner.is_computer = player >= settings.humans
	if not owner.is_computer:
		owner.vision = SimVision.new()
		owner.vision.setup(world.map.size, settings.is_map_revealed)
	if settings.is_nomad:
		# The settlers bring exactly the wood for their first town center.
		owner.stock[GameData.Res.WOOD] += GameData.BUILDINGS[GameData.TOWN_CENTER]["cost"][GameData.Res.WOOD]
	for tech: StringName in [&"tool_age", &"bronze_age", &"iron_age"].slice(0, settings.start_age):
		world.complete_tech(player, tech)
	for index: int in GameData.START_VILLAGERS:
		var cell: Vector2i = world.map.nearest_walkable(start + Vector2i(index - 1, 3))
		world.add_unit(GameData.VILLAGER, player, Vector2(cell) + Vector2(0.5, 0.5))
	if owner.is_computer:
		var ai: SimAi = SimAi.new()
		ai.setup(world, player, settings.difficulty, Vector2(start) + Vector2(0.5, 0.5))
		world.ais.append(ai)


## Artifacts and ruins lie well away from all villages.
static func _place_relics(world: SimWorld, starts: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	if starts.size() < 2 or world.settings.victory != MatchSettings.Victory.STANDARD:
		return
	var region: int = world.map.region_at(starts[0] + Vector2i(0, 3))
	var is_anywhere: bool = world.settings.has_islands()
	var placed: int = 0
	for _attempt: int in 400:
		var cell: Vector2i = _random_cell(rng, world.map.size)
		var is_near_start: bool = starts.any(func(start: Vector2i) -> bool: return (cell - start).length_squared() < 16 * 16)
		if is_near_start or (not is_anywhere and world.map.region_at(cell) != region) or not world.map.is_free(Rect2i(cell, Vector2i.ONE * 2)) or not world.map.is_flat(Rect2i(cell, Vector2i.ONE * 2)):
			continue
		if placed % 2 == 0:
			world.add_unit(GameData.ARTIFACT, GameData.NATURE, Vector2(cell) + Vector2(0.5, 0.5))
		else:
			world.add_building(GameData.RUINS, GameData.NATURE, cell, true)
		placed += 1
		if placed >= RELIC_COUNT * 2:
			return


static func _place_fish(world: SimWorld, rng: RandomNumberGenerator) -> void:
	for y: int in world.map.size:
		for x: int in world.map.size:
			if world.map.terrain_at(Vector2i(x, y)) == SimMap.Terrain.WATER and rng.randf() < 0.025:
				world.add_resource(GameData.FISH, Vector2i(x, y))


## Gazelles graze near every start; dangerous animals keep their distance.
static func _place_animals(world: SimWorld, starts: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	var region: int = world.map.region_at(_ground_near(world, starts[0]))
	var direction: Vector2i = [Vector2i(9, 4), Vector2i(-9, 4), Vector2i(4, -9), Vector2i(-4, 9)][rng.randi_range(0, 3)]
	for start: Vector2i in starts:
		_place_herd(world, &"gazelle", start + direction, 5, world.map.region_at(_ground_near(world, start)), rng)
	for kind: StringName in [&"gazelle", &"gazelle", &"gazelle", &"elephant", &"elephant", &"lion", &"lion", &"lion", &"alligator", &"alligator"]:
		var spot: Vector2i = _random_cell(rng, world.map.size)
		if starts.any(func(start: Vector2i) -> bool: return (spot - start).length_squared() < 16 * 16):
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


static func _paint_terrain(world: SimWorld, starts: Array[Vector2i], settings: MatchSettings) -> void:
	var height: FastNoiseLite = _noise(settings.map_seed, 0.022)
	var dryness: FastNoiseLite = _noise(settings.map_seed + 1, 0.035)
	var middle: Vector2 = Vector2.ONE * world.map.size * 0.5
	var dry_from: float = 0.16
	if settings.map_type == MatchSettings.MapType.DESERT:
		dry_from = -0.1
	for y: int in world.map.size:
		for x: int in world.map.size:
			var cell: Vector2i = Vector2i(x, y)
			# 0 in the middle, 1 at the nearest border.
			var outwards: float = maxf(absf(x - middle.x), absf(y - middle.y)) / middle.x
			var level: float = height.get_noise_2d(x, y) + 0.3
			match settings.map_type:
				MatchSettings.MapType.INLAND:
					level += 0.14
				MatchSettings.MapType.DESERT:
					level += 0.4
				MatchSettings.MapType.CONTINENTAL:
					level += 0.2 - maxf(0.0, outwards - 0.8) * 4.0
				MatchSettings.MapType.MEDITERRANEAN:
					level += minf(0.25, Vector2(cell).distance_to(middle) / middle.x * 1.6 - 0.75)
				MatchSettings.MapType.HIGHLAND:
					level += 0.25
				MatchSettings.MapType.LARGE_ISLANDS, MatchSettings.MapType.SMALL_ISLANDS:
					level = _island_level(cell, starts, _island_radius(settings), level)
			var is_near_start: bool = false
			for start: Vector2i in starts:
				is_near_start = is_near_start or (cell - start).length_squared() < (START_CLEARING + 1) * (START_CLEARING + 1)
			var type: int = SimMap.Terrain.GRASS
			if level < 0.0 and not is_near_start:
				type = SimMap.Terrain.WATER
			elif level < 0.06 or dryness.get_noise_2d(x, y) > dry_from:
				type = SimMap.Terrain.DESERT
			world.map.set_terrain(cell, type)


static func _island_radius(settings: MatchSettings) -> float:
	var share: float = 0.17 if settings.map_type == MatchSettings.MapType.SMALL_ISLANDS else 0.25
	# Neighbours need a channel between them.
	var gap: float = CIRCLE[0].distance_to(CIRCLE[8 / settings.teams.size()]) * settings.map_size * 0.36
	return minf(settings.map_size * share, gap * 0.5 - 2.5)


## Land around every start and now and then a small island in between.
static func _island_level(cell: Vector2i, starts: Array[Vector2i], radius: float, noise: float) -> float:
	var distance: float = INF
	for start: Vector2i in starts:
		distance = minf(distance, Vector2(cell).distance_to(start))
	if distance > radius + 5.0:
		return noise - 0.52
	return (radius - distance) / 8.0 + (noise - 0.3) * 1.2


## Plateaus with gentle slopes, away from water and villages.
static func _raise_hills(world: SimWorld, starts: Array[Vector2i], settings: MatchSettings) -> void:
	var map: SimMap = world.map
	var width: int = map.size + 1
	var bumps: FastNoiseLite = _noise(settings.map_seed + 3, 0.045)
	var heights: PackedByteArray = PackedByteArray()
	heights.resize(width * width)
	for y: int in width:
		for x: int in width:
			var is_low: bool = starts.any(func(start: Vector2i) -> bool: return (Vector2i(x, y) - start).length_squared() < HILL_DISTANCE * HILL_DISTANCE)
			for corner: Vector2i in [Vector2i(x, y), Vector2i(x - 1, y), Vector2i(x, y - 1), Vector2i(x - 1, y - 1)]:
				is_low = is_low or not map.in_bounds(corner) or map.terrain_at(corner) == SimMap.Terrain.WATER
			if not is_low:
				heights[y * width + x] = clampi(ceili((bumps.get_noise_2d(x, y) - (-0.05 if settings.map_type == MatchSettings.MapType.HIGHLAND else 0.12)) * 12.0), 0, HILL_HEIGHT)
	# Two sweeps keep every step between neighbours at one or less.
	for y: int in width:
		for x: int in width:
			for offset: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)]:
				_limit_step(heights, width, Vector2i(x, y), offset)
	for y: int in range(width - 1, -1, -1):
		for x: int in range(width - 1, -1, -1):
			for offset: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				_limit_step(heights, width, Vector2i(x, y), offset)
	map.heights = heights


static func _limit_step(heights: PackedByteArray, width: int, corner: Vector2i, offset: Vector2i) -> void:
	var other: Vector2i = corner + offset
	if other.x >= 0 and other.y >= 0 and other.x < width and other.y < width:
		var index: int = corner.y * width + corner.x
		heights[index] = mini(heights[index], heights[other.y * width + other.x] + 1)


## Lays a strip of land so that armies can reach each other.
static func _build_land_bridge(world: SimWorld, from: Vector2i, to: Vector2i) -> void:
	var steps: int = int((to - from).length()) * 2
	for step: int in steps:
		var center: Vector2i = Vector2i(Vector2(from).lerp(Vector2(to), float(step) / steps).round())
		for y: int in range(-2, 3):
			for x: int in range(-2, 3):
				var cell: Vector2i = center + Vector2i(x, y)
				if world.map.in_bounds(cell) and world.map.terrain_at(cell) == SimMap.Terrain.WATER:
					world.map.set_terrain(cell, SimMap.Terrain.DESERT)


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


static func _place_forests(world: SimWorld, starts: Array[Vector2i], rng: RandomNumberGenerator, map_seed: int) -> void:
	var density: FastNoiseLite = _noise(map_seed + 2, 0.06)
	for y: int in world.map.size:
		for x: int in world.map.size:
			var cell: Vector2i = Vector2i(x, y)
			if not world.map.is_walkable(cell) or starts.any(func(start: Vector2i) -> bool: return (cell - start).length_squared() < START_CLEARING * START_CLEARING):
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
