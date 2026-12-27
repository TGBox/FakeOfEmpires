class_name NewMapDialog
extends EditorDialog

## Chooses size, players and kind of a new map.

signal created(world: SimWorld)

const BLANK: Array[String] = ["Leer, Gras", "Leer, Wüste", "Leer, Wasser"]

var _size: OptionButton
var _ground: OptionButton
var _players: SpinBox


func _init() -> void:
	super("Neue Karte", "Abbrechen")
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 16)
	box.add_child(form)
	_size = make_choice(["Klein (72)", "Mittel (96)", "Groß (120)", "Riesig (144)"], 1)
	_ground = make_choice(BLANK + Array(Texts.MAP_TYPES).map(func(type: String) -> String: return "Zufall: " + type), 0)
	_players = make_number(2, 1, MatchSettings.MAX_PLAYERS)
	add_row(form, "Größe", _size)
	add_row(form, "Gelände", _ground)
	add_row(form, "Spieler", _players)
	box.add_child(make_button("Karte anlegen", _create))


func _create() -> void:
	hide()
	var size: int = MatchSettings.SIZES[_size.selected]
	var players: int = int(_players.value)
	if _ground.selected < BLANK.size():
		created.emit(ScenarioBuilder.blank(size, _ground.selected, players))
		return
	var settings: MatchSettings = MatchSettings.new()
	settings.map_seed = randi()
	settings.map_size = size
	settings.map_type = (_ground.selected - BLANK.size()) as MatchSettings.MapType
	settings.teams.assign(range(players))
	created.emit(ScenarioBuilder.random(settings))
