class_name MatchSounds
extends Node2D

## Plays what happens on the visible part of the map, and the answers of
## selected units and buildings.

const VOICES: int = 16
const HEARING_DISTANCE: float = 1100.0
const REPEAT_MSEC: int = 70
const HAMMER_SECONDS: float = 0.9
const GATHER_SOUNDS: Dictionary = {
	GameData.TREE: &"chop", GameData.STONE_MINE: &"mine", GameData.GOLD_MINE: &"mine", GameData.BERRIES: &"forage",
	GameData.FARM: &"forage", GameData.CARCASS: &"forage", GameData.FISH: &"splash",
}
const SHOT_SOUNDS: Dictionary = {&"arrow": &"bow", &"spear": &"bow", &"bolt": &"bow", &"stone": &"catapult"}
const BUILDING_SOUNDS: Dictionary = {
	&"town_center": &"town_center", &"barracks": &"barracks", &"academy": &"barracks", &"temple": &"temple", &"wonder": &"temple",
	&"market": &"market", &"farm": &"farm", &"dock": &"ship", &"stable": &"horse", &"siege_workshop": &"siege",
}

var _world: SimWorld
var _view: WorldView
var _voices: Array[AudioStreamPlayer2D] = []
var _last_played: Dictionary[StringName, int] = {}
var _hammer_time: float = 0.0


func setup(view: WorldView, input: PlayerInput) -> void:
	_view = view
	_world = view.world
	for _index: int in VOICES:
		var voice: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
		voice.bus = "Effects"
		voice.max_distance = HEARING_DISTANCE
		add_child(voice)
		_voices.append(voice)
	_world.sounded.connect(_on_sounded)
	_world.entity_died.connect(_on_entity_died)
	_world.building_completed.connect(_on_building_completed)
	_world.tech_completed.connect(_on_tech_completed)
	_world.notice.connect(_on_notice)
	_world.countdown_started.connect(func(_reason: StringName, _team: int) -> void: AudioManager.play(&"countdown"))
	_world.match_finished.connect(_on_match_finished)
	input.selection_changed.connect(_on_selection_changed.bind(input))
	input.ordered.connect(_on_ordered)


func _process(delta: float) -> void:
	_hammer_time -= delta
	if _hammer_time > 0.0 or GameManager.is_paused or _world == null:
		return
	_hammer_time = HAMMER_SECONDS / GameManager.speed()
	for unit: SimUnit in _world.units.values():
		if unit.order == SimUnit.Order.BUILD and unit.phase == SimUnit.Phase.WORKING:
			_play_at(&"hammer", unit.position, -6.0)


func _play_at(name: StringName, tile: Vector2, volume_db: float = 0.0) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_played.get(name, -1000) < REPEAT_MSEC or not _view.is_in_sight(tile):
		return
	var camera: Camera2D = get_viewport().get_camera_2d()
	var spot: Vector2 = Iso.to_screen(tile)
	if camera == null or spot.distance_to(camera.get_screen_center_position()) > HEARING_DISTANCE:
		return
	for voice: AudioStreamPlayer2D in _voices:
		if voice.playing:
			continue
		_last_played[name] = now
		voice.stream = AudioManager.effect(name)
		voice.position = spot
		voice.volume_db = volume_db
		voice.pitch_scale = randf_range(0.94, 1.06)
		voice.play()
		return


func _on_sounded(event: StringName, source: StringName, tile: Vector2) -> void:
	match event:
		&"gather":
			_play_at(GATHER_SOUNDS[source], tile, -7.0)
		&"shot":
			_play_at(SHOT_SOUNDS[source], tile, -3.0)
		&"impact":
			_play_at(&"impact", tile)
		&"chant":
			_play_at(&"wololo", tile)
		&"strike":
			if source == &"war_elephant" or source == &"elephant":
				_play_at(&"elephant", tile, -6.0)
			elif source == &"lion" or source == &"alligator":
				_play_at(&"lion", tile, -3.0)
			else:
				_play_at(&"club" if source in [GameData.VILLAGER, &"clubman"] else &"sword", tile, -5.0)


func _on_entity_died(entity: SimEntity) -> void:
	if entity is SimBuilding:
		_play_at(&"collapse", (entity as SimBuilding).center())
	elif entity is SimUnit:
		var unit: SimUnit = entity as SimUnit
		var name: StringName = &"death"
		if _world.has_tag(unit, &"elephant") or unit.kind == &"elephant":
			name = &"elephant"
		elif unit.layer == GameData.Layer.WATER or _world.has_tag(unit, &"siege"):
			name = &"collapse"
		elif unit.kind == &"lion":
			name = &"lion"
		elif unit.player == GameData.NATURE:
			return
		_play_at(name, unit.position, -4.0)


func _on_building_completed(building: SimBuilding) -> void:
	if building.player == PlayerInput.local_player:
		AudioManager.play(&"build_done", -4.0)


func _on_tech_completed(player: int, tech: StringName) -> void:
	if player == PlayerInput.local_player:
		AudioManager.play(&"age_up" if tech in SimAi.AGE_TECHS else &"research_done", -3.0)


func _on_notice(player: int, key: StringName) -> void:
	if player == PlayerInput.local_player:
		AudioManager.play(&"alarm" if key == &"under_attack" else &"notice", -4.0)


func _on_match_finished(team: int, _reason: StringName) -> void:
	AudioManager.play(&"victory" if team == _world.players[PlayerInput.local_player].team else &"defeat")


# --- answers ----------------------------------------------------------------

func _on_selection_changed(input: PlayerInput) -> void:
	if input.selection.is_empty():
		return
	var entity: SimEntity = _world.get_entity(input.selection[0])
	if entity == null or entity.player != PlayerInput.local_player:
		return
	if entity is SimBuilding:
		AudioManager.play(BUILDING_SOUNDS.get(entity.kind, &"building"), -6.0)
	elif entity is SimUnit:
		AudioManager.play(_voice_of(entity as SimUnit, false), -4.0)


func _on_ordered(unit: SimUnit) -> void:
	AudioManager.play(_voice_of(unit, true), -4.0)


func _voice_of(unit: SimUnit, is_order: bool) -> StringName:
	if unit.layer == GameData.Layer.WATER:
		return &"ship"
	if unit.kind == GameData.PRIEST:
		return &"priest"
	if _world.has_tag(unit, &"siege"):
		return &"siege"
	if _world.has_tag(unit, &"elephant"):
		return &"elephant"
	if _world.has_tag(unit, &"mounted"):
		return &"horse"
	var name: String = "villager" if unit.kind == GameData.VILLAGER else "soldier"
	return StringName(name + "_yes" if is_order else name)
