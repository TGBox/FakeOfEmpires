class_name Hud
extends CanvasLayer

## Resource bar, selection details, command buttons and game menu (in German).

const NAMES: Dictionary = {
	GameData.VILLAGER: "Dorfbewohner",
	GameData.HOUSE: "Haus",
	GameData.TOWN_CENTER: "Dorfzentrum",
	GameData.GRANARY: "Getreidespeicher",
	GameData.STORAGE_PIT: "Lagergrube",
	GameData.TREE: "Baum",
	GameData.BERRIES: "Beerenstrauch",
	GameData.GOLD_MINE: "Goldmine",
	GameData.STONE_MINE: "Steinbruch",
}
const RESOURCE_NAMES: Array[String] = ["Nahrung", "Holz", "Stein", "Gold"]
const RESOURCE_COLORS: Array[Color] = [Color(0.95, 0.45, 0.4), Color(0.75, 0.55, 0.32), Color(0.8, 0.8, 0.8), Color(1.0, 0.85, 0.3)]
const BUILD_MENU: Array = [
	[GameData.HOUSE, KEY_H], [GameData.GRANARY, KEY_G], [GameData.STORAGE_PIT, KEY_L], [GameData.TOWN_CENTER, KEY_Z],
]
const NOTICES: Dictionary = {
	&"too_expensive": "Nicht genug Rohstoffe.",
	&"blocked": "Hier kann nicht gebaut werden.",
	&"need_houses": "Du brauchst mehr Häuser.",
	&"no_drop_site": "Kein Lagerplatz erreichbar.",
	&"unreachable": "Dieses Ziel ist nicht erreichbar.",
}
const HELP: String = """Linksklick / Rahmen: auswählen
Doppelklick: alle gleichen Einheiten im Bild
Rechtsklick: gehen, sammeln, bauen, abliefern
Pfeiltasten / WASD / Bildschirmrand: scrollen
Mausrad: Zoom
B: Baumenü     C: Dorfbewohner ausbilden
H: Dorfzentrum     Punkt: untätiger Dorfbewohner
Strg+0–9: Gruppe festlegen, 0–9: Gruppe wählen
Entf: Auswahl löschen     + / −: Spieltempo
F3: Pause     F11: Vollbild     Esc: abbrechen / Menü"""

var player_input: PlayerInput
var world: SimWorld

var _is_build_menu_open: bool = false
var _notice_time: float = 0.0
var _stock_labels: Array[Label] = []
var _hotkeys: Dictionary[int, Button] = {}
var _button_costs: Dictionary[Button, Array] = {}

@onready var _stock_row: HBoxContainer = $TopBar/Row/Stock
@onready var _population: Label = $TopBar/Row/Population
@onready var _status: Label = $TopBar/Row/Status
@onready var _menu_button: Button = $TopBar/Row/MenuButton
@onready var _portrait: TextureRect = $BottomBar/Row/Info/Portrait
@onready var _title: Label = $BottomBar/Row/Info/Text/Title
@onready var _details: Label = $BottomBar/Row/Info/Text/Details
@onready var _progress: ProgressBar = $BottomBar/Row/Info/Text/Progress
@onready var _commands: GridContainer = $BottomBar/Row/Commands
@onready var _minimap: Minimap = $BottomBar/Row/Minimap
@onready var _notice: Label = $Notice
@onready var _menu: PanelContainer = $Menu


func setup(new_input: PlayerInput) -> void:
	player_input = new_input
	world = player_input.world
	_minimap.setup(player_input)
	for type: int in GameData.RESOURCE_COUNT:
		var label: Label = Label.new()
		label.custom_minimum_size.x = 118.0
		label.add_theme_color_override("font_color", RESOURCE_COLORS[type])
		_stock_row.add_child(label)
		_stock_labels.append(label)
	player_input.selection_changed.connect(_on_selection_changed)
	world.notice.connect(_on_notice)
	world.building_completed.connect(func(_building: SimBuilding) -> void: _rebuild_commands())
	GameManager.pause_toggled.connect(func(_paused: bool) -> void: _update_status())
	GameManager.speed_changed.connect(func(_speed: float) -> void: _update_status())
	_menu_button.pressed.connect(func() -> void: _show_menu(true))
	$Menu/Box/Help.text = HELP
	$Menu/Box/Resume.pressed.connect(func() -> void: _show_menu(false))
	$Menu/Box/NewMap.pressed.connect(func() -> void: GameManager.start_match(randi(), false))
	$Menu/Box/Nomad.pressed.connect(func() -> void: GameManager.start_match(randi(), true))
	$Menu/Box/Quit.pressed.connect(func() -> void: get_tree().quit())
	_menu.hide()
	_notice.hide()
	_update_status()
	_on_selection_changed()


func _process(delta: float) -> void:
	if world == null:
		return
	var player: SimPlayer = world.players[PlayerInput.PLAYER]
	for type: int in GameData.RESOURCE_COUNT:
		_stock_labels[type].text = "%s: %d" % [RESOURCE_NAMES[type], player.stock[type]]
	_population.text = "Bevölkerung: %d/%d" % [player.population, player.population_limit()]
	_notice_time -= delta
	_notice.visible = _notice_time > 0.0
	for button: Button in _button_costs:
		button.modulate = Color.WHITE if player.can_afford(_button_costs[button]) else Color(0.55, 0.5, 0.5)
	_update_details()


func _update_status() -> void:
	var speed: String = ("%.1f" % GameManager.speed()).replace(".", ",")
	_status.text = "Pause" if GameManager.is_paused else "Steinzeit   (Tempo %s)" % speed


func _show_menu(is_open: bool) -> void:
	_menu.visible = is_open
	GameManager.set_paused(is_open)


func _on_notice(player: int, key: StringName) -> void:
	if player == PlayerInput.PLAYER:
		_notice.text = NOTICES[key]
		_notice_time = 3.0


# --- keyboard ---------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo or key.ctrl_pressed or key.alt_pressed:
		return
	if key.keycode == KEY_ESCAPE:
		_on_escape()
	elif key.keycode == KEY_F3 and not _menu.visible:
		GameManager.set_paused(not GameManager.is_paused)
	elif key.keycode in [KEY_KP_ADD, KEY_PLUS, KEY_EQUAL]:
		GameManager.change_speed(1)
	elif key.keycode in [KEY_KP_SUBTRACT, KEY_MINUS]:
		GameManager.change_speed(-1)
	elif _hotkeys.has(key.keycode):
		_hotkeys[key.keycode].pressed.emit()
	elif key.keycode == KEY_H:
		player_input.select_town_center()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_escape() -> void:
	if _menu.visible:
		_show_menu(false)
	elif player_input.placing != &"":
		player_input.placing = &""
	elif _is_build_menu_open:
		_open_build_menu(false)
	elif not player_input.selection.is_empty():
		player_input.select([])
	else:
		_show_menu(true)


# --- selection panel --------------------------------------------------------

func _on_selection_changed() -> void:
	_is_build_menu_open = false
	_rebuild_commands()
	var entity: SimEntity = null
	if not player_input.selection.is_empty():
		entity = world.get_entity(player_input.selection[0])
	_portrait.visible = entity != null
	if entity is SimUnit:
		_portrait.texture = _unit_icon(entity.kind)
	elif entity is SimBuilding:
		_portrait.texture = _cropped(WorldView.building_texture(entity.kind))
	elif entity is SimResource:
		_portrait.texture = _cropped(WorldView.resource_texture(entity.kind, 0))
	_update_details()


func _update_details() -> void:
	_progress.hide()
	if player_input.selection.is_empty():
		_title.text = ""
		_details.text = ""
		return
	var entity: SimEntity = world.get_entity(player_input.selection[0])
	if entity == null:
		return
	_title.text = NAMES[entity.kind]
	if player_input.selection.size() > 1:
		_title.text = "%d × %s" % [player_input.selection.size(), NAMES[entity.kind]]
		_details.text = ""
	elif entity is SimResource:
		var resource: SimResource = entity as SimResource
		_details.text = "%s: %d" % [RESOURCE_NAMES[GameData.RESOURCES[resource.kind]["type"]], resource.amount]
	elif entity is SimUnit:
		var unit: SimUnit = entity as SimUnit
		_details.text = "Trefferpunkte: %d/%d" % [unit.hp, unit.max_hp]
		if unit.carry_amount > 0:
			_details.text += "\nTrägt %s: %d" % [RESOURCE_NAMES[unit.carry_type], unit.carry_amount]
	elif entity is SimBuilding:
		_update_building_details(entity as SimBuilding)


func _update_building_details(building: SimBuilding) -> void:
	_details.text = "Trefferpunkte: %d/%d" % [building.hp, building.max_hp]
	if not building.is_complete:
		_details.text += "\nIm Bau"
		_progress.show()
		_progress.value = building.progress * 100.0
	elif not building.queue.is_empty():
		var kind: StringName = building.queue[0]
		_details.text += "\nBildet aus: %s (%d)" % [NAMES[kind], building.queue.size()]
		_progress.show()
		_progress.value = building.train_progress / GameData.UNITS[kind]["train_time"] * 100.0


# --- command buttons --------------------------------------------------------

func _open_build_menu(is_open: bool) -> void:
	_is_build_menu_open = is_open
	_rebuild_commands()


func _rebuild_commands() -> void:
	for child: Node in _commands.get_children():
		_commands.remove_child(child)
		child.queue_free()
	_hotkeys.clear()
	_button_costs.clear()
	if not player_input.selected_units().is_empty():
		if _is_build_menu_open:
			for entry: Array in BUILD_MENU:
				var kind: StringName = entry[0]
				if world.is_building_available(kind, PlayerInput.PLAYER):
					var cost: Array = GameData.BUILDINGS[kind]["cost"]
					_add_command(_cropped(WorldView.building_texture(kind)), NAMES[kind], entry[1], player_input.begin_placing.bind(kind), cost)
			_add_command(null, "Zurück", KEY_B, _open_build_menu.bind(false))
		else:
			_add_command(_cropped(WorldView.building_texture(GameData.HOUSE)), "Bauen", KEY_B, _open_build_menu.bind(true))
			_add_command(null, "Halt", KEY_X, player_input.stop_selected)
		return
	var building: SimBuilding = player_input.selected_building()
	if building != null and building.is_complete:
		for kind: StringName in GameData.BUILDINGS[building.kind]["trains"]:
			_add_command(_unit_icon(kind), "%s ausbilden" % NAMES[kind], KEY_C, player_input.train.bind(kind), GameData.UNITS[kind]["cost"])
			_add_command(null, "Abbruch", KEY_X, player_input.cancel_training)


func _add_command(icon: Texture2D, text: String, key: Key, action: Callable, cost: Array = []) -> void:
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2(64.0, 58.0)
	button.focus_mode = Control.FOCUS_NONE
	button.expand_icon = true
	button.icon = icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if icon == null:
		button.text = text
		button.add_theme_font_size_override("font_size", 12)
	button.tooltip_text = "%s (%s)" % [text, OS.get_keycode_string(key)]
	for type: int in cost.size():
		if cost[type] > 0:
			button.tooltip_text += "\n%s: %d" % [RESOURCE_NAMES[type], cost[type]]
	var hint: Label = Label.new()
	hint.text = OS.get_keycode_string(key)
	hint.position = Vector2(5.0, 1.0)
	hint.add_theme_font_size_override("font_size", 11)
	button.add_child(hint)
	button.pressed.connect(action)
	_commands.add_child(button)
	_hotkeys[key] = button
	if not cost.is_empty():
		_button_costs[button] = cost


func _unit_icon(kind: StringName) -> Texture2D:
	var icon: AtlasTexture = AtlasTexture.new()
	icon.atlas = WorldView.unit_texture(kind)
	icon.region = UnitSprites.region(&"idle", 0, 1).grow_individual(-22.0, 0.0, -22.0, -34.0)
	return icon


func _cropped(texture: Texture2D) -> Texture2D:
	var icon: AtlasTexture = AtlasTexture.new()
	icon.atlas = texture
	icon.region = Rect2(player_input.view.image_of(texture).get_used_rect())
	return icon
