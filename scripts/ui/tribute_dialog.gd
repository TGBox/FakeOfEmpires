class_name TributeDialog
extends PanelContainer

## Sends resources to other players in steps of a hundred.

const AMOUNT: int = 100

var _world: SimWorld
var _rows: GridContainer = GridContainer.new()
var _fee: Label = Label.new()


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title: Label = Label.new()
	title.text = "Tribut"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	_rows.columns = GameData.RESOURCE_COUNT + 1
	_rows.add_theme_constant_override("h_separation", 10)
	box.add_child(_rows)
	box.add_child(_fee)
	var close: Button = Button.new()
	close.text = "Schließen"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	box.add_child(close)


func open(world: SimWorld) -> void:
	_world = world
	for child: Node in _rows.get_children():
		child.queue_free()
	for player: int in world.players.size():
		if player == PlayerInput.local_player or world.players[player].is_defeated:
			continue
		var name: Label = Label.new()
		name.text = Texts.player_name(player)
		name.add_theme_color_override("font_color", WorldView.PLAYER_COLORS[player].lightened(0.3))
		_rows.add_child(name)
		for type: int in GameData.RESOURCE_COUNT:
			var button: Button = Button.new()
			button.text = "%d %s" % [AMOUNT, Texts.RESOURCES[type]]
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(_send.bind(player, type))
			_rows.add_child(button)
	var has_fee: bool = not world.players[PlayerInput.local_player].has_coinage
	_fee.text = "Zusätzlich gehen 25 % als Gebühr verloren, bis du die Münzprägung kennst." if has_fee else "Mit der Münzprägung entfällt die Gebühr."
	show()


func _send(receiver: int, type: int) -> void:
	GameManager.issue(_world, {"type": &"tribute", "player": PlayerInput.local_player, "receiver": receiver, "resource": type, "amount": AMOUNT})
