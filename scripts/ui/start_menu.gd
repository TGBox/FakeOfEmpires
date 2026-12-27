extends Control

## Title screen: settings for a new match, loading and quitting (in German).

const SETTINGS_FILE: String = "user://partie.cfg"
const SIZES: Array[String] = ["Klein", "Mittel", "Groß", "Riesig"]
const STOCKS: Array[String] = ["Niedrig", "Mittel", "Hoch", "Todesspiel"]
const VICTORIES: Array[String] = ["Standard", "Eroberung"]
const TREATIES: Array[String] = ["Jeder gegen jeden", "Alle gegen dich", "Mit einem Verbündeten"]

var _choices: Dictionary[String, OptionButton] = {}
var _nomad: CheckBox = CheckBox.new()
var _revealed: CheckBox = CheckBox.new()

@onready var _form: GridContainer = $Panel/Box/Form
@onready var _campaigns: CampaignMenu = $CampaignMenu
@onready var _network: NetworkMenu = $NetworkMenu
@onready var _scenarios: LoadDialog = $Scenarios
@onready var _load_dialog: LoadDialog = $LoadDialog


func _ready() -> void:
	var civs: Array[String] = ["Zufall"]
	for civ: StringName in CivData.CIVS:
		civs.append(Texts.civ_name(civ))
	_add_choice("Deine Zivilisation", civs, 0)
	_choices["Deine Zivilisation"].item_selected.connect(func(_index: int) -> void: _show_bonuses())
	_add_choice("Gegner", ["1", "2", "3", "4", "5", "6", "7"], 0)
	_add_choice("Bündnisse", TREATIES, 0)
	_add_choice("Schwierigkeit", Texts.DIFFICULTIES, MatchSettings.Difficulty.EASY)
	_add_choice("Karte", Texts.MAP_TYPES, MatchSettings.MapType.COASTAL)
	_add_choice("Kartengröße", SIZES, 1)
	_add_choice("Startzeitalter", Texts.AGES, 0)
	_add_choice("Rohstoffe", STOCKS, 0)
	_add_choice("Siegbedingung", VICTORIES, 0)
	_nomad.text = "Nomaden (ohne Dorfzentrum)"
	_revealed.text = "Karte aufgedeckt"
	for box: CheckBox in [_nomad, _revealed]:
		box.focus_mode = Control.FOCUS_NONE
		_form.add_child(box)
	_restore_choices()
	_show_bonuses()
	$Panel/Box/Buttons/Start.pressed.connect(_start)
	$Panel/Box/Buttons/Load.pressed.connect(_load_dialog.open)
	$Panel/Box/Buttons/Campaign.pressed.connect(_campaigns.open)
	$Panel/Box/Buttons/Scenario.pressed.connect(_scenarios.open)
	_scenarios.chosen.connect(func(name: String) -> void: GameManager.start_scenario(name))
	$Panel/Box/Buttons/Network.pressed.connect(func() -> void:
		_store_choices()
		_network.open(_summary()))
	_network.start_requested.connect(func(computers: int, are_allied: bool) -> void:
		var settings: MatchSettings = _read_settings()
		_fit_size(settings, NetworkManager.members.size() + computers)
		NetworkManager.start(settings, computers, are_allied))
	$Panel/Box/Buttons/Editor.pressed.connect(GameManager.open_editor)
	$Panel/Box/Buttons/Quit.pressed.connect(func() -> void: get_tree().quit())
	if Array(OS.get_cmdline_user_args()).any(func(argument: String) -> bool: return argument.begins_with("--units=")):
		# The load test starts right away.
		_start.call_deferred()


func _add_choice(title: String, options: Array[String], preset: int) -> void:
	var label: Label = Label.new()
	label.text = title
	_form.add_child(label)
	var button: OptionButton = OptionButton.new()
	button.custom_minimum_size.x = 210.0
	button.focus_mode = Control.FOCUS_NONE
	for option: String in options:
		button.add_item(option)
	button.select(preset)
	_form.add_child(button)
	_choices[title] = button


func _show_bonuses() -> void:
	var index: int = _choices["Deine Zivilisation"].selected
	$Panel/Box/Bonuses.text = "Eine der zwölf Zivilisationen wird ausgelost." if index == 0 else Texts.CIVS[CivData.CIVS.keys()[index - 1]][1]


func _start() -> void:
	_store_choices()
	GameManager.start_match(_read_settings())


func _read_settings() -> MatchSettings:
	var settings: MatchSettings = MatchSettings.new()
	settings.map_seed = randi()
	settings.map_type = _choices["Karte"].selected as MatchSettings.MapType
	settings.difficulty = _choices["Schwierigkeit"].selected as MatchSettings.Difficulty
	settings.start_age = _choices["Startzeitalter"].selected
	settings.stock = _choices["Rohstoffe"].selected as MatchSettings.Stock
	settings.victory = _choices["Siegbedingung"].selected as MatchSettings.Victory
	settings.is_nomad = _nomad.button_pressed
	settings.is_map_revealed = _revealed.button_pressed
	var opponents: int = _choices["Gegner"].selected + 1
	settings.teams.assign(range(opponents + 1))
	match _choices["Bündnisse"].selected:
		1:
			settings.teams.fill(1)
			settings.teams[0] = 0
		2:
			if opponents > 1:
				# The ally starts right beside the person.
				settings.teams.fill(1)
				settings.teams[0] = 0
				settings.teams[1] = 0
	settings.civs.resize(opponents + 1)
	settings.civs.fill(CivData.RANDOM)
	if _choices["Deine Zivilisation"].selected > 0:
		settings.civs[0] = CivData.CIVS.keys()[_choices["Deine Zivilisation"].selected - 1]
	_fit_size(settings, opponents + 1)
	return settings


## Everybody needs room to live.
func _fit_size(settings: MatchSettings, players: int) -> void:
	var smallest: int = 0 if players < 4 else (1 if players < 5 else 2)
	settings.map_size = MatchSettings.SIZES[maxi(_choices["Kartengröße"].selected, smallest)]


## What others see in the lobby.
func _summary() -> String:
	var parts: PackedStringArray = []
	for title: String in ["Karte", "Kartengröße", "Startzeitalter", "Rohstoffe", "Siegbedingung", "Schwierigkeit"]:
		parts.append("%s: %s" % [title, _choices[title].get_item_text(_choices[title].selected)])
	return "   ".join(parts.slice(0, 3)) + "\n" + "   ".join(parts.slice(3))


func _store_choices() -> void:
	var file: ConfigFile = ConfigFile.new()
	for title: String in _choices:
		file.set_value("partie", title, _choices[title].selected)
	file.set_value("partie", "nomaden", _nomad.button_pressed)
	file.set_value("partie", "aufgedeckt", _revealed.button_pressed)
	file.save(SETTINGS_FILE)


func _restore_choices() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(SETTINGS_FILE) != OK:
		return
	for title: String in _choices:
		var index: int = file.get_value("partie", title, _choices[title].selected)
		_choices[title].select(clampi(index, 0, _choices[title].item_count - 1))
	_nomad.button_pressed = file.get_value("partie", "nomaden", false)
	_revealed.button_pressed = file.get_value("partie", "aufgedeckt", false)
