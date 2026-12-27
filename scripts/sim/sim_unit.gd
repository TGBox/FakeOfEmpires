class_name SimUnit
extends SimEntity

enum Order { NONE, MOVE, GATHER, BUILD, DELIVER }
enum Phase { IDLE, WALKING, WORKING, RETURNING }

const NO_CELL: Vector2i = Vector2i(-1, -1)

var position: Vector2 = Vector2.ZERO
var previous_position: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2(1.0, 1.0)

var order: Order = Order.NONE
var phase: Phase = Phase.IDLE
var target_id: int = 0
## Kind of resource being gathered, so a new source is found when one runs out.
var gather_kind: StringName = &""
var last_source: Vector2i = NO_CELL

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


func cell() -> Vector2i:
	return Vector2i(position.floor())


func is_idle() -> bool:
	return order == Order.NONE
