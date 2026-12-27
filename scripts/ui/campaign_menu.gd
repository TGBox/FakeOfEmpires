class_name CampaignMenu
extends PanelContainer

## Lists all campaigns with their missions. A mission opens once the one before
## it has been won.

var _box: VBoxContainer = VBoxContainer.new()


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)


func open() -> void:
	for child: Node in _box.get_children():
		child.queue_free()
	_box.add_child(_label("Kampagnen", 26, HORIZONTAL_ALIGNMENT_CENTER))
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	_box.add_child(columns)
	for campaign: StringName in Campaigns.CAMPAIGNS:
		columns.add_child(_column(campaign))
	var back: Button = Button.new()
	back.text = "Zurück"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(hide)
	_box.add_child(back)
	show()


func _column(campaign: StringName) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = 300.0
	column.add_theme_constant_override("separation", 6)
	column.add_child(_label(Campaigns.CAMPAIGNS[campaign]["title"], 19))
	var text: Label = _label(Campaigns.CAMPAIGNS[campaign]["text"], 14)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(300.0, 66.0)
	column.add_child(text)
	var won: int = CampaignProgress.won(campaign)
	for index: int in Campaigns.mission_count(campaign):
		var button: Button = Button.new()
		button.text = "%d. %s%s" % [index + 1, Campaigns.mission(campaign, index)["title"], "  ✔" if index < won else ""]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = index > won
		button.pressed.connect(GameManager.start_mission.bind(campaign, index))
		column.add_child(button)
	return column


func _label(text: String, font_size: int, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", font_size)
	return label
