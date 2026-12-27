extends Node

## Central autoload: volumes, music and all sounds that have no place on the map.

const SETTINGS_FILE: String = "user://ton.cfg"
const EFFECTS: String = "res://assets/audio/effects/"
const MUSIC: Array[String] = ["music_river", "music_plain", "music_empire", "music_mountain"]
const BUSES: Array[String] = ["Music", "Effects"]
## Quiet seconds between two pieces of music.
const PAUSE: float = 12.0

var _music: AudioStreamPlayer = AudioStreamPlayer.new()
var _voices: Array[AudioStreamPlayer] = []
var _next_piece: int = 0
var _last_played: Dictionary[StringName, int] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus: String in BUSES:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	_load_volumes()
	_music.bus = "Music"
	_music.volume_db = -8.0
	add_child(_music)
	_music.finished.connect(_wait_for_next_piece)
	for _index: int in 6:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		voice.bus = "Effects"
		add_child(voice)
		_voices.append(voice)
	_next_piece = randi() % MUSIC.size()
	if DisplayServer.get_name() != "headless":
		_play_music.call_deferred()


func _wait_for_next_piece() -> void:
	get_tree().create_timer(PAUSE).timeout.connect(_play_music)


func _play_music() -> void:
	_music.stream = load("res://assets/audio/music/%s.ogg" % MUSIC[_next_piece])
	_next_piece = (_next_piece + 1) % MUSIC.size()
	_music.play()


## Plays a sound without a place, such as an answer or a fanfare.
func play(name: StringName, volume_db: float = 0.0) -> void:
	var stream: AudioStream = effect(name)
	if stream == null:
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_played.get(name, -1000) < 80:
		return
	_last_played[name] = now
	for voice: AudioStreamPlayer in _voices:
		if not voice.playing:
			voice.stream = stream
			voice.volume_db = volume_db
			voice.play()
			return


## A sound file, or one of its numbered variants. Null when there is none.
static func effect(name: StringName) -> AudioStream:
	var path: String = EFFECTS + name + ".wav"
	if ResourceLoader.exists(path):
		return load(path)
	var count: int = 0
	while ResourceLoader.exists("%s%s_%d.wav" % [EFFECTS, name, count]):
		count += 1
	return load("%s%s_%d.wav" % [EFFECTS, name, randi() % count]) if count > 0 else null


# --- volumes ----------------------------------------------------------------

## Between 0 and 1.
func volume(bus: String) -> float:
	var index: int = AudioServer.get_bus_index(bus)
	return 0.0 if AudioServer.is_bus_mute(index) else db_to_linear(AudioServer.get_bus_volume_db(index))


func set_volume(bus: String, value: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, value < 0.01)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.01)))
	var file: ConfigFile = ConfigFile.new()
	for name: String in BUSES:
		file.set_value("lautstaerke", name, volume(name))
	file.save(SETTINGS_FILE)


func _load_volumes() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(SETTINGS_FILE) != OK:
		return
	var values: Dictionary[String, float] = {}
	for bus: String in BUSES:
		values[bus] = file.get_value("lautstaerke", bus, 1.0)
	for bus: String in BUSES:
		set_volume(bus, values[bus])
