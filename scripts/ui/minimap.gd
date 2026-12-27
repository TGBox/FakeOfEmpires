class_name Minimap
extends Control

## Diamond-shaped overview map. Left click moves the view, right click sends units.

const TERRAIN_COLORS: Array[Color] = [Color(0.33, 0.45, 0.16), Color(0.76, 0.62, 0.38), Color(0.13, 0.33, 0.55)]
const RESOURCE_COLORS: Dictionary = {
	GameData.TREE: Color(0.1, 0.25, 0.08),
	GameData.BERRIES: Color(0.8, 0.2, 0.3),
	GameData.GOLD_MINE: Color(1.0, 0.85, 0.2),
	GameData.STONE_MINE: Color(0.75, 0.75, 0.75),
	GameData.FISH: Color(0.6, 0.8, 0.95),
	GameData.CARCASS: Color(0.6, 0.3, 0.2),
}
const ANIMAL_COLOR: Color = Color(0.6, 0.4, 0.2)
const REFRESH_SECONDS: float = 0.25

var player_input: PlayerInput
var _texture: ImageTexture
var _elapsed: float = REFRESH_SECONDS


func setup(new_input: PlayerInput) -> void:
	player_input = new_input


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= REFRESH_SECONDS:
		_elapsed = 0.0
		_repaint()
	queue_redraw()


func _repaint() -> void:
	var world: SimWorld = player_input.world
	var image: Image = Image.create_empty(world.map.size, world.map.size, false, Image.FORMAT_RGB8)
	for y: int in world.map.size:
		for x: int in world.map.size:
			image.set_pixel(x, y, TERRAIN_COLORS[world.map.terrain[y * world.map.size + x]])
	for resource: SimResource in world.resources.values():
		image.set_pixelv(resource.cell, RESOURCE_COLORS[resource.kind])
	for building: SimBuilding in world.buildings.values():
		image.fill_rect(building.rect, WorldView.PLAYER_COLORS[building.player])
	for unit: SimUnit in world.units.values():
		image.set_pixelv(unit.cell().clamp(Vector2i.ZERO, Vector2i.ONE * (world.map.size - 1)), _unit_color(unit))
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	else:
		_texture.update(image)


func _unit_color(unit: SimUnit) -> Color:
	if unit.player == GameData.NATURE:
		return ANIMAL_COLOR
	return Color.WHITE if unit.player == PlayerInput.PLAYER else WorldView.PLAYER_COLORS[unit.player].lightened(0.35)


## Matrix from map tiles to this control.
func _projection() -> Transform2D:
	var unit: Vector2 = Vector2(size.x, size.y) * 0.5 / player_input.world.map.size
	return Transform2D(Vector2(unit.x, unit.y), Vector2(-unit.x, unit.y), Vector2(size.x * 0.5, 0.0))


func _draw() -> void:
	if _texture == null:
		return
	var projection: Transform2D = _projection()
	draw_set_transform_matrix(projection)
	draw_texture(_texture, Vector2.ZERO)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var camera: CameraController = player_input.camera
	var area: Vector2 = camera.get_viewport_rect().size / camera.zoom
	var corners: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5), Vector2(-0.5, -0.5)]:
		corners.append((projection * Iso.to_tile(camera.position + corner * area)).clamp(Vector2.ZERO, size))
	draw_polyline(corners, Color.WHITE, 1.0)


func _has_point(point: Vector2) -> bool:
	var tile: Vector2 = _projection().affine_inverse() * point
	return Rect2(Vector2.ZERO, Vector2.ONE * player_input.world.map.size).has_point(tile)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var tile: Vector2 = _projection().affine_inverse() * (event as InputEventMouse).position
	if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		player_input.camera.move_to(Iso.to_screen(tile))
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		player_input.move_selected_to(tile)
		accept_event()
