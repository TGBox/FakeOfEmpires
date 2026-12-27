class_name SimMap
extends RefCounted

## Tile grid with terrain, occupancy, pathfinding and reachability regions.

enum Terrain { GRASS, DESERT, WATER }

const NEIGHBOURS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var size: int
var terrain: PackedByteArray = PackedByteArray()
## Entity id standing on each tile, 0 when free.
var occupant: PackedInt32Array = PackedInt32Array()

var _grid: AStarGrid2D = AStarGrid2D.new()
var _regions: PackedInt32Array = PackedInt32Array()
var _regions_dirty: bool = true


func _init(map_size: int) -> void:
	size = map_size
	terrain.resize(size * size)
	occupant.resize(size * size)
	_regions.resize(size * size)
	_grid.region = Rect2i(0, 0, size, size)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size and cell.y < size


func index(cell: Vector2i) -> int:
	return cell.y * size + cell.x


func is_walkable(cell: Vector2i) -> bool:
	return in_bounds(cell) and not _grid.is_point_solid(cell)


func terrain_at(cell: Vector2i) -> int:
	return terrain[index(cell)]


func occupant_at(cell: Vector2i) -> int:
	return occupant[index(cell)] if in_bounds(cell) else 0


func set_terrain(cell: Vector2i, type: int) -> void:
	terrain[index(cell)] = type
	_refresh_cell(cell)


func occupy(rect: Rect2i, id: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			occupant[y * size + x] = id
			_refresh_cell(Vector2i(x, y))


func _refresh_cell(cell: Vector2i) -> void:
	_grid.set_point_solid(cell, terrain_at(cell) == Terrain.WATER or occupant[index(cell)] != 0)
	_regions_dirty = true


## True when every tile of the rectangle is free land.
func is_free(rect: Rect2i) -> bool:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if not is_walkable(Vector2i(x, y)):
				return false
	return true


## Label shared by all tiles that can reach each other; 0 for blocked tiles.
func region_at(cell: Vector2i) -> int:
	if _regions_dirty:
		_rebuild_regions()
	return _regions[index(cell)] if in_bounds(cell) else 0


func _rebuild_regions() -> void:
	_regions_dirty = false
	_regions.fill(0)
	var label: int = 0
	var stack: PackedInt32Array = PackedInt32Array()
	var last: int = size - 1
	for start: int in size * size:
		if _regions[start] != 0 or occupant[start] != 0 or terrain[start] == Terrain.WATER:
			continue
		label += 1
		_regions[start] = label
		stack.append(start)
		while not stack.is_empty():
			var current: int = stack[-1]
			stack.resize(stack.size() - 1)
			var x: int = current % size
			if x < last and _is_open(current + 1):
				_regions[current + 1] = label
				stack.append(current + 1)
			if x > 0 and _is_open(current - 1):
				_regions[current - 1] = label
				stack.append(current - 1)
			if current + size < size * size and _is_open(current + size):
				_regions[current + size] = label
				stack.append(current + size)
			if current >= size and _is_open(current - size):
				_regions[current - size] = label
				stack.append(current - size)


func _is_open(position: int) -> bool:
	return _regions[position] == 0 and occupant[position] == 0 and terrain[position] != Terrain.WATER


## Closest walkable tile in growing rings, optionally limited to one region.
func nearest_walkable(cell: Vector2i, region: int = 0, max_radius: int = 24) -> Vector2i:
	for radius: int in max_radius + 1:
		var best: Vector2i = Vector2i(-1, -1)
		var best_distance: int = 1 << 30
		for candidate: Vector2i in ring(Rect2i(cell, Vector2i.ONE), radius):
			if not is_walkable(candidate) or (region != 0 and region_at(candidate) != region):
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
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var start: Vector2i = Vector2i(from.floor())
	if not is_walkable(start):
		start = nearest_walkable(start)
		if start.x < 0:
			return result
		from = Vector2(start) + Vector2(0.5, 0.5)
		result.append(from)
	var goal: Vector2i = Vector2i(to.floor())
	var region: int = region_at(start)
	if region_at(goal) != region:
		goal = nearest_walkable(goal, region)
		if goal.x < 0:
			return result
		to = Vector2(goal) + Vector2(0.5, 0.5)
	if is_line_clear(from, to):
		result.append(to)
		return result
	var cells: Array[Vector2i] = _grid.get_id_path(start, goal)
	var anchor: Vector2 = from
	for position: int in range(1, cells.size()):
		var next: Vector2 = to if position == cells.size() - 1 else Vector2(cells[position]) + Vector2(0.5, 0.5)
		if not is_line_clear(anchor, next):
			anchor = Vector2(cells[position - 1]) + Vector2(0.5, 0.5)
			result.append(anchor)
	result.append(to)
	return result


## Walks all tiles touched by a line; corners between two tiles need both free.
func is_line_clear(from: Vector2, to: Vector2) -> bool:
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
	if not is_walkable(cell):
		return false
	var remaining: int = absi(goal.x - cell.x) + absi(goal.y - cell.y)
	while remaining > 0:
		if absf(next.x - next.y) < 0.0001 and step.x != 0 and step.y != 0 and remaining >= 2:
			if not is_walkable(cell + Vector2i(step.x, 0)) or not is_walkable(cell + Vector2i(0, step.y)):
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
		if not is_walkable(cell):
			return false
	return cell == goal
