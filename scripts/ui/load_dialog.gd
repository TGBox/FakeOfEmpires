class_name LoadDialog
extends PanelContainer

## Lists saved matches to continue or delete.

signal closed
## Emitted with the chosen name when the folder does not hold saved matches.
signal chosen(name: String)

@export var folder: String = SaveStore.FOLDER
@export var title: String = "Spiel laden"
@export var action: String = "Laden"

var _list: ItemList = ItemList.new()
var _load_button: Button = Button.new()
var _delete_button: Button = Button.new()
var _message: Label = Label.new()


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var heading: Label = Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 22)
	box.add_child(heading)
	_list.custom_minimum_size = Vector2(460, 260)
	_list.item_activated.connect(func(_index: int) -> void: _load_selected())
	_list.item_selected.connect(func(_index: int) -> void: _update_buttons())
	box.add_child(_list)
	_message.hide()
	box.add_child(_message)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_load_button.text = action
	_load_button.pressed.connect(_load_selected)
	_delete_button.text = "Löschen"
	_delete_button.pressed.connect(_delete_selected)
	var back: Button = Button.new()
	back.text = "Zurück"
	back.pressed.connect(close)
	for button: Button in [_load_button, _delete_button, back]:
		button.focus_mode = Control.FOCUS_NONE
		row.add_child(button)


func open() -> void:
	_fill()
	_message.hide()
	show()


func close() -> void:
	hide()
	closed.emit()


func _fill() -> void:
	_list.clear()
	for name: String in SaveStore.list(folder):
		_list.add_item(name)
	if _list.item_count > 0:
		_list.select(0)
	_update_buttons()


func _update_buttons() -> void:
	var is_empty: bool = _list.get_selected_items().is_empty()
	_load_button.disabled = is_empty
	_delete_button.disabled = is_empty


func _selected() -> String:
	return _list.get_item_text(_list.get_selected_items()[0])


func _load_selected() -> void:
	if folder != SaveStore.FOLDER:
		chosen.emit(_selected())
		return
	var world: SimWorld = SaveStore.load_world(_selected())
	if world == null:
		_message.text = "Dieser Spielstand lässt sich nicht öffnen."
		_message.show()
	else:
		GameManager.continue_match(world)


func _delete_selected() -> void:
	SaveStore.delete(_selected(), folder)
	_fill()
