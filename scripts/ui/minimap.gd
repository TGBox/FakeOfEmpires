class_name Minimap
extends Control

## Diamond-shaped overview map. Left click moves the view, right click sends units.

signal ordered(tile: Vector2)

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
const RELIC_COLOR: Color = Color(1.0, 0.3, 1.0)
const REFRESH_SECONDS: float = 0.25

var view: WorldView
var camera: CameraController
var _ground: Image
var _fog: Control = null
var _frame: Control
var _texture: ImageTexture
var _elapsed: float = REFRESH_SECONDS


func setup(new_view: WorldView, new_camera: CameraController) -> void:
	view = new_view
	camera = new_camera
	_ground = null
	_texture = null
	_elapsed = REFRESH_SECONDS
	if _frame != null:
		return
	if view.vision != null:
		_fog = Control.new()
		_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fog.show_behind_parent = false
		_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fog.material = WorldView.fog_material(view.fog_texture)
		_fog.draw.connect(_draw_fog)
		add_child(_fog)
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.draw.connect(_draw_frame)
	add_child(_frame)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= REFRESH_SECONDS:
		_elapsed = 0.0
		_repaint()
		queue_redraw()
		if _fog != null:
			_fog.queue_redraw()
	_frame.queue_redraw()


func _repaint() -> void:
	var world: SimWorld = view.world
	if _ground == null:
		_ground = Image.create_empty(world.map.size, world.map.size, false, Image.FORMAT_RGB8)
		for y: int in world.map.size:
			for x: int in world.map.size:
				_ground.set_pixel(x, y, TERRAIN_COLORS[world.map.terrain[y * world.map.size + x]])
	var image: Image = _ground.duplicate()
	for resource: SimResource in world.resources.values():
		image.set_pixelv(resource.cell, RESOURCE_COLORS[resource.kind])
	for building: SimBuilding in world.buildings.values():
		if view.is_shown(building.id):
			image.fill_rect(building.rect, WorldView.PLAYER_COLORS[building.player] if building.player >= 0 else RELIC_COLOR)
	for unit: SimUnit in world.units.values():
		if view.is_shown(unit.id):
			image.set_pixelv(unit.cell().clamp(Vector2i.ZERO, Vector2i.ONE * (world.map.size - 1)), _unit_color(unit))
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	else:
		_texture.update(image)


func _unit_color(unit: SimUnit) -> Color:
	if unit.kind == GameData.ARTIFACT and unit.player != PlayerInput.local_player:
		return RELIC_COLOR
	if unit.player == GameData.NATURE:
		return ANIMAL_COLOR
	return Color.WHITE if unit.player == PlayerInput.local_player else WorldView.PLAYER_COLORS[unit.player].lightened(0.35)


## Call this after the terrain has changed.
func refresh_ground() -> void:
	_ground = null


## Matrix from map tiles to this control.
func _projection() -> Transform2D:
	var unit: Vector2 = Vector2(size.x, size.y) * 0.5 / view.world.map.size
	return Transform2D(Vector2(unit.x, unit.y), Vector2(-unit.x, unit.y), Vector2(size.x * 0.5, 0.0))


func _draw() -> void:
	if _texture == null:
		return
	draw_set_transform_matrix(_projection())
	draw_texture(_texture, Vector2.ZERO)


func _draw_fog() -> void:
	_fog.draw_set_transform_matrix(_projection())
	_fog.draw_texture(view.fog_texture, Vector2.ZERO)


## Outline of the part that is visible on the screen.
func _draw_frame() -> void:
	var projection: Transform2D = _projection()
	var area: Vector2 = camera.get_viewport_rect().size / camera.zoom
	var corners: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5), Vector2(-0.5, -0.5)]:
		corners.append((projection * Iso.to_tile(camera.position + corner * area)).clamp(Vector2.ZERO, size))
	for goal: Dictionary in view.world.goals:
		if goal["type"] == &"reach" and not goal.get("is_met", false):
			_frame.draw_circle(projection * (goal["spot"] as Vector2), 4.0, Color(1.0, 0.8, 0.2))
	_frame.draw_polyline(corners, Color.WHITE, 1.0)


func _has_point(point: Vector2) -> bool:
	var tile: Vector2 = _projection().affine_inverse() * point
	return Rect2(Vector2.ZERO, Vector2.ONE * view.world.map.size).has_point(tile)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var tile: Vector2 = _projection().affine_inverse() * (event as InputEventMouse).position
	if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		camera.move_to(Iso.to_screen(tile))
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		ordered.emit(tile)
		accept_event()
