extends Node2D

## Runs one match: advances the simulation in fixed ticks and wires up the view.

const MAX_TICKS_PER_FRAME: int = 5

var world: SimWorld
var _accumulator: float = 0.0

@onready var _view: WorldView = $WorldView
@onready var _camera: CameraController = $Camera
@onready var _input: PlayerInput = $PlayerInput
@onready var _sounds: MatchSounds = $Sounds
@onready var _hud: Hud = $Hud


func _ready() -> void:
	world = GameManager.loaded_world
	GameManager.loaded_world = null
	if world == null:
		world = MapGenerator.create_world(GameManager.settings)
	_add_test_units()
	GameManager.current_world = world
	PlayerInput.local_player = world.settings.person
	Texts.player_names = world.settings.names
	if world.tick_count == 0:
		world.update_vision(true)
	_view.setup(world)
	_input.setup(_view, _camera)
	_hud.setup(_input)
	_sounds.setup(_view, _input)
	_camera.map_size = world.map.size
	_camera.move_to(_first_view())


func _process(delta: float) -> void:
	if not GameManager.is_paused:
		_accumulator += delta * GameManager.speed() * (NetworkManager.catch_up_speed() if NetworkManager.is_playing else 1.0)
		var ticks: int = 0
		while _accumulator >= SimWorld.TICK:
			if NetworkManager.is_playing and not NetworkManager.prepare_tick(world):
				# The next turn is still on its way.
				_accumulator = SimWorld.TICK
				break
			_accumulator -= SimWorld.TICK
			world.tick()
			ticks += 1
			if ticks >= MAX_TICKS_PER_FRAME:
				# Slow down instead of falling further and further behind.
				_accumulator = 0.0
	_view.refresh(clampf(_accumulator / SimWorld.TICK, 0.0, 1.0), delta)


## Looks at the first own building or unit.
func _first_view() -> Vector2:
	for building: SimBuilding in world.buildings.values():
		if building.player == PlayerInput.local_player:
			return Iso.to_screen(building.center())
	for unit: SimUnit in world.units.values():
		if unit.player == PlayerInput.local_player:
			return Iso.to_screen(unit.position)
	return Iso.to_screen(Vector2.ONE * world.map.size * 0.5)


## Load test: "godot --path . -- --units=200" starts with that many villagers.
func _add_test_units() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if not argument.begins_with("--units="):
			continue
		var origin: Vector2i = world.units.values()[0].cell()
		var region: int = world.map.region_at(origin)
		var missing: int = argument.trim_prefix("--units=").to_int() - world.players[PlayerInput.local_player].population
		var radius: int = 1
		while missing > 0 and radius < world.map.size:
			for cell: Vector2i in SimMap.ring(Rect2i(origin, Vector2i.ONE), radius):
				if missing > 0 and world.map.region_at(cell) == region:
					world.add_unit(GameData.VILLAGER, 0, Vector2(cell) + Vector2(0.5, 0.5))
					missing -= 1
			radius += 1
