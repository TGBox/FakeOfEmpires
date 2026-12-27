extends Node

## Central autoload: starts, loads and leaves matches, pause state and speed.

signal pause_toggled(paused: bool)
signal speed_changed(speed: float)

## Same steps as in the original game.
const SPEEDS: Array[float] = [1.0, 1.5, 2.0]
const MATCH_SCENE: String = "res://scenes/main.tscn"
const MENU_SCENE: String = "res://scenes/start_menu.tscn"

const EDITOR_SCENE: String = "res://scenes/editor.tscn"

var is_paused: bool = false
var speed_index: int = 0
var settings: MatchSettings = MatchSettings.new()
## A loaded match that the next match scene continues, or null for a new map.
var loaded_world: SimWorld = null


func set_paused(paused: bool) -> void:
	if paused != is_paused:
		is_paused = paused
		pause_toggled.emit(paused)


func speed() -> float:
	return SPEEDS[speed_index]


func change_speed(step: int) -> void:
	speed_index = clampi(speed_index + step, 0, SPEEDS.size() - 1)
	speed_changed.emit(speed())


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
	world.settings.scenario = name
	for player: SimPlayer in world.players:
		if not player.is_computer:
			player.vision = SimVision.new()
			player.vision.setup(world.map.size, world.settings.is_map_revealed)
	continue_match(world)
	return true


func open_editor() -> void:
	set_paused(false)
	get_tree().change_scene_to_file(EDITOR_SCENE)


func continue_match(world: SimWorld) -> void:
	settings = world.settings
	loaded_world = world
	set_paused(false)
	get_tree().change_scene_to_file(MATCH_SCENE)


func open_menu() -> void:
	set_paused(false)
	get_tree().change_scene_to_file(MENU_SCENE)
