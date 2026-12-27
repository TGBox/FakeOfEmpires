class_name EditorDialog
extends PanelContainer

## Window with a title, some content and a button that closes it.

signal closed

var box: VBoxContainer = VBoxContainer.new()


func _init(title: String, close_text: String = "Fertig") -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var outer: VBoxContainer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	add_child(outer)
	var heading: Label = make_label(title)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 22)
	outer.add_child(heading)
	box.add_theme_constant_override("separation", 10)
	outer.add_child(box)
	outer.add_child(make_button(close_text, close))


func close() -> void:
	hide()
	closed.emit()


static func make_label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	return label


static func make_button(text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


static func make_choice(options: Array, selected: int) -> OptionButton:
	var choice: OptionButton = OptionButton.new()
	choice.focus_mode = Control.FOCUS_NONE
	for option: String in options:
		choice.add_item(option)
	choice.select(selected)
	return choice


static func make_number(value: int, minimum: int, maximum: int, step: int = 1) -> SpinBox:
	var number: SpinBox = SpinBox.new()
	number.min_value = minimum
	number.max_value = maximum
	number.step = step
	number.value = value
	return number


static func add_row(form: GridContainer, text: String, field: Control) -> void:
	form.add_child(make_label(text))
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(field)
