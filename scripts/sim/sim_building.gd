class_name SimBuilding
extends SimEntity

var rect: Rect2i
var progress: float = 0.0
var is_complete: bool = false
var queue: Array[StringName] = []
var train_progress: float = 0.0
## Villagers that worked on the building during the current tick.
var builders: int = 0


func center() -> Vector2:
	return Vector2(rect.position) + Vector2(rect.size) * 0.5


func accepts(type: int) -> bool:
	return is_complete and type in GameData.BUILDINGS[kind]["accepts"]
