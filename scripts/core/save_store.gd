class_name SaveStore
extends RefCounted

## Saved matches and scenarios as files in the user folder.

const FOLDER: String = "user://saves/"
const SCENARIOS: String = "user://szenarien/"
const EXTENSION: String = ".sav"
const AUTOSAVE: String = "Automatisch gespeichert"
const QUICKSAVE: String = "Schnellspeicherung"


## Names of all files in a folder, newest first.
static func list(folder: String = FOLDER) -> PackedStringArray:
	var names: Array[String] = []
	if not DirAccess.dir_exists_absolute(folder):
		return PackedStringArray()
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(EXTENSION):
			names.append(file.trim_suffix(EXTENSION))
	names.sort_custom(func(a: String, b: String) -> bool: return time_of(a, folder) > time_of(b, folder))
	return PackedStringArray(names)


static func time_of(name: String, folder: String = FOLDER) -> int:
	return FileAccess.get_modified_time(_path(name, folder))


static func save(world: SimWorld, name: String, folder: String = FOLDER) -> bool:
	return SimSave.write_file(world, _path(name, folder)) == OK


static func load_world(name: String, folder: String = FOLDER) -> SimWorld:
	return SimSave.read_file(_path(name, folder))


static func delete(name: String, folder: String = FOLDER) -> void:
	DirAccess.remove_absolute(_path(name, folder))


static func _path(name: String, folder: String) -> String:
	return folder + name.validate_filename() + EXTENSION


## Name for a new save, such as "2026-12-27 18-05-31 Bronzezeit".
static func new_name(world: SimWorld) -> String:
	var time: String = Time.get_datetime_string_from_system().replace("T", " ").replace(":", "-")
	return "%s %s" % [time, Texts.AGES[world.players[world.settings.person].age]]
