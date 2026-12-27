class_name SimResource
extends SimEntity

var cell: Vector2i = Vector2i.ZERO
var amount: int = 0
## Carcasses only: animal it came from and how fast the meat rots.
var animal: StringName = &""
var decay: float = 0.0
var decay_progress: float = 0.0
