class_name Briefing
extends PanelContainer

## Introduction, goals and a hint for a scenario.

var _title: Label = Label.new()
var _text: Label = Label.new()


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 26)
	box.add_child(_title)
	_text.custom_minimum_size.x = 560.0
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_text)
	var start: Button = Button.new()
	start.text = "Los geht's"
	start.focus_mode = Control.FOCUS_NONE
	start.pressed.connect(close)
	box.add_child(start)


func open(world: SimWorld) -> void:
	var settings: MatchSettings = world.settings
	_title.text = settings.title
	var lines: PackedStringArray = [settings.briefing, ""]
	for goal: Dictionary in world.goals:
		lines.append("•  " + Texts.goal(world, goal))
	if settings.hint != "":
		lines.append_array(["", "Tipp: " + settings.hint])
	_text.text = "\n".join(lines)
	show()
	GameManager.set_paused(true)


func close() -> void:
	hide()
	GameManager.set_paused(false)
