extends Node

## Central autoload: starts, loads and leaves matches, pause state and speed.

signal pause_toggled(paused: bool)
signal speed_changed(speed: float)

## Same steps as in the original game.
const SPEEDS: Array[float] = [1.0, 1.5, 2.0]
const MATCH_SCENE: String = "res://scenes/main.tscn"
const MENU_SCENE: String = "res://scenes/start_menu.tscn"

## Stands for the map in the editor instead of a file.
const TEST: String = "*"
const EDITOR_SCENE: String = "res://scenes/editor.tscn"

## Map the editor shows when it opens, as data of SimSave.
var edited_world: Dictionary = {}
var is_paused: bool = false
var speed_index: int = 0
var settings: MatchSettings = MatchSettings.new()
## A loaded match that the next match scene continues, or null for a new map.
var loaded_world: SimWorld = null
## The match that is being played.
var current_world: SimWorld = null


## Windows pause the match, except when others play along.
func set_paused(paused: bool) -> void:
	if not NetworkManager.is_playing:
		apply_pace(paused, speed_index)


func toggle_pause() -> void:
	if NetworkManager.is_playing:
		NetworkManager.request_pause(not is_paused)
	else:
		set_paused(not is_paused)


func apply_pace(paused: bool, new_speed_index: int) -> void:
	if new_speed_index != speed_index:
		speed_index = clampi(new_speed_index, 0, SPEEDS.size() - 1)
		speed_changed.emit(speed())
	if paused != is_paused:
		is_paused = paused
		pause_toggled.emit(paused)


func speed() -> float:
	return SPEEDS[speed_index]


func change_speed(step: int) -> void:
	var index: int = clampi(speed_index + step, 0, SPEEDS.size() - 1)
	if NetworkManager.is_playing:
		NetworkManager.request_speed(index)
	else:
		apply_pace(is_paused, index)


## Hands a command of the person at this computer to the simulation.
func issue(world: SimWorld, command: Dictionary) -> void:
	if NetworkManager.is_playing:
		NetworkManager.send_command(command)
	else:
		world.issue(command)


func start_match(new_settings: MatchSettings) -> void:
	settings = new_settings
	loaded_world = null
	set_paused(false)
	get_tree().change_scene_to_file(MATCH_SCENE)


## The same settings on a new map.
func restart_match() -> void:
	if settings.campaign != &"":
		start_mission(settings.campaign, settings.mission)
		return
	if is_testing():
		test_scenario(SimSave.from_data(edited_world))
		return
	if settings.scenario != "":
		start_scenario(settings.scenario)
		return
	settings.map_seed = randi()
	start_match(settings)


func start_mission(campaign: StringName, mission: int) -> void:
	continue_match(Campaigns.create_world(campaign, mission))


## False when the file cannot be read.
func start_scenario(name: String) -> bool:
	var world: SimWorld = SaveStore.load_world(name, SaveStore.SCENARIOS)
	if world == null:
		return false
	world = ScenarioBuilder.rebuild(world, false)
	world.settings.scenario = name
	continue_match(world)
	return true


## Plays a map straight from the editor. The end of the match leads back there.
func test_scenario(world: SimWorld) -> void:
	edited_world = SimSave.to_data(world)
	continue_match(ScenarioBuilder.rebuild(world, false))
	settings.scenario = TEST


func is_testing() -> bool:
	return settings.scenario == TEST


func open_editor() -> void:
	set_paused(false)
	get_tree().change_scene_to_file(EDITOR_SCENE)


func continue_match(world: SimWorld) -> void:
	settings = world.settings
	loaded_world = world
	if NetworkManager.is_playing:
		apply_pace(false, speed_index)
	else:
		set_paused(false)
		_replace_people(world)
	get_tree().change_scene_to_file(MATCH_SCENE)


## The other people of a network match are gone; computers play for them.
func go_on_alone() -> void:
	apply_pace(false, speed_index)
	if current_world != null:
		_replace_people(current_world)


func _replace_people(world: SimWorld) -> void:
	for player: int in world.settings.humans:
		if player != world.settings.person:
			world.issue({"type": SimWorld.ABANDON, "player": player})


func open_menu() -> void:
	if NetworkManager.is_active:
		NetworkManager.close()
	set_paused(false)
	if is_testing():
		settings = MatchSettings.new()
		open_editor()
		return
	get_tree().change_scene_to_file(MENU_SCENE)
