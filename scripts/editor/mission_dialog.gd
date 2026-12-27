class_name MissionDialog
extends EditorDialog

## Title, introduction and goals of a scenario.

## The person has to click a spot or an entity on the map to complete a goal.
signal pick_requested(goal: Dictionary)

const TYPES: Dictionary = {
	&"conquer": "Alle Gegner besiegen",
	&"destroy": "Gebäude eines Gegners zerstören",
	&"own": "Einheiten oder Gebäude besitzen",
	&"stock": "Rohstoff ansammeln",
	&"age": "Zeitalter erreichen",
	&"survive": "Durchhalten (Minuten)",
	&"kills": "Einheiten besiegen",
	&"relics": "Artefakte und Ruinen besitzen",
	&"reach": "Einheiten zu einem Ort bringen",
	&"protect": "Bedingung: etwas beschützen",
	&"limit": "Bedingung: Zeitlimit (Minuten)",
}
## Which fields a goal needs.
const FIELDS: Dictionary = {
	&"conquer": [], &"destroy": ["player", "building"], &"own": ["thing", "count"], &"stock": ["resource", "count"], &"age": ["age"],
	&"survive": ["count"], &"kills": ["count"], &"relics": ["count"], &"reach": ["unit", "count"], &"protect": [], &"limit": ["count"],
}

var _world: SimWorld
var _title: LineEdit = LineEdit.new()
var _briefing: TextEdit = TextEdit.new()
var _hint: LineEdit = LineEdit.new()
var _goals: VBoxContainer = VBoxContainer.new()
var _type: OptionButton
var _fields: Dictionary[String, Control] = {}


func _init() -> void:
	super("Auftrag")
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 16)
	box.add_child(form)
	_briefing.custom_minimum_size = Vector2(520.0, 90.0)
	_briefing.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	add_row(form, "Titel", _title)
	add_row(form, "Einführung", _briefing)
	add_row(form, "Tipp", _hint)
	_title.text_changed.connect(func(text: String) -> void: _world.settings.title = text)
	_briefing.text_changed.connect(func() -> void: _world.settings.briefing = _briefing.text)
	_hint.text_changed.connect(func(text: String) -> void: _world.settings.hint = text)
	box.add_child(make_label("Ziele. Ohne Ziele gewinnt, wer alle Gegner besiegt."))
	box.add_child(_goals)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_type = make_choice(TYPES.values(), 0)
	_type.item_selected.connect(func(_index: int) -> void: _show_fields())
	row.add_child(_type)
	_fields = {
		"player": OptionButton.new(),
		"building": _kind_choice(GameData.BUILDINGS.keys(), "alle Gebäude"),
		"thing": _kind_choice(GameData.UNITS.keys() + GameData.BUILDINGS.keys()),
		"unit": _kind_choice(GameData.UNITS.keys(), "beliebige Einheiten"),
		"resource": make_choice(Texts.RESOURCES, 0),
		"age": make_choice(Texts.AGES.slice(1), 0),
		"count": make_number(1, 1, 20000),
	}
	for field: Control in _fields.values():
		field.focus_mode = Control.FOCUS_NONE
		row.add_child(field)
	row.add_child(make_button("Hinzufügen", _add_goal))


func _kind_choice(kinds: Array, first: String = "") -> OptionButton:
	var choice: OptionButton = OptionButton.new()
	if first != "":
		choice.add_item(first)
		choice.set_item_metadata(0, &"")
	for kind: StringName in kinds:
		if kind in MapEditing.NATURAL and kind != GameData.ARTIFACT:
			continue
		choice.add_item(Texts.name_of(kind))
		choice.set_item_metadata(choice.item_count - 1, kind)
	return choice


func open(world: SimWorld) -> void:
	_world = world
	_title.text = world.settings.title
	_briefing.text = world.settings.briefing
	_hint.text = world.settings.hint
	var players: OptionButton = _fields["player"] as OptionButton
	players.clear()
	for index: int in range(1, world.players.size()):
		players.add_item("Spieler %d" % (index + 1))
	_type.set_item_disabled(TYPES.keys().find(&"destroy"), players.item_count == 0)
	_show_goals()
	_show_fields()
	show()


func _chosen_type() -> StringName:
	return TYPES.keys()[_type.selected]


func _show_fields() -> void:
	for field: String in _fields:
		_fields[field].visible = field in FIELDS[_chosen_type()]


func _show_goals() -> void:
	for child: Node in _goals.get_children():
		child.queue_free()
	for goal: Dictionary in _world.goals:
		var row: HBoxContainer = HBoxContainer.new()
		var text: Label = make_label("•  " + Texts.goal(_world, goal))
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		row.add_child(make_button("Entfernen", func() -> void:
			_world.goals.erase(goal)
			_show_goals()))
		_goals.add_child(row)


func _add_goal() -> void:
	var goal: Dictionary = {"type": _chosen_type()}
	for field: String in FIELDS[goal["type"]]:
		match field:
			"count":
				goal["count"] = int((_fields[field] as SpinBox).value) * (60 if goal["type"] in [&"survive", &"limit"] else 1)
			"player":
				goal["player"] = (_fields[field] as OptionButton).selected + 1
			"resource":
				goal["resource"] = (_fields[field] as OptionButton).selected
			"age":
				goal["count"] = (_fields[field] as OptionButton).selected + 1
			_:
				goal["kind"] = (_fields[field] as OptionButton).get_selected_metadata()
	if goal["type"] in [&"reach", &"protect"]:
		hide()
		pick_requested.emit(goal)
		return
	_world.goals.append(goal)
	_show_goals()
