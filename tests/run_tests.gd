extends SceneTree

## Lightweight headless test runner executing all test_* methods without external addons.
## "-- match ai" runs only the files test_match.gd and test_ai.gd.

const TEST_SCRIPTS: Array[String] = [
	"res://tests/test_sim_map.gd",
	"res://tests/test_sim_world.gd",
	"res://tests/test_techs.gd",
	"res://tests/test_combat.gd",
	"res://tests/test_match.gd",
	"res://tests/test_ai.gd",
	"res://tests/test_civs.gd",
	"res://tests/test_campaigns.gd",
	"res://tests/test_network.gd",
	"res://tests/test_iso.gd",
	"res://tests/test_texts.gd",
]


func _initialize() -> void:
	var passed: int = 0
	var failed: int = 0
	var wanted: PackedStringArray = OS.get_cmdline_user_args()

	for script_path: String in TEST_SCRIPTS:
		if not wanted.is_empty() and not wanted.has(script_path.get_file().trim_prefix("test_").trim_suffix(".gd")):
			continue
		var test_script: GDScript = load(script_path) as GDScript
		if test_script == null:
			push_error("Test-Skript konnte nicht geladen werden: %s" % script_path)
			failed += 1
			continue

		var instance: Object = test_script.new()
		for method_info: Dictionary in instance.get_method_list():
			var method_name: String = str(method_info.get("name", ""))
			if not method_name.begins_with("test_"):
				continue

			var result: Variant = instance.call(method_name)
			var ok: bool = true if result == null else bool(result)
			if ok:
				print("[OK] %s::%s" % [script_path, method_name])
				passed += 1
			else:
				push_error("[FEHLER] %s::%s" % [script_path, method_name])
				failed += 1

	print("Ergebnis: %d bestanden, %d fehlgeschlagen" % [passed, failed])
	quit(0 if failed == 0 else 1)