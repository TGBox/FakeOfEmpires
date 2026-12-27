class_name SimMap
extends RefCounted

## Tile grid with terrain, occupancy, pathfinding and reachability regions.
## Land units and ships each have their own layer of walkable tiles.

enum Terrain { GRASS, DESERT, WATER }

const NEIGHBOURS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var size: int
var terrain: PackedByteArray = PackedByteArray()
## Elevation of every tile corner, so there is one more per row than tiles.
## Neighbouring corners never differ by more than one step.
var heights: PackedByteArray = PackedByteArray()
## Entity id standing on each tile, 0 when free.
var occupant: PackedInt32Array = PackedInt32Array()

## 1 where the occupant can be walked over, such as farms and carcasses.
var _is_passable: PackedByteArray = PackedByteArray()
var _grids: Array[AStarGrid2D] = []
var _regions: Array[PackedInt32Array] = []
var _regions_dirty: Array[bool] = [true, true]


func _init(map_size: int) -> void:
	size = map_size
	terrain.resize(size * size)
	heights.resize((size + 1) * (size + 1))
	occupant.resize(size * size)
	_is_passable.resize(size * size)
	for layer: int in 2:
		var grid: AStarGrid2D = AStarGrid2D.new()
		grid.region = Rect2i(0, 0, size, size)
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.update()
		_grids.append(grid)
		var regions: PackedInt32Array = PackedInt32Array()
		regions.resize(size * size)
		_regions.append(regions)
	_grids[GameData.Layer.WATER].fill_solid_region(_grids[0].region, true)


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size and cell.y < size


func index(cell: Vector2i) -> int:
	return cell.y * size + cell.x


func is_walkable(cell: Vector2i, layer: int = 0) -> bool:
	return in_bounds(cell) and not _grids[layer].is_point_solid(cell)


func terrain_at(cell: Vector2i) -> int:
	return terrain[index(cell)]


## Elevation in steps at any point of the map.
func height_at(point: Vector2) -> float:
	var x: int = clampi(floori(point.x), 0, size - 1)
	var y: int = clampi(floori(point.y), 0, size - 1)
	var row: int = y * (size + 1) + x
	var a: int = heights[row]
	var b: int = heights[row + 1]
	var c: int = heights[row + size + 1]
	var d: int = heights[row + size + 2]
	if a == b and b == c and c == d:
		return a
	var inside: Vector2 = (point - Vector2(x, y)).clamp(Vector2.ZERO, Vector2.ONE)
	return lerpf(lerpf(a, b, inside.x), lerpf(c, d, inside.x), inside.y)


func is_flat(rect: Rect2i) -> bool:
	var level: int = heights[rect.position.y * (size + 1) + rect.position.x]
	for y: int in range(rect.position.y, rect.end.y + 1):
		for x: int in range(rect.position.x, rect.end.x + 1):
			if heights[y * (size + 1) + x] != level:
				return false
	return true


func occupant_at(cell: Vector2i) -> int:
	return occupant[index(cell)] if in_bounds(cell) else 0


func set_terrain(cell: Vector2i, type: int) -> void:
	terrain[index(cell)] = type
	_refresh_cell(cell)


func occupy(rect: Rect2i, id: int, is_passable: bool = false) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			occupant[y * size + x] = id
			_is_passable[y * size + x] = int(is_passable)
			_refresh_cell(Vector2i(x, y))


func _refresh_cell(cell: Vector2i) -> void:
	var position: int = index(cell)
	var is_blocked: bool = occupant[position] != 0 and _is_passable[position] == 0
	var is_water: bool = terrain[position] == Terrain.WATER
	for layer: int in 2:
		var is_solid: bool = is_blocked or is_water != (layer == GameData.Layer.WATER)
		if _grids[layer].is_point_solid(cell) != is_solid:
			_grids[layer].set_point_solid(cell, is_solid)
			if is_solid or not _join_region(cell, layer):
				_regions_dirty[layer] = true


## Cheap update for a tile that became free, for example after felling a tree.
## Fails when the tile connects two regions or stands alone.
func _join_region(cell: Vector2i, layer: int) -> bool:
	if _regions_dirty[layer]:
		return false
	var label: int = 0
	for offset: Vector2i in NEIGHBOURS:
		var neighbour: int = _regions[layer][index(cell + offset)] if in_bounds(cell + offset) else 0
		if neighbour != 0 and label != 0 and neighbour != label:
			return false
		label = maxi(label, neighbour)
	_regions[layer][index(cell)] = label
	return label != 0


## True when every tile of the rectangle is free ground of that layer.
func is_free(rect: Rect2i, layer: int = 0) -> bool:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if not is_walkable(Vector2i(x, y), layer) or occupant[y * size + x] != 0:
				return false
	return true


## Label shared by all tiles that can reach each other; 0 for blocked tiles.
func region_at(cell: Vector2i, layer: int = 0) -> int:
	if _regions_dirty[layer]:
		_rebuild_regions(layer)
	return _regions[layer][index(cell)] if in_bounds(cell) else 0


func region_size(region: int, layer: int) -> int:
	return _regions[layer].count(region)


func _rebuild_regions(layer: int) -> void:
	_regions_dirty[layer] = false
	# -1 marks open tiles without a label yet.
	var regions: PackedInt32Array = PackedInt32Array()
	regions.resize(size * size)
	for position: int in size * size:
		var is_open: bool = (terrain[position] == Terrain.WATER) == (layer == GameData.Layer.WATER)
		if is_open and (occupant[position] == 0 or _is_passable[position] == 1):
			regions[position] = -1
	var label: int = 0
	var stack: PackedInt32Array = PackedInt32Array()
	var last: int = size - 1
	for start: int in size * size:
		if regions[start] != -1:
			continue
		label += 1
		regions[start] = label
		stack.append(start)
		while not stack.is_empty():
			var current: int = stack[-1]
			stack.resize(stack.size() - 1)
			var x: int = current % size
			if x < last and regions[current + 1] == -1:
				regions[current + 1] = label
				stack.append(current + 1)
			if x > 0 and regions[current - 1] == -1:
				regions[current - 1] = label
				stack.append(current - 1)
			if current + size < size * size and regions[current + size] == -1:
				regions[current + size] = label
				stack.append(current + size)
			if current >= size and regions[current - size] == -1:
				regions[current - size] = label
				stack.append(current - size)
	_regions[layer] = regions


## Closest walkable tile in growing rings, optionally limited to one region.
func nearest_walkable(cell: Vector2i, region: int = 0, layer: int = 0, max_radius: int = 24) -> Vector2i:
	for radius: int in max_radius + 1:
		var best: Vector2i = Vector2i(-1, -1)
		var best_distance: int = 1 << 30
		for candidate: Vector2i in ring(Rect2i(cell, Vector2i.ONE), radius):
			if not is_walkable(candidate, layer) or (region != 0 and region_at(candidate, layer) != region):
				continue
			var distance: int = (candidate - cell).length_squared()
			if distance < best_distance:
				best_distance = distance
				best = candidate
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## Tiles forming the outline at the given distance around a rectangle.
static func ring(rect: Rect2i, radius: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var outer: Rect2i = rect.grow(radius)
	for x: int in range(outer.position.x, outer.end.x):
		cells.append(Vector2i(x, outer.position.y))
		if outer.size.y > 1:
			cells.append(Vector2i(x, outer.end.y - 1))
	for y: int in range(outer.position.y + 1, outer.end.y - 1):
		cells.append(Vector2i(outer.position.x, y))
		if outer.size.x > 1:
			cells.append(Vector2i(outer.end.x - 1, y))
	return cells


## Waypoints from a position to a target, without needless grid corners.
func find_path(from: Vector2, to: Vector2, layer: int = 0) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var start: Vector2i = Vector2i(from.floor())
	if not is_walkable(start, layer):
		start = nearest_walkable(start, 0, layer)
		if start.x < 0:
			return result
		from = Vector2(start) + Vector2(0.5, 0.5)
		result.append(from)
	var goal: Vector2i = Vector2i(to.floor())
	var region: int = region_at(start, layer)
	if region_at(goal, layer) != region:
		goal = nearest_walkable(goal, region, layer)
		if goal.x < 0:
			return result
		to = Vector2(goal) + Vector2(0.5, 0.5)
	if is_line_clear(from, to, layer):
		result.append(to)
		return result
	var cells: Array[Vector2i] = _grids[layer].get_id_path(start, goal)
	var anchor: Vector2 = from
	for position: int in range(1, cells.size()):
		var next: Vector2 = to if position == cells.size() - 1 else Vector2(cells[position]) + Vector2(0.5, 0.5)
		if not is_line_clear(anchor, next, layer):
			anchor = Vector2(cells[position - 1]) + Vector2(0.5, 0.5)
			result.append(anchor)
	result.append(to)
	return result


## Walks all tiles touched by a line; corners between two tiles need both free.
func is_line_clear(from: Vector2, to: Vector2, layer: int = 0) -> bool:
	var cell: Vector2i = Vector2i(from.floor())
	var goal: Vector2i = Vector2i(to.floor())
	var delta: Vector2 = to - from
	var step: Vector2i = Vector2i(signi(goal.x - cell.x), signi(goal.y - cell.y))
	var span: Vector2 = Vector2(
		absf(1.0 / delta.x) if delta.x != 0.0 else INF,
		absf(1.0 / delta.y) if delta.y != 0.0 else INF
	)
	var next: Vector2 = Vector2(
		((cell.x + 1 - from.x) if step.x > 0 else (from.x - cell.x)) * span.x if step.x != 0 else INF,
		((cell.y + 1 - from.y) if step.y > 0 else (from.y - cell.y)) * span.y if step.y != 0 else INF
	)
	if not is_walkable(cell, layer):
		return false
	var remaining: int = absi(goal.x - cell.x) + absi(goal.y - cell.y)
	while remaining > 0:
		if absf(next.x - next.y) < 0.0001 and step.x != 0 and step.y != 0 and remaining >= 2:
			if not is_walkable(cell + Vector2i(step.x, 0), layer) or not is_walkable(cell + Vector2i(0, step.y), layer):
				return false
			cell += step
			next += span
			remaining -= 2
		elif next.x < next.y:
			cell.x += step.x
			next.x += span.x
			remaining -= 1
		else:
			cell.y += step.y
			next.y += span.y
			remaining -= 1
		if not is_walkable(cell, layer):
			return false
	return cell == goal
