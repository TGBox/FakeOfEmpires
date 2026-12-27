class_name SimUnit
extends SimEntity

enum Order { NONE, MOVE, GATHER, BUILD, DELIVER, ATTACK, CONVERT, HEAL, BOARD, UNLOAD, TRADE }
enum Phase { IDLE, WALKING, WORKING, RETURNING, FIGHTING }

const NO_CELL: Vector2i = Vector2i(-1, -1)

var position: Vector2 = Vector2.ZERO
var previous_position: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2(1.0, 1.0)
var layer: int = GameData.Layer.LAND

var order: Order = Order.NONE
var phase: Phase = Phase.IDLE
var target_id: int = 0
## Kind of source being gathered, so a new one is found when it runs out.
var gather_kind: StringName = &""
var last_source: Vector2i = NO_CELL

## Kind of source the carried goods came from; decides where they can be stored.
var carry_kind: StringName = &""
var carry_type: int = -1
var carry_amount: int = 0
var work_progress: float = 0.0

var destination: Vector2 = Vector2.ZERO
var path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var is_waiting_for_path: bool = false
## Tile next to the target that this unit has reserved for working.
var slot: Vector2i = NO_CELL
var retries: int = 0
## Stands its ground: fights only what is within reach and never follows.
var is_holding: bool = false

## Docks of a trade route and the resource that is sold.
var trade_home: int = 0
var trade_goal: int = 0
var trade_type: int = GameData.Res.WOOD

## Seconds until the next strike, shot or chant.
var cooldown: float = 0.0
var faith: float = 100.0
var chants: int = 0
## Units aboard a transport ship.
var cargo: Array[SimUnit] = []


func cell() -> Vector2i:
	return Vector2i(position.floor())


func is_idle() -> bool:
	return order == Order.NONE
