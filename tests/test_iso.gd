extends RefCounted

## Unit tests for the isometric projection.


func test_round_trip() -> bool:
	var tile: Vector2 = Vector2(12.25, 40.5)
	return Iso.to_tile(Iso.to_screen(tile)).is_equal_approx(tile)


func test_axes_point_down_right_and_down_left() -> bool:
	return Iso.to_screen(Vector2(1, 0)) == Vector2(32, 16) and Iso.to_screen(Vector2(0, 1)) == Vector2(-32, 16)


func test_direction_rows() -> bool:
	return (
		UnitSprites.direction_row(Vector2(1, 0)) == 0
		and UnitSprites.direction_row(Vector2(0, 1)) == 2
		and UnitSprites.direction_row(Vector2(-1, 0)) == 4
		and UnitSprites.direction_row(Vector2(1, -1)) == 7
	)
