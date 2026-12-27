class_name SimSave
extends RefCounted

## Turns a whole world into plain data and back. Every script variable is
## stored, so new fields are saved without further work here.

const FORMAT: int = 1
## Built from the terrain and the occupants instead of being stored.
const SKIPPED: Array[StringName] = [&"map", &"nature", &"units", &"buildings", &"resources", &"projectiles", &"players", &"ais", &"settings", &"rng", &"cargo", &"vision"]


static func to_data(world: SimWorld) -> Dictionary:
	var players: Array = []
	for player: SimPlayer in world.players:
		var entry: Dictionary = _fields(player)
		if player.vision != null:
			entry["vision"] = _fields(player.vision)
		players.append(entry)
	return {
		"format": FORMAT,
		"settings": _fields(world.settings),
		"world": _fields(world),
		"rng_seed": world.rng.seed,
		"rng_state": world.rng.state,
		"terrain": world.map.terrain,
		"heights": world.map.heights,
		"players": players,
		"units": world.units.values().map(_unit_data),
		"buildings": world.buildings.values().map(_fields),
		"resources": world.resources.values().map(_fields),
		"projectiles": world.projectiles.map(_fields),
		"ais": world.ais.map(_fields),
	}


static func _unit_data(unit: SimUnit) -> Dictionary:
	var entry: Dictionary = _fields(unit)
	entry["cargo"] = unit.cargo.map(_unit_data)
	return entry


## Returns null when the data comes from another version of the game.
static func from_data(data: Dictionary) -> SimWorld:
	if data.get("format", 0) != FORMAT:
		return null
	var settings: MatchSettings = MatchSettings.new()
	_restore(settings, data["settings"])
	var world: SimWorld = SimWorld.new(settings.map_size, data["players"].size())
	world.settings = settings
	_restore(world, data["world"])
	world.rng.seed = data["rng_seed"]
	world.rng.state = data["rng_state"]
	for index: int in data["terrain"].size():
		world.map.set_terrain(Vector2i(index % settings.map_size, index / settings.map_size), data["terrain"][index])
	world.map.heights = data.get("heights", world.map.heights)
	for index: int in world.players.size():
		var entry: Dictionary = data["players"][index]
		if entry.has("vision"):
			world.players[index].vision = SimVision.new()
			_restore(world.players[index].vision, entry["vision"])
		_restore(world.players[index], entry)
	for entry: Dictionary in data["units"]:
		var unit: SimUnit = _load_unit(entry)
		world.units[unit.id] = unit
	for entry: Dictionary in data["buildings"]:
		var building: SimBuilding = SimBuilding.new()
		_restore(building, entry)
		world.buildings[building.id] = building
		world.map.occupy(building.rect, building.id, building.kind == GameData.FARM)
	for entry: Dictionary in data["resources"]:
		var resource: SimResource = SimResource.new()
		_restore(resource, entry)
		world.resources[resource.id] = resource
		world.map.occupy(Rect2i(resource.cell, Vector2i.ONE), resource.id, resource.kind == GameData.CARCASS)
	for entry: Dictionary in data["projectiles"]:
		var missile: SimProjectile = SimProjectile.new()
		_restore(missile, entry)
		world.projectiles.append(missile)
	for entry: Dictionary in data["ais"]:
		var ai: SimAi = SimAi.new()
		_restore(ai, entry)
		world.ais.append(ai)
	return world


static func _load_unit(entry: Dictionary) -> SimUnit:
	var unit: SimUnit = SimUnit.new()
	_restore(unit, entry)
	for passenger: Dictionary in entry["cargo"]:
		unit.cargo.append(_load_unit(passenger))
	return unit


static func _fields(object: Object) -> Dictionary:
	var result: Dictionary = {}
	for property: Dictionary in object.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not StringName(property["name"]) in SKIPPED:
			var value: Variant = object.get(property["name"])
			result[property["name"]] = value.duplicate(true) if value is Array or value is Dictionary else value
	return result


static func _restore(object: Object, data: Dictionary) -> void:
	for field: String in data:
		if StringName(field) in SKIPPED:
			continue
		var value: Variant = data[field]
		var current: Variant = object.get(field)
		if current is Array or current is Dictionary:
			# Keeps the declared element types.
			current.assign(value)
		else:
			object.set(field, value)


# --- files ------------------------------------------------------------------

static func write_file(world: SimWorld, path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var(to_data(world))
	return file.get_error()


static func read_file(path: String) -> SimWorld:
	var file: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	var data: Variant = file.get_var()
	return from_data(data) if data is Dictionary else null
