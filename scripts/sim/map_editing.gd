class_name MapEditing
extends RefCounted

## Changes to a map that is not being played yet.

const MAX_HEIGHT: int = 6
const NATURAL: Array[StringName] = [&"artifact", &"gazelle", &"elephant", &"lion", &"alligator"]


## Square of tiles around a cell, cut off at the edge of the map.
static func brush_rect(map: SimMap, center: Vector2i, size: int) -> Rect2i:
	return Rect2i(center - Vector2i.ONE * (size / 2), Vector2i.ONE * size).intersection(Rect2i(Vector2i.ZERO, Vector2i.ONE * map.size))


## Removes whatever cannot stay on the new ground. Water never covers hills.
static func paint(world: SimWorld, rect: Rect2i, type: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var cell: Vector2i = Vector2i(x, y)
			var is_wet: bool = type == SimMap.Terrain.WATER
			if world.map.terrain_at(cell) == type or (is_wet and not _is_low(world.map, cell)):
				continue
			if is_wet != (world.map.terrain_at(cell) == SimMap.Terrain.WATER):
				erase(world, Rect2i(cell, Vector2i.ONE))
			world.map.set_terrain(cell, type)


static func _is_low(map: SimMap, cell: Vector2i) -> bool:
	return map.heights[_corner(map, cell)] == 0 and map.is_flat(Rect2i(cell, Vector2i.ONE))


static func _corner(map: SimMap, corner: Vector2i) -> int:
	return corner.y * (map.size + 1) + corner.x


## Raises or lowers the corners of an area to a level and drags the
## surroundings along. Returns false when a building or water is in the way.
static func set_level(world: SimWorld, rect: Rect2i, level: int, is_raising: bool) -> bool:
	var map: SimMap = world.map
	if not rect.has_area():
		return false
	var before: PackedByteArray = map.heights.duplicate()
	var open: Array[Vector2i] = []
	for y: int in range(rect.position.y, rect.end.y + 1):
		for x: int in range(rect.position.x, rect.end.x + 1):
			var index: int = _corner(map, Vector2i(x, y))
			var target: int = clampi(level, 0, MAX_HEIGHT)
			map.heights[index] = maxi(map.heights[index], target) if is_raising else mini(map.heights[index], target)
			open.append(Vector2i(x, y))
	var bounds: Rect2i = Rect2i(0, 0, map.size + 1, map.size + 1)
	while not open.is_empty():
		var corner: Vector2i = open.pop_back()
		var height: int = map.heights[_corner(map, corner)]
		for y: int in range(-1, 2):
			for x: int in range(-1, 2):
				var other: Vector2i = corner + Vector2i(x, y)
				if not bounds.has_point(other):
					continue
				var index: int = _corner(map, other)
				var wanted: int = clampi(map.heights[index], height - 1, height + 1)
				if wanted != map.heights[index]:
					map.heights[index] = wanted
					open.append(other)
	if _is_ground_valid(world):
		return true
	map.heights = before
	return false


static func _is_ground_valid(world: SimWorld) -> bool:
	for building: SimBuilding in world.buildings.values():
		if building.rect.size.x > 1 and building.kind != GameData.DOCK and not world.map.is_flat(building.rect):
			return false
	for index: int in world.map.terrain.size():
		if world.map.terrain[index] == SimMap.Terrain.WATER and not _is_low(world.map, Vector2i(index % world.map.size, index / world.map.size)):
			return false
	return true


static func can_put(world: SimWorld, kind: StringName, cell: Vector2i) -> bool:
	if not world.map.in_bounds(cell):
		return false
	if GameData.BUILDINGS.has(kind):
		return world.map.in_bounds(SimWorld.building_rect(kind, cell).end - Vector2i.ONE) and world.can_place(kind, cell)
	if GameData.UNITS.has(kind):
		var layer: int = GameData.UNITS[kind].get("layer", GameData.Layer.LAND)
		return world.map.is_walkable(cell, layer) and not world.units.values().any(func(unit: SimUnit) -> bool: return unit.cell() == cell)
	return world.map.is_free(Rect2i(cell, Vector2i.ONE), GameData.Layer.WATER if kind == GameData.FISH else GameData.Layer.LAND)


## Puts something on a tile if there is room.
static func put(world: SimWorld, kind: StringName, player: int, cell: Vector2i) -> bool:
	if not can_put(world, kind, cell):
		return false
	var owner: int = GameData.NATURE if kind in NATURAL or kind == GameData.RUINS else player
	if GameData.BUILDINGS.has(kind):
		world.add_building(kind, owner, cell, true)
	elif GameData.UNITS.has(kind):
		world.add_unit(kind, owner, Vector2(cell) + Vector2(0.5, 0.5))
	else:
		world.add_resource(kind, cell)
	return true


static func erase(world: SimWorld, rect: Rect2i) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			world.remove_entity(world.map.occupant_at(Vector2i(x, y)))
	for unit: SimUnit in world.units.values():
		if rect.has_point(unit.cell()):
			world.remove_entity(unit.id)


## A building, unit or resource on a tile, or 0.
static func entity_at(world: SimWorld, cell: Vector2i) -> int:
	for unit: SimUnit in world.units.values():
		if unit.cell() == cell:
			return unit.id
	return world.map.occupant_at(cell)
