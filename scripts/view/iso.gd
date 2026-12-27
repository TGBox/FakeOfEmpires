class_name Iso
extends RefCounted

## Conversion between map tiles and the 2:1 isometric projection.

const TILE: Vector2 = Vector2(64.0, 32.0)


static func to_screen(tile: Vector2) -> Vector2:
	return Vector2((tile.x - tile.y) * TILE.x * 0.5, (tile.x + tile.y) * TILE.y * 0.5)


static func to_tile(screen: Vector2) -> Vector2:
	var a: float = screen.x / TILE.x
	var b: float = screen.y / TILE.y
	return Vector2(b + a, b - a)


## Corner points of a tile rectangle on screen.
static func outline(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		to_screen(rect.position),
		to_screen(Vector2(rect.end.x, rect.position.y)),
		to_screen(rect.end),
		to_screen(Vector2(rect.position.x, rect.end.y)),
	])
