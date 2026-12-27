class_name RosterDialog
extends EditorDialog

## Civilization, team, age, stock and behaviour of every player.

const MODES: Array[String] = ["Mensch", "Nur Besatzung", "Friedlicher Computer", "Computer"]

var _table: GridContainer = GridContainer.new()
var _difficulty: OptionButton
var _revealed: CheckBox = CheckBox.new()


func _init() -> void:
	super("Spieler")
	_table.columns = 5 + GameData.RESOURCE_COUNT
	_table.add_theme_constant_override("h_separation", 8)
	box.add_child(_table)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(make_label("Schwierigkeit"))
	_difficulty = make_choice(Texts.DIFFICULTIES, 0)
	row.add_child(_difficulty)
	_revealed.text = "Karte aufgedeckt"
	_revealed.focus_mode = Control.FOCUS_NONE
	row.add_child(_revealed)
	box.add_child(row)


func open(settings: MatchSettings) -> void:
	for child: Node in _table.get_children():
		child.queue_free()
	for title: String in ["", "Zivilisation", "Team", "Zeitalter", "Verhalten"] + Array(Texts.RESOURCES):
		_table.add_child(make_label(title))
	for index: int in settings.roster.size():
		_add_player(index, settings.roster[index])
	for connection: Dictionary in _difficulty.item_selected.get_connections() + _revealed.toggled.get_connections():
		(connection["signal"] as Signal).disconnect(connection["callable"])
	_difficulty.select(settings.difficulty)
	_revealed.button_pressed = settings.is_map_revealed
	_difficulty.item_selected.connect(func(choice: int) -> void: settings.difficulty = choice as MatchSettings.Difficulty)
	_revealed.toggled.connect(func(is_on: bool) -> void: settings.is_map_revealed = is_on)
	show()


func _add_player(index: int, entry: Dictionary) -> void:
	var name: Label = make_label("Spieler %d" % (index + 1))
	name.add_theme_color_override("font_color", WorldView.PLAYER_COLORS[index].lightened(0.3))
	_table.add_child(name)
	var civs: Array = CivData.CIVS.keys()
	var civ: OptionButton = make_choice(civs.map(func(kind: StringName) -> String: return Texts.civ_name(kind)), civs.find(entry["civ"]))
	civ.item_selected.connect(func(choice: int) -> void: entry["civ"] = civs[choice])
	_table.add_child(civ)
	var team: SpinBox = make_number(entry["team"] + 1, 1, MatchSettings.MAX_PLAYERS)
	team.value_changed.connect(func(value: float) -> void: entry["team"] = int(value) - 1)
	_table.add_child(team)
	var age: OptionButton = make_choice(Texts.AGES, entry["age"])
	age.item_selected.connect(func(choice: int) -> void: entry["age"] = choice)
	_table.add_child(age)
	if index == 0:
		_table.add_child(make_label(MODES[0]))
	else:
		var mode: OptionButton = make_choice(MODES.slice(1), entry["mode"] - 1)
		mode.item_selected.connect(func(choice: int) -> void: entry["mode"] = choice + 1)
		_table.add_child(mode)
	for type: int in GameData.RESOURCE_COUNT:
		var amount: SpinBox = make_number(entry["stock"][type], 0, 20000, 50)
		amount.value_changed.connect(func(value: float) -> void: entry["stock"][type] = int(value))
		_table.add_child(amount)
