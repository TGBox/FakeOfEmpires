extends Node2D

## Map editor: paints terrain, hills, resources, units and buildings, and
## turns the result into a scenario that can be tested right away.

enum Tool { TERRAIN, RAISE, LOWER, PUT, ERASE, PICK }

const VIEW_SCENE: PackedScene = preload("res://scenes/world_view.tscn")
const BRUSHES: Array[int] = [1, 3, 5, 9]
const UNDO_STEPS: int = 30
const REFRESH_SECONDS: float = 0.1
const TERRAIN_NAMES: Array[String] = ["Gras", "Wüste", "Wasser"]
const CATEGORIES: Array[String] = ["Gelände", "Natur", "Einheiten", "Gebäude"]

var _world: SimWorld
var _view: WorldView
var _tool: Tool = Tool.TERRAIN
var _terrain: int = SimMap.Terrain.GRASS
var _kind: StringName = &""
var _player: int = 0
var _brush: int = 3
var _undo: Array[PackedByteArray] = []
var _is_painting: bool = false
## Level the current stroke raises or lowers the ground to.
var _level: int = 0
var _last_cell: Vector2i = SimUnit.NO_CELL
var _mouse: Vector2 = Vector2.ZERO
var _is_ground_dirty: bool = false
var _refresh_wait: float = 0.0
## Goal that still needs a click on the map.
var _open_goal: Dictionary = {}
var _overwrite: String = ""
var _name: String = ""

var _new_map: NewMapDialog = NewMapDialog.new()
var _roster: RosterDialog = RosterDialog.new()
var _mission: MissionDialog = MissionDialog.new()

@onready var _camera: CameraController = $Camera
@onready var _overlay: Node2D = $Overlay
@onready var _minimap: Minimap = $Interface/Bottom/Row/Minimap
@onready var _palette: HFlowContainer = $Interface/Bottom/Row/Scroll/Palette
@onready var _players: OptionButton = $Interface/Bottom/Row/Options/Player
@onready var _status: Label = $Interface/Top/Row/Status
@onready var _load_dialog: LoadDialog = $Interface/LoadDialog


func _ready() -> void:
	_overlay.draw.connect(_draw_overlay)
	_build_buttons()
	for dialog: EditorDialog in [_new_map, _roster, _mission]:
		dialog.theme = $Interface/Top.theme
		$Interface.add_child(dialog)
	_new_map.created.connect(func(world: SimWorld) -> void:
		_undo.clear()
		_name = ""
		_show_world(world, true))
	_roster.closed.connect(func() -> void: _show_world(ScenarioBuilder.rebuild(_world, true), false))
	_mission.pick_requested.connect(func(goal: Dictionary) -> void:
		_open_goal = goal
		_say("Klicke auf %s." % ("den Zielort" if goal["type"] == &"reach" else "das, was beschützt werden soll")))
	_load_dialog.chosen.connect(_load)
	var world: SimWorld = null
	if not GameManager.edited_world.is_empty():
		world = SimSave.from_data(GameManager.edited_world)
	_show_world(world if world != null else ScenarioBuilder.blank(MatchSettings.SIZES[0], SimMap.Terrain.GRASS, 2), true)
	_show_category(0)


# --- interface --------------------------------------------------------------

func _build_buttons() -> void:
	var top: HBoxContainer = $Interface/Top/Row/Buttons
	for entry: Array in [
		["Neu", _new_map.show], ["Laden", func() -> void: _load_dialog.open()], ["Speichern", _save], ["Spieler", func() -> void: _roster.open(_world.settings)],
		["Auftrag", func() -> void: _mission.open(_world)], ["Rückgängig", _undo_last], ["Testen", _test],
	]:
		top.add_child(EditorDialog.make_button(entry[0], entry[1]))
	$Interface/Top/Row/Menu.pressed.connect(func() -> void:
		GameManager.edited_world = SimSave.to_data(_world)
		GameManager.open_menu())
	for index: int in CATEGORIES.size():
		$Interface/Bottom/Row/Categories.add_child(EditorDialog.make_button(CATEGORIES[index], _show_category.bind(index)))
	var brushes: OptionButton = $Interface/Bottom/Row/Options/Brush
	for size: int in BRUSHES:
		brushes.add_item("Pinsel %d×%d" % [size, size])
	brushes.select(BRUSHES.find(_brush))
	brushes.item_selected.connect(func(index: int) -> void: _brush = BRUSHES[index])
	_players.item_selected.connect(func(index: int) -> void: _player = index)
	$Interface/Bottom/Row/Options/Erase.pressed.connect(func() -> void:
		_tool = Tool.ERASE
		_say("Löschen. Die rechte Maustaste löscht immer."))


func _show_category(category: int) -> void:
	for child: Node in _palette.get_children():
		child.queue_free()
	match category:
		0:
			for type: int in TERRAIN_NAMES.size():
				_add_tool(TERRAIN_NAMES[type], load(WorldView.SPRITES + "terrain/%s.png" % ["grass", "desert", "water"][type]), Tool.TERRAIN, &"", type)
			_add_tool("Boden anheben", null, Tool.RAISE)
			_add_tool("Boden senken", null, Tool.LOWER)
		1:
			for kind: StringName in [GameData.TREE, GameData.BERRIES, GameData.GOLD_MINE, GameData.STONE_MINE, GameData.FISH]:
				_add_tool(Texts.name_of(kind), Icons.whole(WorldView.resource_texture(kind, 0)), Tool.PUT, kind)
			for kind: StringName in MapEditing.NATURAL:
				_add_tool(Texts.name_of(kind), Icons.unit(kind), Tool.PUT, kind)
			_add_tool(Texts.name_of(GameData.RUINS), Icons.building(GameData.RUINS), Tool.PUT, GameData.RUINS)
		2:
			for kind: StringName in GameData.UNITS:
				if not kind in MapEditing.NATURAL:
					_add_tool(Texts.name_of(kind), Icons.unit(kind), Tool.PUT, kind)
		3:
			for kind: StringName in GameData.BUILDINGS:
				if kind != GameData.RUINS:
					_add_tool(Texts.name_of(kind), Icons.building(kind), Tool.PUT, kind)


func _add_tool(text: String, icon: Texture2D, tool: Tool, kind: StringName = &"", terrain: int = 0) -> void:
	var button: Button = EditorDialog.make_button("" if icon != null else text, func() -> void:
		_tool = tool
		_kind = kind
		_terrain = terrain
		_say(text))
	button.icon = icon
	button.expand_icon = true
	button.tooltip_text = text
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(54.0 if icon != null else 130.0, 54.0)
	_palette.add_child(button)


func _say(text: String) -> void:
	_status.text = text


func _is_dialog_open() -> bool:
	return _new_map.visible or _roster.visible or _mission.visible or _load_dialog.visible


# --- map --------------------------------------------------------------------

func _show_world(world: SimWorld, is_new: bool) -> void:
	_world = world
	if _view != null:
		_view.queue_free()
	_view = VIEW_SCENE.instantiate()
	add_child(_view)
	move_child(_view, 0)
	_view.setup(_world)
	_camera.map_size = _world.map.size
	_minimap.setup(_view, _camera)
	_players.clear()
	for index: int in _world.players.size():
		_players.add_item("Spieler %d (%s)" % [index + 1, Texts.civ_name(_world.settings.roster[index]["civ"])])
	_player = mini(_player, _world.players.size() - 1)
	_players.select(_player)
	if is_new:
		_camera.move_to(Iso.to_screen(Vector2.ONE * _world.map.size * 0.5))


func _process(delta: float) -> void:
	_view.refresh(1.0, delta)
	_overlay.queue_redraw()
	_refresh_wait -= delta
	if _is_ground_dirty and _refresh_wait <= 0.0:
		_is_ground_dirty = false
		_refresh_wait = REFRESH_SECONDS
		_view.refresh_ground()
		_minimap.refresh_ground()


func _cell_at(point: Vector2) -> Vector2i:
	return Vector2i(Iso.to_tile(get_canvas_transform().affine_inverse() * point).floor())


## Buildings are placed around the mouse, everything else right at it.
func _anchor(cell: Vector2i) -> Vector2i:
	if _tool == Tool.PUT and GameData.BUILDINGS.has(_kind):
		return cell - SimWorld.building_rect(_kind, cell).size / 2
	return cell


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position
	if _is_dialog_open():
		if event.is_action_pressed("ui_cancel"):
			_new_map.hide()
			_mission.hide()
			_load_dialog.hide()
			if _roster.visible:
				_roster.close()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_Z and event.ctrl_pressed:
		_undo_last()
	elif event.is_action_pressed("ui_cancel"):
		_open_goal = {}
		_say("")
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_is_painting = event.pressed
		if event.pressed:
			_begin_stroke(event.button_index == MOUSE_BUTTON_RIGHT)
	elif event is InputEventMouseMotion and _is_painting:
		_stroke(event.button_mask & MOUSE_BUTTON_MASK_RIGHT != 0)


func _begin_stroke(is_erasing: bool) -> void:
	var cell: Vector2i = _cell_at(_mouse)
	if not _world.map.in_bounds(cell):
		_is_painting = false
		return
	if not _open_goal.is_empty():
		_is_painting = false
		_finish_goal(cell)
		return
	_remember()
	_last_cell = SimUnit.NO_CELL
	_level = roundi(_world.map.height_at(Vector2(cell) + Vector2(0.5, 0.5))) + (1 if _tool == Tool.RAISE else -1)
	_stroke(is_erasing)


func _stroke(is_erasing: bool) -> void:
	var cell: Vector2i = _cell_at(_mouse)
	if cell == _last_cell or not _world.map.in_bounds(cell):
		return
	_last_cell = cell
	var rect: Rect2i = MapEditing.brush_rect(_world.map, cell, _brush)
	if is_erasing:
		MapEditing.erase(_world, rect)
		_drop_lost_goals()
		return
	match _tool:
		Tool.TERRAIN:
			MapEditing.paint(_world, rect, _terrain)
			_is_ground_dirty = true
		Tool.RAISE, Tool.LOWER:
			if MapEditing.set_level(_world, rect, _level, _tool == Tool.RAISE):
				_is_ground_dirty = true
			else:
				_say("Hier sind Gebäude oder Wasser im Weg.")
		Tool.PUT:
			_put(cell, rect)
		Tool.ERASE:
			MapEditing.erase(_world, rect)
	_drop_lost_goals()


## Resources fill the whole brush, forests with a few gaps.
func _put(cell: Vector2i, rect: Rect2i) -> void:
	if not GameData.RESOURCES.has(_kind):
		MapEditing.put(_world, _kind, _player, _anchor(cell))
		return
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if _brush == 1 or randf() < 0.75:
				MapEditing.put(_world, _kind, _player, Vector2i(x, y))


func _drop_lost_goals() -> void:
	for goal: Dictionary in _world.goals.duplicate():
		if goal.has("id") and _world.get_entity(goal["id"]) == null:
			_world.goals.erase(goal)


func _finish_goal(cell: Vector2i) -> void:
	if _open_goal["type"] == &"reach":
		_open_goal["spot"] = Vector2(cell) + Vector2(0.5, 0.5)
	else:
		var entity: SimEntity = _world.get_entity(MapEditing.entity_at(_world, cell))
		if entity == null or entity is SimResource:
			_say("Hier steht nichts, was beschützt werden kann.")
			return
		_open_goal["id"] = entity.id
		_open_goal["kind"] = entity.kind
	_world.goals.append(_open_goal)
	_open_goal = {}
	_say("")
	_mission.open(_world)


# --- undo and files ---------------------------------------------------------

func _remember() -> void:
	_undo.append(var_to_bytes(SimSave.to_data(_world)))
	if _undo.size() > UNDO_STEPS:
		_undo.pop_front()


func _undo_last() -> void:
	if not _undo.is_empty():
		_show_world(SimSave.from_data(bytes_to_var(_undo.pop_back())), false)


func _save() -> void:
	var title: String = _world.settings.title.strip_edges()
	if title == "":
		_mission.open(_world)
		_say("Gib dem Szenario zuerst einen Titel.")
		return
	if title != _name and title != _overwrite and title in SaveStore.list(SaveStore.SCENARIOS):
		_overwrite = title
		_say("„%s“ gibt es schon. Klicke noch einmal, um es zu ersetzen." % title)
		return
	_overwrite = ""
	if SaveStore.save(_world, title, SaveStore.SCENARIOS):
		_name = title
		_say("Gespeichert: %s" % title)
	else:
		_say("Speichern fehlgeschlagen.")


func _load(name: String) -> void:
	var world: SimWorld = SaveStore.load_world(name, SaveStore.SCENARIOS)
	_load_dialog.hide()
	if world == null:
		_say("Die Datei lässt sich nicht lesen.")
		return
	_undo.clear()
	_name = name
	_show_world(world, true)


func _test() -> void:
	var problem: String = ScenarioBuilder.problem(_world)
	if problem == "":
		GameManager.test_scenario(_world)
	else:
		_say(problem)


# --- overlay ----------------------------------------------------------------

func _draw_overlay() -> void:
	var cell: Vector2i = _cell_at(_mouse)
	if not _world.map.in_bounds(cell):
		return
	var rect: Rect2i = MapEditing.brush_rect(_world.map, cell, _brush)
	var is_possible: bool = true
	if not _open_goal.is_empty():
		rect = Rect2i(cell, Vector2i.ONE)
	elif _tool == Tool.PUT and not GameData.RESOURCES.has(_kind):
		rect = SimWorld.building_rect(_kind, _anchor(cell)) if GameData.BUILDINGS.has(_kind) else Rect2i(cell, Vector2i.ONE)
		is_possible = MapEditing.can_put(_world, _kind, _anchor(cell))
	var outline: PackedVector2Array = Iso.outline(Rect2(rect))
	var color: Color = Color(0.4, 1.0, 0.4) if is_possible else Color(1.0, 0.3, 0.2)
	_overlay.draw_colored_polygon(outline, Color(color, 0.25))
	outline.append(outline[0])
	_overlay.draw_polyline(outline, color, 2.0)
