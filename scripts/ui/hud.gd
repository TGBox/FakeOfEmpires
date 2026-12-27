class_name Hud
extends CanvasLayer

## Resource bar, selection details, command buttons and game menu (in German).

const RESOURCE_COLORS: Array[Color] = [Color(0.95, 0.45, 0.4), Color(0.75, 0.55, 0.32), Color(0.8, 0.8, 0.8), Color(1.0, 0.85, 0.3)]
const BUILD_MENU: Array = [
	[&"house", KEY_H], [&"granary", KEY_G], [&"storage_pit", KEY_L], [&"barracks", KEY_K], [&"dock", KEY_O],
	[&"town_center", KEY_Z], [&"market", KEY_M], [&"farm", KEY_F], [&"archery_range", KEY_P], [&"stable", KEY_J],
	[&"small_wall", KEY_U], [&"watch_tower", KEY_T], [&"government_center", KEY_R], [&"temple", KEY_E],
	[&"academy", KEY_Y], [&"siege_workshop", KEY_V], [&"wonder", KEY_N],
]
## Given to units and technologies in order. B, C, H, X and WASD are taken.
const PRODUCTION_KEYS: Array[Key] = [
	KEY_Q, KEY_E, KEY_R, KEY_T, KEY_F, KEY_G, KEY_V, KEY_Z, KEY_U, KEY_I, KEY_O, KEY_P, KEY_J, KEY_K, KEY_L, KEY_M, KEY_N,
]
const COLUMNS: int = 9
const MESSAGE_LINES: int = 6
const MESSAGE_SECONDS: float = 10.0
const AUTOSAVE_SECONDS: float = 300.0

var player_input: PlayerInput
var world: SimWorld

var _is_build_menu_open: bool = false
## Which commands are possible has changed, or the selected things themselves.
var _messages: Array[String] = []
var _needs_rebuild: bool = false
var _needs_refresh: bool = false
var _queue_length: int = 0
var _autosave_time: float = AUTOSAVE_SECONDS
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
@onready var _load_dialog: LoadDialog = $LoadDialog
@onready var _end_screen: EndScreen = $EndScreen
@onready var _tribute_dialog: TributeDialog = $TributeDialog
@onready var _briefing: Briefing = $Briefing
@onready var _goals: Label = $Goals
@onready var _chat: LineEdit = $Chat
@onready var _message_label: Label = $Messages
@onready var _countdowns: Label = $Countdowns


func setup(new_input: PlayerInput) -> void:
	player_input = new_input
	world = player_input.world
	_minimap.setup(player_input.view, player_input.camera)
	_minimap.ordered.connect(player_input.move_selected_to)
	for type: int in GameData.RESOURCE_COUNT:
		var label: Label = Label.new()
		label.custom_minimum_size.x = 118.0
		label.add_theme_color_override("font_color", RESOURCE_COLORS[type])
		_stock_row.add_child(label)
		_stock_labels.append(label)
	player_input.selection_changed.connect(_on_selection_changed)
	world.notice.connect(_on_notice)
	world.building_completed.connect(func(_building: SimBuilding) -> void: _needs_rebuild = true)
	world.entity_removed.connect(func(entity: SimEntity) -> void: _needs_rebuild = _needs_rebuild or entity is SimBuilding)
	world.entity_changed.connect(func(entity: SimEntity) -> void: _needs_refresh = _needs_refresh or entity.id in player_input.selection)
	world.tech_completed.connect(_on_tech_completed)
	_commands.columns = COLUMNS
	GameManager.pause_toggled.connect(func(_paused: bool) -> void: _update_status())
	GameManager.speed_changed.connect(func(_speed: float) -> void: _update_status())
	_menu_button.pressed.connect(func() -> void: _show_menu(true))
	$Menu/Box/Help.text = Texts.HELP
	$Menu/Box/Resume.pressed.connect(func() -> void: _show_menu(false))
	$Menu/Box/Files/Save.pressed.connect(func() -> void:
		_save_as(SaveStore.new_name(world))
		_show_menu(false))
	$Menu/Box/Files/Load.pressed.connect(func() -> void:
		_menu.hide()
		_load_dialog.open())
	_load_dialog.closed.connect(func() -> void: _show_menu(true))
	$Menu/Box/Restart.pressed.connect(GameManager.restart_match)
	$Menu/Box/Leave/MainMenu.pressed.connect(GameManager.open_menu)
	world.player_defeated.connect(_on_player_defeated)
	world.match_finished.connect(_on_match_finished)
	world.countdown_started.connect(_on_countdown_started)
	$Menu/Box/Leave/Quit.pressed.connect(func() -> void: get_tree().quit())
	$Menu/Box/Goals.visible = not world.goals.is_empty()
	$Menu/Box/Goals.pressed.connect(func() -> void:
		_menu.hide()
		_briefing.open(world))
	if GameManager.is_testing():
		$Menu/Box/Leave/MainMenu.text = "Zum Karteneditor"
		$EndScreen/Box/Buttons/Menu.text = "Zum Karteneditor"
	if world.settings.title != "":
		$Menu/Box/Restart.text = "Neu beginnen"
	world.goal_changed.connect(_on_goal_changed)
	NetworkManager.message.connect(_on_message)
	_chat.text_submitted.connect(func(text: String) -> void:
		_say(text)
		_close_chat())
	_chat.placeholder_text = "Nachricht an alle" if NetworkManager.is_playing else "Nachricht"
	if NetworkManager.is_playing:
		$Menu/Box/Restart.hide()
		$Menu/Box/Files/Load.hide()
		$EndScreen/Box/Buttons/Again.hide()
	_menu.hide()
	_notice.hide()
	if world.tick_count == 0 and world.settings.title != "":
		_briefing.open.call_deferred(world)
	_update_status()
	_on_selection_changed()


func _process(delta: float) -> void:
	if world == null:
		return
	var player: SimPlayer = world.players[PlayerInput.local_player]
	for type: int in GameData.RESOURCE_COUNT:
		_stock_labels[type].text = "%s: %d" % [Texts.RESOURCES[type], player.stock[type]]
	_population.text = "Bevölkerung: %d/%d" % [player.population, player.population_limit()]
	_notice_time -= delta
	_notice.visible = _notice_time > 0.0
	_countdowns.text = _countdown_text()
	_goals.text = _goals_text()
	if not GameManager.is_paused and world.winner_team < 0:
		_autosave_time -= delta
		if _autosave_time <= 0.0:
			_autosave_time = AUTOSAVE_SECONDS
			SaveStore.save(world, SaveStore.AUTOSAVE)
	if _needs_refresh:
		_show_selection()
	elif _needs_rebuild:
		_rebuild_commands()
	for button: Button in _button_costs:
		button.modulate = Color.WHITE if player.can_afford(_button_costs[button]) else Color(0.55, 0.5, 0.5)
	_update_details()


func _update_status() -> void:
	var speed: String = ("%.1f" % GameManager.speed()).replace(".", ",")
	_status.text = "%s   (%s)" % [Texts.AGES[world.players[PlayerInput.local_player].age], "Pause" if GameManager.is_paused else "Tempo " + speed]


func _save_as(name: String) -> void:
	_announce("Gespeichert: %s" % name if SaveStore.save(world, name) else "Das Speichern ist fehlgeschlagen.")


func _quickload() -> void:
	var saved: SimWorld = SaveStore.load_world(SaveStore.QUICKSAVE)
	if saved == null:
		_announce("Es gibt noch keine Schnellspeicherung.")
	else:
		GameManager.continue_match(saved)


func _countdown_text() -> String:
	var lines: PackedStringArray = []
	for reason: StringName in world.countdowns:
		var seconds: int = world.countdowns[reason]
		lines.append("%s (%s): noch %d:%02d" % [Texts.COUNTDOWNS[reason], _team_name(world.countdown_teams[reason]), seconds / 60, seconds % 60])
	return "\n".join(lines)


func _team_name(team: int) -> String:
	var names: PackedStringArray = []
	for player: int in world.players.size():
		if world.players[player].team == team:
			names.append(Texts.player_name(player))
	return " und ".join(names)


func _goals_text() -> String:
	var lines: PackedStringArray = []
	for goal: Dictionary in world.goals:
		lines.append(("✔ " if goal.get("is_met", false) else "•  ") + Texts.goal(world, goal))
	return "\n".join(lines)


func _on_goal_changed(index: int) -> void:
	if world.goals[index]["is_met"]:
		_announce("Ziel erreicht: %s" % Texts.goal(world, world.goals[index]))
		AudioManager.play(&"research_done")


func _on_countdown_started(reason: StringName, team: int) -> void:
	_announce("%s: In 15 Minuten gewinnt diese Seite: %s" % [Texts.COUNTDOWNS[reason], _team_name(team)])


func _on_player_defeated(player: int) -> void:
	if player != PlayerInput.local_player:
		_announce("%s ist besiegt." % Texts.player_name(player))
	elif world.winner_team < 0:
		_end_screen.open(world, false, &"defeat")


func _on_match_finished(team: int, reason: StringName) -> void:
	_end_screen.open(world, team == world.players[PlayerInput.local_player].team, reason)


func _show_menu(is_open: bool) -> void:
	_menu.visible = is_open
	GameManager.set_paused(is_open)


func _on_notice(player: int, key: StringName) -> void:
	if player == PlayerInput.local_player:
		_announce(Texts.NOTICES[key])


func _announce(text: String) -> void:
	_notice.text = text
	_notice_time = 3.0


func _on_tech_completed(player: int, tech: StringName) -> void:
	if player != PlayerInput.local_player:
		return
	_needs_rebuild = true
	if GameData.TECHS[tech]["effects"].any(func(effect: Dictionary) -> bool: return effect.has("advance")):
		_announce("Du hast die %s erreicht!" % Texts.name_of(tech))
		_update_status()
	else:
		_announce("Erforscht: %s" % Texts.name_of(tech))


# --- keyboard ---------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo or key.ctrl_pressed or key.alt_pressed:
		return
	if key.keycode == KEY_ESCAPE:
		_on_escape()
	elif key.keycode == KEY_F3 and not _menu.visible:
		GameManager.toggle_pause()
	elif key.keycode == KEY_F5:
		_save_as(SaveStore.QUICKSAVE)
	elif key.keycode == KEY_F9 and not NetworkManager.is_playing:
		_quickload()
	elif key.keycode in [KEY_KP_ADD, KEY_PLUS, KEY_EQUAL]:
		GameManager.change_speed(1)
	elif key.keycode in [KEY_KP_SUBTRACT, KEY_MINUS]:
		GameManager.change_speed(-1)
	elif key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_chat.show()
		_chat.grab_focus()
	elif _hotkeys.has(key.keycode):
		_hotkeys[key.keycode].pressed.emit()
	elif key.keycode == KEY_H:
		player_input.select_town_center()
	else:
		return
	if is_inside_tree():
		# Loading a match has already taken this scene away.
		get_viewport().set_input_as_handled()


## Alone, only the secret words of the original have an effect.
func _say(text: String) -> void:
	if NetworkManager.is_playing:
		NetworkManager.chat(text)
		return
	var code: String = SimCheats.recognise(text)
	if code != "":
		world.issue({"type": SimCheats.COMMAND, "player": PlayerInput.local_player, "code": code})
	if text.strip_edges() != "":
		_on_message("Du: " + text)


func _close_chat() -> void:
	_chat.clear()
	_chat.release_focus()
	_chat.hide()


## The last lines stay on the screen for a while.
func _on_message(text: String) -> void:
	_messages.append(text)
	if _messages.size() > MESSAGE_LINES:
		_messages.pop_front()
	_message_label.text = "\n".join(PackedStringArray(_messages))
	get_tree().create_timer(MESSAGE_SECONDS).timeout.connect(func() -> void:
		_messages.pop_front()
		_message_label.text = "\n".join(PackedStringArray(_messages)))


func _on_escape() -> void:
	if _chat.visible:
		_close_chat()
		return
	if _end_screen.visible:
		return
	if _briefing.visible:
		_briefing.close()
	elif _tribute_dialog.visible:
		_tribute_dialog.hide()
	elif _load_dialog.visible:
		_load_dialog.close()
	elif _menu.visible:
		_show_menu(false)
	elif player_input.placing != &"":
		player_input.cancel_placing()
	elif _is_build_menu_open:
		_open_build_menu(false)
	elif not player_input.selection.is_empty():
		player_input.select([])
	else:
		_show_menu(true)


# --- selection panel --------------------------------------------------------

func _on_selection_changed() -> void:
	_is_build_menu_open = false
	_show_selection()


func _show_selection() -> void:
	_needs_refresh = false
	_rebuild_commands()
	var entity: SimEntity = null
	if not player_input.selection.is_empty():
		entity = world.get_entity(player_input.selection[0])
	_portrait.visible = entity != null
	if entity == null:
		pass
	elif entity is SimUnit:
		_portrait.texture = Icons.unit(entity.kind)
	elif entity is SimBuilding:
		_portrait.texture = Icons.building(entity.kind, world.owner_of(entity).age, world.owner_of(entity).civ)
	elif entity.kind == GameData.CARCASS:
		_portrait.texture = Icons.unit((entity as SimResource).animal)
	elif entity is SimResource:
		_portrait.texture = Icons.whole(WorldView.resource_texture(entity.kind, 0))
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
	_title.text = Texts.name_of(entity.kind)
	if player_input.selection.size() > 1:
		_title.text = "%d × %s" % [player_input.selection.size(), Texts.name_of(entity.kind)]
		_details.text = ""
	elif entity is SimResource:
		var resource: SimResource = entity as SimResource
		_details.text = "%s: %d" % [Texts.RESOURCES[GameData.RESOURCES[resource.kind]["type"]], resource.amount]
	elif entity is SimUnit:
		var unit: SimUnit = entity as SimUnit
		if unit.kind == GameData.ARTIFACT:
			_details.text = _relic_owner(unit)
			return
		_details.text = "Trefferpunkte: %d/%d\n%s" % [ceili(unit.hp), unit.max_hp, _combat_line(unit)]
		if unit.kind == GameData.PRIEST:
			_progress.show()
			_progress.value = unit.faith
		if unit.carry_amount > 0:
			_details.text += "Trägt %s: %d" % [Texts.RESOURCES[unit.carry_type], unit.carry_amount]
		var capacity: int = world.stats_of(unit)["capacity"]
		if capacity > 0:
			_details.text += "An Bord: %d/%d" % [unit.cargo.size(), capacity]
	elif entity is SimBuilding:
		_update_building_details(entity as SimBuilding)


## Attack, armour and range, as far as the unit or building has them.
func _combat_line(entity: SimEntity) -> String:
	var stats: Dictionary = world.stats_of(entity)
	var parts: PackedStringArray = []
	if stats["attack"] > 0:
		parts.append("Angriff %d" % stats["attack"])
	if stats["armor"] > 0 or stats["pierce"] > 0:
		parts.append("Rüstung %d/%d" % [stats["armor"], stats["pierce"]])
	if stats["range"] > 0.0:
		parts.append("Reichweite %d" % stats["range"])
	return "" if parts.is_empty() else "   ".join(parts) + "\n"


func _relic_owner(relic: SimEntity) -> String:
	return "Gehört niemandem" if relic.player < 0 else "Besitzer: %s" % Texts.player_name(relic.player)


func _update_building_details(building: SimBuilding) -> void:
	if building.kind == GameData.RUINS:
		_details.text = _relic_owner(building)
		return
	_details.text = "Trefferpunkte: %d/%d\n%s" % [ceili(building.hp), building.max_hp, _combat_line(building)]
	if building.player != PlayerInput.local_player:
		return
	if building.queue.size() != _queue_length:
		_queue_length = building.queue.size()
		_needs_rebuild = true
	if not building.is_complete:
		_details.text += "Im Bau"
		_progress.show()
		_progress.value = building.progress * 100.0
	elif building.kind == GameData.FARM:
		_details.text += "Nahrung: %d" % building.food
	elif not building.queue.is_empty():
		var item: StringName = building.queue[0]
		var owner: SimPlayer = world.owner_of(building)
		var label: String = Texts.name_of(item if GameData.TECHS.has(item) else owner.current_kind(item))
		_details.text += "%s (%d)" % [label, building.queue.size()]
		_progress.show()
		_progress.value = building.train_progress / world.queue_time(building) * 100.0


# --- command buttons --------------------------------------------------------

func _open_build_menu(is_open: bool) -> void:
	_is_build_menu_open = is_open
	_rebuild_commands()


func _rebuild_commands() -> void:
	_needs_rebuild = false
	for child: Node in _commands.get_children():
		_commands.remove_child(child)
		child.queue_free()
	_hotkeys.clear()
	_button_costs.clear()
	var units: Array[int] = player_input.selected_units()
	if not units.is_empty():
		var has_villager: bool = units.any(func(id: int) -> bool: return world.units[id].kind == GameData.VILLAGER)
		if _is_build_menu_open and has_villager:
			_add_build_commands()
			return
		if has_villager:
			_add_command(Icons.building(GameData.HOUSE), "Bauen", KEY_B, _open_build_menu.bind(true))
		_add_command(null, "Halt", KEY_X, player_input.stop_selected)
		if units.any(func(id: int) -> bool: return world.stats_of(world.units[id])["attack"] > 0 and world.units[id].kind != GameData.VILLAGER):
			_add_command(null, "Stellung", KEY_G, player_input.hold_selected).tooltip_text = "Stellung halten: nicht verfolgen (G)"
		if units.any(func(id: int) -> bool: return world.has_tag(world.units[id], &"trader")):
			_add_trade_commands(world.units[units[0]])
		return
	var building: SimBuilding = player_input.selected_building()
	if building != null and building.is_complete:
		_add_production_commands(building)


## What a trade ship sells for gold.
func _add_trade_commands(ship: SimUnit) -> void:
	var goods: Array = [[GameData.Res.FOOD, KEY_Q], [GameData.Res.WOOD, KEY_E], [GameData.Res.STONE, KEY_R]]
	for entry: Array in goods:
		var type: int = entry[0]
		var button: Button = _add_command(null, Texts.RESOURCES[type], entry[1], player_input.trade_selected.bind(type))
		button.tooltip_text = "%s gegen Gold tauschen (%s)\nRechtsklick auf ein fremdes Dock startet den Handel" % [Texts.RESOURCES[type], OS.get_keycode_string(entry[1])]
		button.add_theme_color_override("font_color", RESOURCE_COLORS[type])
		button.toggle_mode = true
		button.button_pressed = ship.trade_type == type


func _add_build_commands() -> void:
	var player: SimPlayer = world.players[PlayerInput.local_player]
	for entry: Array in BUILD_MENU:
		var kind: StringName = entry[0]
		var data: Dictionary = GameData.BUILDINGS[kind].merged(GameData.BUILDING_DEFAULTS)
		if player.age < data["age"] or player.missing.has(kind):
			continue
		var current: StringName = player.current_kind(kind)
		var missing: String = ""
		if not world.is_building_available(kind, PlayerInput.local_player):
			missing = _missing_for_building(kind, data)
		_add_command(
			Icons.building(current, player.age, player.civ), Texts.name_of(current), entry[1],
			player_input.begin_placing.bind(kind), player.stats(current)["cost"], missing
		)
	_add_command(null, "Zurück", KEY_B, _open_build_menu.bind(false))


func _missing_for_building(kind: StringName, data: Dictionary) -> String:
	if data["requires"] != &"" and not world.players[PlayerInput.local_player].techs.has(data["requires"]):
		return "%s (%s)" % [Texts.name_of(data["requires"]), Texts.name_of(GameData.TECHS[data["requires"]]["at"])]
	if kind == GameData.TOWN_CENTER:
		return Texts.name_of(&"government_center")
	if not world.has_building(GameData.TOWN_CENTER, PlayerInput.local_player):
		return Texts.name_of(GameData.TOWN_CENTER)
	return Texts.name_of(data["needs"])


func _add_production_commands(building: SimBuilding) -> void:
	var player: SimPlayer = world.players[PlayerInput.local_player]
	var keys: Array[Key] = PRODUCTION_KEYS.duplicate()
	for kind: StringName in player.stats(building.kind)["trains"]:
		var data: Dictionary = player.stats(kind)
		if player.age < data["age"] or player.missing.has(kind) or player.missing.has(data["requires"]):
			continue
		var current: StringName = player.current_kind(kind)
		var missing: String = "" if world.is_unit_available(kind, PlayerInput.local_player) else Texts.name_of(data["requires"])
		var key: Key = KEY_C if kind == GameData.VILLAGER else keys.pop_front()
		_add_command(
			Icons.unit(current), "%s ausbilden" % Texts.name_of(current), key,
			player_input.train.bind(kind), player.stats(current)["cost"], missing
		)
	for tech: StringName in GameData.TECHS:
		var data: Dictionary = GameData.TECHS[tech]
		if data["at"] != building.kind or not world.is_tech_visible(tech, PlayerInput.local_player):
			continue
		var missing: String = ""
		if not world.is_tech_available(tech, PlayerInput.local_player):
			missing = _missing_for_tech(data)
		var text: Array = Texts.TECHS[tech]
		var button: Button = _add_command(
			_tech_icon(text[2]), "%s erforschen\n%s" % [text[0], text[1]], keys.pop_front(),
			player_input.research.bind(tech), data["cost"], missing
		)
		_add_badge(button, text[3])
	if building.kind == &"market" and world.players.size() > 1:
		_add_command(null, "Tribut", keys.pop_front(), _tribute_dialog.open.bind(world)).tooltip_text = "Rohstoffe an andere Spieler senden"
	if not building.queue.is_empty():
		_add_command(null, "Abbruch", KEY_X, player_input.cancel_production)


func _missing_for_tech(data: Dictionary) -> String:
	if data.has("also"):
		return Texts.name_of(data["also"])
	var names: PackedStringArray = []
	for kind: StringName in GameData.AGE_BUILDINGS[data["effects"][0]["advance"]]:
		names.append(Texts.name_of(kind))
	return "zwei von: " + ", ".join(names)


## missing: what the player still needs, which greys the button out.
func _add_command(icon: Texture2D, text: String, key: Key, action: Callable, cost: Array = [], missing: String = "") -> Button:
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2(64.0, 58.0)
	button.focus_mode = Control.FOCUS_NONE
	button.expand_icon = true
	button.icon = icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if icon == null:
		button.text = text
		button.add_theme_font_size_override("font_size", 12)
	button.tooltip_text = "%s (%s)" % [text, OS.get_keycode_string(key)] if "\n" not in text else text.replace("\n", " (%s)\n" % OS.get_keycode_string(key))
	if not cost.is_empty():
		button.tooltip_text += "\n" + Texts.cost(cost)
	var hint: Label = Label.new()
	hint.text = OS.get_keycode_string(key)
	hint.position = Vector2(5.0, 1.0)
	hint.add_theme_font_size_override("font_size", 11)
	button.add_child(hint)
	_commands.add_child(button)
	if missing != "":
		button.tooltip_text += "\nBenötigt: " + missing
		button.modulate = Color(0.42, 0.4, 0.4)
		button.pressed.connect(_announce.bind("Benötigt: " + missing))
	else:
		button.pressed.connect(action)
		if not cost.is_empty():
			_button_costs[button] = cost
	_hotkeys[key] = button
	return button


func _add_badge(button: Button, text: String) -> void:
	var badge: Label = Label.new()
	badge.text = text
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_outline_color", Color.BLACK)
	badge.add_theme_constant_override("outline_size", 5)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.position = Vector2(2.0, 41.0)
	badge.size = Vector2(58.0, 14.0)
	button.add_child(badge)


func _tech_icon(path: String) -> Texture2D:
	if path.begins_with("units/"):
		return Icons.unit(StringName(path.trim_prefix("units/")))
	return Icons.whole(load(WorldView.SPRITES + path + ".png"))


## The unit as it stands on the map, without its shadow and the space around it.
