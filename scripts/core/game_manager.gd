extends Node

## Central autoload for pause state, game speed and the settings of the next match.

signal pause_toggled(paused: bool)
signal speed_changed(speed: float)

## Same steps as in the original game.
const SPEEDS: Array[float] = [1.0, 1.5, 2.0]

var is_paused: bool = false
var speed_index: int = 0
var map_seed: int = 0
var mode: MapGenerator.Mode = MapGenerator.Mode.NORMAL


func set_paused(paused: bool) -> void:
	if paused != is_paused:
		is_paused = paused
		pause_toggled.emit(paused)


func speed() -> float:
	return SPEEDS[speed_index]


func change_speed(step: int) -> void:
	speed_index = clampi(speed_index + step, 0, SPEEDS.size() - 1)
	speed_changed.emit(speed())


func start_match(new_seed: int, new_mode: MapGenerator.Mode) -> void:
	map_seed = new_seed
	mode = new_mode
	set_paused(false)
	get_tree().reload_current_scene()
