extends RefCounted

## Unit tests for occupancy, reachability and pathfinding.


func _map_with_wall(gap: int) -> SimMap:
	var map: SimMap = SimMap.new(12)
	for y: int in 12:
		if y != gap:
			map.occupy(Rect2i(6, y, 1, 1), 99)
	return map


func test_regions_split_and_merge() -> bool:
	var map: SimMap = _map_with_wall(-1)
	var is_split: bool = map.region_at(Vector2i(1, 1)) != map.region_at(Vector2i(10, 1))
	map.occupy(Rect2i(6, 4, 1, 1), 0)
	return is_split and map.region_at(Vector2i(1, 1)) == map.region_at(Vector2i(10, 1))


func test_path_uses_gap_and_stays_on_free_tiles() -> bool:
	var map: SimMap = _map_with_wall(10)
	var position: Vector2 = Vector2(2.5, 2.5)
	var goal: Vector2 = Vector2(9.5, 2.5)
	for point: Vector2 in map.find_path(position, goal):
		if not map.is_line_clear(position, point):
			return false
		position = point
	return position == goal


func test_path_to_unreachable_goal_ends_on_own_side() -> bool:
	var map: SimMap = _map_with_wall(-1)
	var path: PackedVector2Array = map.find_path(Vector2(2.5, 2.5), Vector2(9.5, 2.5))
	return not path.is_empty() and path[-1].x < 6.0


func test_line_may_not_cut_corners() -> bool:
	var map: SimMap = SimMap.new(4)
	map.occupy(Rect2i(1, 0, 1, 1), 99)
	return not map.is_line_clear(Vector2(0.5, 0.5), Vector2(1.5, 1.5)) and map.is_line_clear(Vector2(0.5, 1.5), Vector2(3.5, 1.5))


func test_water_blocks() -> bool:
	var map: SimMap = SimMap.new(4)
	map.set_terrain(Vector2i(1, 1), SimMap.Terrain.WATER)
	return not map.is_walkable(Vector2i(1, 1)) and not map.is_free(Rect2i(0, 0, 2, 2))
