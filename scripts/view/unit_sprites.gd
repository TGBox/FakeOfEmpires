class_name UnitSprites
extends RefCounted

## Layout of the unit sprite sheets, shared by the renderer tool and the game.

const CELL: int = 80
const DIRECTIONS: int = 8
const COLUMNS: int = 33
## Animation name -> (first column, frame count).
const ANIMATIONS: Dictionary[StringName, Vector2i] = {
	&"idle": Vector2i(0, 1),
	&"walk": Vector2i(1, 8),
	&"chop": Vector2i(9, 6),
	&"mine": Vector2i(15, 6),
	&"forage": Vector2i(21, 6),
	&"build": Vector2i(27, 6),
}
const FRAMES_PER_SECOND: float = 9.0


## Maps a movement vector on the map to a sheet row (0 = +x, clockwise on screen).
static func direction_row(facing: Vector2) -> int:
	return posmod(roundi(facing.angle() / (TAU / DIRECTIONS)), DIRECTIONS)


static func region(animation: StringName, frame: int, row: int) -> Rect2:
	var info: Vector2i = ANIMATIONS[animation]
	return Rect2((info.x + frame % info.y) * CELL, row * CELL, CELL, CELL)
