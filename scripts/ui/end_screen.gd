class_name EndScreen
extends PanelContainer

## Shows who has won and how all players did.

const REASONS: Dictionary = {
	&"conquest": "durch Eroberung",
	&"wonder": "durch ein Weltwunder",
	&"artifacts": "durch den Besitz aller Artefakte",
	&"ruins": "durch den Besitz aller Ruinen",
	&"defeat": "",
	&"goals": "",
	&"cheat": "",
}
const COLUMNS: Array[String] = ["", "Militär", "Wirtschaft", "Technologie", "Gesamt"]

@onready var _title: Label = $Box/Title
@onready var _next: Button = $Box/Buttons/Next
@onready var _table: GridContainer = $Box/Table


func _ready() -> void:
	hide()
	$Box/Buttons/Continue.pressed.connect(func() -> void:
		hide()
		GameManager.set_paused(false))
	$Box/Buttons/Again.pressed.connect(GameManager.restart_match)
	_next.pressed.connect(func() -> void: GameManager.start_mission(GameManager.settings.campaign, GameManager.settings.mission + 1))
	$Box/Buttons/Menu.pressed.connect(GameManager.open_menu)


func open(world: SimWorld, has_won: bool, reason: StringName) -> void:
	_title.text = ("Du hast %s gewonnen!" if has_won else "Du hast %s verloren.") % REASONS[reason]
	_title.text = _title.text.replace("  ", " ")
	var campaign: StringName = world.settings.campaign
	if has_won and campaign != &"":
		CampaignProgress.record(campaign, world.settings.mission)
	_next.visible = has_won and campaign != &"" and world.settings.mission + 1 < Campaigns.mission_count(campaign)
	for child: Node in _table.get_children():
		child.queue_free()
	for text: String in COLUMNS:
		_add_cell(text, Color(0.95, 0.85, 0.6))
	for player: int in world.players.size():
		var color: Color = WorldView.PLAYER_COLORS[player].lightened(0.3)
		var score: Dictionary = SimVictory.score(world, player)
		_add_cell(Texts.player_name(player), color)
		for key: String in ["military", "economy", "technology", "total"]:
			_add_cell(str(score[key]), Color.WHITE)
	show()
	GameManager.set_paused(true)


func _add_cell(text: String, color: Color) -> void:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	_table.add_child(label)
