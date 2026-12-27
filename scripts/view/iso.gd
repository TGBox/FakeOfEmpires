class_name Iso
extends RefCounted

## Conversion between map tiles and the 2:1 isometric projection. Hills lift
## everything that stands on them.

const TILE: Vector2 = Vector2(64.0, 32.0)
## Pixels per step of elevation.
const STEP: float = 16.0
const SEARCH_STEPS: int = 12

## Map whose hills are taken into account, or null for flat ground.
static var ground: SimMap = null


## Position without elevation. Also the depth by which sprites are sorted.
static func to_flat(tile: Vector2) -> Vector2:
	return Vector2((tile.x - tile.y) * TILE.x * 0.5, (tile.x + tile.y) * TILE.y * 0.5)


static func from_flat(screen: Vector2) -> Vector2:
	var a: float = screen.x / TILE.x
	var b: float = screen.y / TILE.y
	return Vector2(b + a, b - a)


## Pixels by which the ground is raised.
static func lift(tile: Vector2) -> float:
	return 0.0 if ground == null else ground.height_at(tile) * STEP


static func to_screen(tile: Vector2) -> Vector2:
	return to_flat(tile) - Vector2(0.0, lift(tile))


static func to_tile(screen: Vector2) -> Vector2:
	var tile: Vector2 = from_flat(screen)
	if ground == null:
		return tile
	# The slope is always gentler than the view, so this closes in on the spot.
	for _step: int in SEARCH_STEPS:
		tile = from_flat(screen + Vector2(0.0, lift(tile)))
	return tile


## Corner points of a tile rectangle on screen.
static func outline(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		to_screen(rect.position),
		to_screen(Vector2(rect.end.x, rect.position.y)),
		to_screen(rect.end),
		to_screen(Vector2(rect.position.x, rect.end.y)),
	])
