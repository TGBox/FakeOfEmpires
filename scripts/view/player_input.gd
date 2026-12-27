class_name PlayerInput
extends Node2D

## Turns mouse and keyboard input into selections and simulation commands.

signal selection_changed
## An own unit was sent somewhere with the mouse.
signal ordered(unit: SimUnit)

const DRAG_THRESHOLD: float = 6.0

## Number of the player who sits at this computer.
static var local_player: int = 0

var view: WorldView
var world: SimWorld
var camera: CameraController
var selection: Array[int] = []
## Building currently being placed, empty when none.
var placing: StringName = &""

## First tile of the wall being drawn.
var _wall_start: Vector2i = SimUnit.NO_CELL
var _groups: Dictionary[int, Array] = {}
var _drag_start: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
## Last known mouse position in viewport coordinates.
var _mouse: Vector2 = Vector2.ZERO
var _marker: Vector2 = Vector2.ZERO
var _marker_time: float = 0.0


func setup(new_view: WorldView, new_camera: CameraController) -> void:
	view = new_view
	world = view.world
	camera = new_camera
	world.entity_removed.connect(_on_entity_removed)


func _process(delta: float) -> void:
	_marker_time -= delta
	queue_redraw()


# --- selection --------------------------------------------------------------

func select(ids: Array[int]) -> void:
	selection = ids
	view.selection = ids
	cancel_placing()
	selection_changed.emit()


func _on_entity_removed(entity: SimEntity) -> void:
	if entity.id in selection:
		var remaining: Array[int] = selection.duplicate()
		remaining.erase(entity.id)
		select(remaining)


func selected_units() -> Array[int]:
	var result: Array[int] = []
	for id: int in selection:
		if world.units.has(id) and world.units[id].player == local_player:
			result.append(id)
	return result


## The own building that is selected, or null.
func selected_building() -> SimBuilding:
	if selection.size() != 1 or not world.buildings.has(selection[0]):
		return null
	var building: SimBuilding = world.buildings[selection[0]]
	return building if building.player == local_player else null


func begin_placing(kind: StringName) -> void:
	if not selected_units().is_empty() and world.is_building_available(kind, local_player):
		placing = kind


func cancel_placing() -> void:
	placing = &""
	_wall_start = SimUnit.NO_CELL


func delete_selected() -> void:
	# One at a time, like in the original.
	if not selection.is_empty() and world.get_entity(selection[0]).player == local_player:
		_issue(&"delete", {"target": selection[0]})


func stop_selected() -> void:
	_issue(&"stop", {"units": selected_units()})


func train(kind: StringName) -> void:
	var building: SimBuilding = selected_building()
	if building != null:
		_issue(&"train", {"building": building.id, "kind": kind})


func research(tech: StringName) -> void:
	var building: SimBuilding = selected_building()
	if building != null:
		_issue(&"research", {"building": building.id, "tech": tech})


func cancel_production() -> void:
	var building: SimBuilding = selected_building()
	if building != null:
		_issue(&"cancel", {"building": building.id})


func select_next_idle_villager() -> void:
	var idle: Array[int] = []
	for unit: SimUnit in world.units.values():
		if unit.player == local_player and unit.kind == GameData.VILLAGER and unit.is_idle():
			idle.append(unit.id)
	if idle.is_empty():
		return
	var current: int = selection[0] if selection.size() == 1 else 0
	var next: int = idle[0]
	for id: int in idle:
		if id > current:
			next = id
			break
	select([next])
	camera.move_to(Iso.to_screen(world.units[next].position))


func select_town_center() -> void:
	for building: SimBuilding in world.buildings.values():
		if building.kind == GameData.TOWN_CENTER and building.player == local_player:
			select([building.id])
			camera.move_to(Iso.to_screen(building.center()))
			return


func _issue(type: StringName, data: Dictionary) -> void:
	data["type"] = type
	data["player"] = local_player
	GameManager.issue(world, data)


# --- input ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position


func _mouse_in_world() -> Vector2:
	return get_canvas_transform().affine_inverse() * _mouse


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_button(event as InputEventMouseButton)
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event as InputEventKey)


func _handle_button(event: InputEventMouseButton) -> void:
	var point: Vector2 = _mouse_in_world()
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and placing == GameData.SMALL_WALL:
			_wall_start = _placement_cell(point)
		elif not event.pressed and _wall_start != SimUnit.NO_CELL:
			_place(point, event.shift_pressed)
			_wall_start = SimUnit.NO_CELL
		elif event.pressed and placing != &"":
			_place(point, event.shift_pressed)
		elif event.pressed:
			_drag_start = point
			_is_dragging = true
			if event.double_click:
				_select_same_kind(point)
				_is_dragging = false
		elif _is_dragging:
			_is_dragging = false
			_finish_selection(point, event.shift_pressed or event.ctrl_pressed)
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if placing != &"":
			cancel_placing()
		else:
			_order(point)


func _finish_selection(point: Vector2, is_adding: bool) -> void:
	var picked: Array[int] = []
	if point.distance_to(_drag_start) * camera.zoom.x > DRAG_THRESHOLD:
		picked = view.units_in_rect(Rect2(_drag_start, point - _drag_start).abs(), local_player)
	else:
		var id: int = view.pick(point)
		if id != 0:
			picked = [id]
	if is_adding and not selected_units().is_empty():
		var combined: Array[int] = selected_units()
		for id: int in picked:
			if not world.units.has(id):
				continue
			if id in combined and picked.size() == 1:
				combined.erase(id)
			elif id not in combined:
				combined.append(id)
		picked = combined
	select(picked)


func _select_same_kind(point: Vector2) -> void:
	var unit: SimUnit = world.units.get(view.pick(point))
	if unit == null or unit.player != local_player:
		return
	var area: Vector2 = get_viewport_rect().size / camera.zoom
	var result: Array[int] = []
	for id: int in view.units_in_rect(Rect2(camera.position - area * 0.5, area), local_player):
		if world.units[id].kind == unit.kind:
			result.append(id)
	select(result)


func _order(point: Vector2) -> void:
	var ids: Array[int] = selected_units()
	if ids.is_empty():
		return
	ordered.emit(world.units[ids[0]])
	var target: SimEntity = world.get_entity(view.pick(point))
	_marker = point
	_marker_time = 0.4
	var helpers: Array[int] = []
	var walkers: Array[int] = []
	for id: int in ids:
		var unit: SimUnit = world.units[id]
		# Priests in an army follow it when they cannot convert the target.
		var is_useless: bool = ids.size() > 1 and unit.kind == GameData.PRIEST and target != null and world.is_hostile(local_player, target.player) and not SimCombat.can_convert(world, unit, target)
		if world.can_interact(unit, target) and not is_useless:
			helpers.append(id)
		else:
			walkers.append(id)
	if not helpers.is_empty():
		_issue(&"interact", {"units": helpers, "target": target.id})
	if not walkers.is_empty() and (helpers.is_empty() or target.player != local_player):
		_issue(&"move", {"units": walkers, "position": Iso.to_tile(point)})


func move_selected_to(tile: Vector2) -> void:
	_issue(&"move", {"units": selected_units(), "position": tile})


func hold_selected() -> void:
	_issue(&"hold", {"units": selected_units()})


func trade_selected(type: int) -> void:
	_issue(&"goods", {"units": selected_units(), "resource": type})


func _place(point: Vector2, is_repeating: bool) -> void:
	var cells: Array[Vector2i] = _cells_to_build(point)
	_issue(&"build", {"units": selected_units(), "kind": placing, "cells": cells})
	if not is_repeating and cells.any(func(cell: Vector2i) -> bool: return can_build_at(cell)):
		placing = &""


## One tile for most buildings, a straight line of tiles for walls.
func _cells_to_build(point: Vector2) -> Array[Vector2i]:
	var end: Vector2i = _placement_cell(point)
	if _wall_start == SimUnit.NO_CELL:
		return [end]
	var result: Array[Vector2i] = []
	var steps: int = maxi(absi(end.x - _wall_start.x), absi(end.y - _wall_start.y))
	for step: int in steps + 1:
		result.append(Vector2i((Vector2(_wall_start).lerp(Vector2(end), float(step) / maxi(steps, 1))).round()))
	return result


func can_build_at(cell: Vector2i) -> bool:
	return world.can_place(placing, cell) and world.is_known_ground(local_player, placing, cell)


func _placement_cell(point: Vector2) -> Vector2i:
	var size: float = SimWorld.building_rect(placing, Vector2i.ZERO).size.x
	return Vector2i((Iso.to_tile(point) - Vector2.ONE * (size - 1.0) * 0.5).floor())


func _handle_key(event: InputEventKey) -> void:
	if event.keycode >= KEY_0 and event.keycode <= KEY_9:
		if event.ctrl_pressed:
			_groups[event.keycode] = selected_units()
		elif _groups.has(event.keycode):
			var alive: Array[int] = []
			for id: int in _groups[event.keycode]:
				if world.units.has(id):
					alive.append(id)
			select(alive)
		return
	match event.keycode:
		KEY_DELETE:
			delete_selected()
		KEY_PERIOD:
			select_next_idle_villager()


# --- drawing ----------------------------------------------------------------

func _draw() -> void:
	var mouse: Vector2 = _mouse_in_world()
	if _is_dragging and mouse.distance_to(_drag_start) * camera.zoom.x > DRAG_THRESHOLD:
		draw_rect(Rect2(_drag_start, mouse - _drag_start).abs(), Color.WHITE, false, 1.5 / camera.zoom.x)
	if placing != &"":
		var owner: SimPlayer = world.players[local_player]
		var texture: Texture2D = WorldView.building_texture(owner.current_kind(placing), owner.age, owner.civ)
		for cell: Vector2i in _cells_to_build(mouse):
			var rect: Rect2 = Rect2(SimWorld.building_rect(placing, cell))
			var tint: Color = Color(0.4, 1.0, 0.4) if can_build_at(cell) else Color(1.0, 0.3, 0.25)
			draw_colored_polygon(Iso.outline(rect), Color(tint, 0.3))
			draw_texture(texture, Iso.to_screen(rect.get_center()) - texture.get_size() * 0.5, Color(tint, 0.65))
	if _marker_time > 0.0:
		var arm: float = 4.0 + _marker_time * 16.0
		for direction: Vector2 in [Vector2(1, 0.5), Vector2(-1, 0.5), Vector2(1, -0.5), Vector2(-1, -0.5)]:
			draw_line(_marker + direction * arm, _marker + direction * (arm + 7.0), Color(1.0, 0.25, 0.15), 2.5)
