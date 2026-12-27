class_name SimVision
extends RefCounted

## What one player has discovered and can see at the moment.

enum { HIDDEN, EXPLORED, VISIBLE }

const UPDATE_TICKS: int = 5

var size: int = 0
## HIDDEN, EXPLORED or VISIBLE for every tile.
var state: PackedByteArray = PackedByteArray()
var version: int = 0
## Sees everything all the time.
var is_unlimited: bool = false

## Half width of a circle per row, by radius.
static var _spans: Dictionary[int, PackedInt32Array] = {}


func setup(map_size: int, is_revealed: bool) -> void:
	size = map_size
	state.resize(size * size)
	state.fill(EXPLORED if is_revealed else HIDDEN)


func explore_all() -> void:
	for index: int in state.size():
		state[index] = maxi(state[index], EXPLORED)
	version += 1


func is_visible(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size and cell.y < size and state[cell.y * size + cell.x] == VISIBLE


func is_explored(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size and cell.y < size and state[cell.y * size + cell.x] != HIDDEN


func can_see(entity: SimEntity) -> bool:
	if entity is SimUnit:
		return is_visible((entity as SimUnit).cell())
	if entity is SimResource:
		return is_explored((entity as SimResource).cell)
	var rect: Rect2i = (entity as SimBuilding).rect
	for corner: Vector2i in [rect.position, rect.end - Vector2i.ONE, Vector2i(rect.position.x, rect.end.y - 1), Vector2i(rect.end.x - 1, rect.position.y)]:
		if is_visible(corner):
			return true
	return false


## Looks around for all units and buildings of the given players.
func update(world: SimWorld, players: Array[int]) -> void:
	if is_unlimited:
		state.fill(VISIBLE)
		version += 1
		return
	for index: int in state.size():
		if state[index] == VISIBLE:
			state[index] = EXPLORED
	var done: Dictionary[Vector3i, bool] = {}
	for unit: SimUnit in world.units.values():
		if unit.player in players:
			var cell: Vector2i = unit.cell()
			var key: Vector3i = Vector3i(cell.x, cell.y, roundi(world.stats_of(unit)["los"]))
			if not done.has(key):
				done[key] = true
				_reveal(cell, key.z)
	for building: SimBuilding in world.buildings.values():
		if building.player in players:
			var sight: int = roundi(world.stats_of(building)["los"]) if building.is_complete else 2
			_reveal(building.rect.position + building.rect.size / 2, sight + building.rect.size.x / 2)
	version += 1


func _reveal(center: Vector2i, radius: int) -> void:
	if not _spans.has(radius):
		var spans: PackedInt32Array = PackedInt32Array()
		for row: int in range(-radius, radius + 1):
			spans.append(floori(sqrt((radius + 0.5) * (radius + 0.5) - row * row)))
		_spans[radius] = spans
	var widths: PackedInt32Array = _spans[radius]
	for row: int in range(maxi(-radius, -center.y), mini(radius, size - 1 - center.y) + 1):
		var width: int = widths[row + radius]
		var start: int = (center.y + row) * size
		for index: int in range(start + maxi(0, center.x - width), start + mini(size - 1, center.x + width) + 1):
			state[index] = VISIBLE
