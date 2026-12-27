class_name SaveStore
extends RefCounted

## Saved matches as files in the user folder.

const FOLDER: String = "user://saves/"
const EXTENSION: String = ".sav"
const AUTOSAVE: String = "Automatisch gespeichert"
const QUICKSAVE: String = "Schnellspeicherung"


## Names of all saved matches, newest first.
static func list() -> PackedStringArray:
	var names: Array[String] = []
	for file: String in DirAccess.get_files_at(FOLDER):
		if file.ends_with(EXTENSION):
			names.append(file.trim_suffix(EXTENSION))
	names.sort_custom(func(a: String, b: String) -> bool: return time_of(a) > time_of(b))
	return PackedStringArray(names)


static func time_of(name: String) -> int:
	return FileAccess.get_modified_time(_path(name))


static func save(world: SimWorld, name: String) -> bool:
	return SimSave.write_file(world, _path(name)) == OK


static func load_world(name: String) -> SimWorld:
	return SimSave.read_file(_path(name))


static func delete(name: String) -> void:
	DirAccess.remove_absolute(_path(name))


static func _path(name: String) -> String:
	return FOLDER + name.validate_filename() + EXTENSION


## Name for a new save, such as "2026-12-27 18-05-31 Bronzezeit".
static func new_name(world: SimWorld) -> String:
	var time: String = Time.get_datetime_string_from_system().replace("T", " ").replace(":", "-")
	return "%s %s" % [time, Texts.AGES[world.players[0].age]]
