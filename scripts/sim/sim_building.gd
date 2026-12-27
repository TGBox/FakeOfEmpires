class_name SimBuilding
extends SimEntity

var rect: Rect2i
var progress: float = 0.0
var is_complete: bool = false
## Units to train and technologies to research, in order.
var queue: Array[StringName] = []
var train_progress: float = 0.0
## Villagers that worked on the building during the current tick.
var builders: int = 0
var repair_debt: float = 0.0
## Seconds until a tower may shoot again.
var cooldown: float = 0.0
var target_id: int = 0
## Farms only: food left and the villager working here.
var food: int = 0
var farmer_id: int = 0


func center() -> Vector2:
	return Vector2(rect.position) + Vector2(rect.size) * 0.5


func accepts(source_kind: StringName) -> bool:
	return is_complete and source_kind in GameData.BUILDINGS[kind].get("accepts", [])
