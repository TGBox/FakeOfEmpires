class_name UnitSprites
extends RefCounted

## Layout of the unit sprite sheets, shared by the renderer tool and the game.
## Every sheet has one row per direction and one block of columns per animation.

const DIRECTIONS: int = 8
## Height of the feet inside a cell, from the top.
const GROUND_LINE: float = 0.68
const FRAMES_PER_SECOND: float = 9.0

## Animation name -> (first column, frame count).
const VILLAGER_ANIMATIONS: Dictionary[StringName, Vector2i] = {
	&"idle": Vector2i(0, 1),
	&"walk": Vector2i(1, 8),
	&"chop": Vector2i(9, 6),
	&"mine": Vector2i(15, 6),
	&"forage": Vector2i(21, 6),
	&"build": Vector2i(27, 6),
	&"hunt": Vector2i(33, 6),
	&"farm": Vector2i(39, 6),
	&"attack": Vector2i(45, 6),
	&"dead": Vector2i(51, 1),
}
const ANIMATIONS: Dictionary[StringName, Vector2i] = {
	&"idle": Vector2i(0, 1),
	&"walk": Vector2i(1, 8),
	&"attack": Vector2i(9, 6),
	&"dead": Vector2i(15, 1),
}

const FOOT_CELL: int = 80
## Frame size of everything that is larger than a person on foot.
const CELLS: Dictionary[StringName, int] = {
	&"scout": 112, &"cavalry": 112, &"heavy_cavalry": 112, &"cataphract": 112,
	&"horse_archer": 112, &"heavy_horse_archer": 112, &"chariot": 128, &"chariot_archer": 128,
	&"war_elephant": 144, &"elephant_archer": 144, &"elephant": 128,
	&"stone_thrower": 128, &"catapult": 128, &"heavy_catapult": 128, &"ballista": 112, &"helepolis": 112,
	&"fishing_boat": 144, &"fishing_ship": 144, &"light_transport": 176, &"trade_boat": 176, &"merchant_ship": 176, &"heavy_transport": 176,
	&"scout_ship": 176, &"war_galley": 176, &"trireme": 176, &"catapult_trireme": 176, &"juggernaut": 176,
}


static func cell_size(kind: StringName) -> int:
	return CELLS.get(kind, FOOT_CELL)


## Moves a centred frame so that the feet stand on the sprite's position.
static func ground_offset(kind: StringName) -> Vector2:
	return Vector2(0.0, -roundf((GROUND_LINE - 0.5) * cell_size(kind)))


static func animations(kind: StringName) -> Dictionary[StringName, Vector2i]:
	return VILLAGER_ANIMATIONS if kind == GameData.VILLAGER else ANIMATIONS


static func column_count(kind: StringName) -> int:
	return 52 if kind == GameData.VILLAGER else 16


## Maps a movement vector on the map to a sheet row (0 = +x, clockwise on screen).
static func direction_row(facing: Vector2) -> int:
	return posmod(roundi(facing.angle() / (TAU / DIRECTIONS)), DIRECTIONS)


static func region(kind: StringName, animation: StringName, frame: int, row: int) -> Rect2:
	var cell: int = cell_size(kind)
	var info: Vector2i = animations(kind)[animation]
	return Rect2((info.x + posmod(frame, info.y)) * cell, row * cell, cell, cell)
