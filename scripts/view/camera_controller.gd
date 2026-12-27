class_name CameraController
extends Camera2D

## Scrolls with keys, screen edges or the middle mouse button; the wheel zooms.

const SCROLL_SPEED: float = 900.0
const EDGE: float = 6.0
const ZOOM_MIN: float = 0.6
const ZOOM_MAX: float = 2.0

var map_size: int = 0
var is_edge_scroll_enabled: bool = true
var _is_mouse_inside: bool = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_ENTER:
		_is_mouse_inside = true
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_is_mouse_inside = false


func _process(delta: float) -> void:
	var direction: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if is_edge_scroll_enabled and _is_mouse_inside and get_window().has_focus():
		var mouse: Vector2 = get_viewport().get_mouse_position()
		var area: Vector2 = get_viewport_rect().size
		direction.x += float(mouse.x >= area.x - EDGE) - float(mouse.x <= EDGE)
		direction.y += float(mouse.y >= area.y - EDGE) - float(mouse.y <= EDGE)
	if direction != Vector2.ZERO:
		move_to(position + direction.limit_length(1.0) * SCROLL_SPEED * delta / zoom.x)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		move_to(position - (event as InputEventMouseMotion).relative / zoom.x)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / 1.1)


func _zoom_by(factor: float) -> void:
	zoom = Vector2.ONE * clampf(zoom.x * factor, ZOOM_MIN, ZOOM_MAX)


## Centres the view on a point, but never outside the map.
func move_to(point: Vector2) -> void:
	var tile: Vector2 = Iso.to_tile(point).clamp(Vector2.ZERO, Vector2.ONE * map_size)
	position = Iso.to_screen(tile)
