class_name NetworkMenu
extends PanelContainer

## Lobby for network matches: hosting, joining and choosing a side. The rules
## of the match come from the start menu of the host.

signal start_requested(computers: int, are_allied: bool)

const SETTINGS_FILE: String = "user://mehrspieler.cfg"

var _name: LineEdit = LineEdit.new()
var _civ: OptionButton
var _team: SpinBox
var _address: LineEdit = LineEdit.new()
var _games: VBoxContainer = VBoxContainer.new()
var _entry: VBoxContainer = VBoxContainer.new()
var _lobby: VBoxContainer = VBoxContainer.new()
var _members: VBoxContainer = VBoxContainer.new()
var _summary: Label = Label.new()
var _status: Label = Label.new()
var _computers: SpinBox
var _allied: CheckBox = CheckBox.new()
var _host_row: HBoxContainer = HBoxContainer.new()
var _start: Button
var _own_summary: String = ""


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box: VBoxContainer = VBoxContainer.new()
	box.custom_minimum_size.x = 620.0
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var heading: Label = EditorDialog.make_label("Mehrspieler")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 26)
	box.add_child(heading)
	box.add_child(_build_person())
	_build_entry()
	box.add_child(_entry)
	_build_lobby()
	box.add_child(_lobby)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	box.add_child(_status)
	box.add_child(EditorDialog.make_button("Zurück", _leave))
	NetworkManager.lobby_changed.connect(_show_lobby)
	NetworkManager.games_found.connect(_show_games)
	NetworkManager.connection_failed.connect(func(reason: String) -> void:
		_show_entry()
		_status.text = reason)


func _build_person() -> GridContainer:
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 16)
	var civs: Array = ["Zufall"] + CivData.CIVS.keys().map(func(civ: StringName) -> String: return Texts.civ_name(civ))
	_civ = EditorDialog.make_choice(civs, 0)
	_team = EditorDialog.make_number(1, 1, MatchSettings.MAX_PLAYERS)
	_name.max_length = 24
	EditorDialog.add_row(form, "Dein Name", _name)
	EditorDialog.add_row(form, "Zivilisation", _civ)
	EditorDialog.add_row(form, "Team", _team)
	_civ.item_selected.connect(func(_index: int) -> void: _choose())
	_team.value_changed.connect(func(_value: float) -> void: _choose())
	return form


func _build_entry() -> void:
	_entry.add_theme_constant_override("separation", 8)
	_entry.add_child(EditorDialog.make_button("Neue Partie eröffnen", _host))
	_entry.add_child(EditorDialog.make_label("Partien im eigenen Netz:"))
	_entry.add_child(_games)
	var row: HBoxContainer = HBoxContainer.new()
	_address.placeholder_text = "Adresse des Spielleiters, zum Beispiel 192.168.0.12"
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_address)
	row.add_child(EditorDialog.make_button("Beitreten", func() -> void: _join(_address.text.strip_edges())))
	_entry.add_child(row)


func _build_lobby() -> void:
	_lobby.add_theme_constant_override("separation", 8)
	_lobby.add_child(_summary)
	_lobby.add_child(_members)
	_computers = EditorDialog.make_number(0, 0, MatchSettings.MAX_PLAYERS - 1)
	_allied.text = "Computer verbündet"
	_allied.focus_mode = Control.FOCUS_NONE
	_allied.button_pressed = true
	_host_row.add_theme_constant_override("separation", 14)
	_host_row.add_child(EditorDialog.make_label("Computergegner"))
	_host_row.add_child(_computers)
	_host_row.add_child(_allied)
	_start = EditorDialog.make_button("Partie starten", _request_start)
	_host_row.add_child(_start)
	_lobby.add_child(_host_row)


func open(summary: String) -> void:
	_own_summary = summary
	var file: ConfigFile = ConfigFile.new()
	file.load(SETTINGS_FILE)
	_name.text = file.get_value("person", "name", "Spieler")
	_address.text = file.get_value("person", "adresse", "")
	_show_entry()
	show()


func _show_entry() -> void:
	_status.text = ""
	_entry.show()
	_lobby.hide()
	_name.editable = true
	NetworkManager.search()
	_show_games()


func _show_games() -> void:
	for child: Node in _games.get_children():
		child.queue_free()
	if NetworkManager.found_games.is_empty():
		_games.add_child(EditorDialog.make_label("Noch keine gefunden."))
	for address: String in NetworkManager.found_games:
		_games.add_child(EditorDialog.make_button("%s (%s)" % [NetworkManager.found_games[address], address], _join.bind(address)))


func _remember_person() -> void:
	NetworkManager.my_name = _name.text.strip_edges() if _name.text.strip_edges() != "" else "Spieler"
	var file: ConfigFile = ConfigFile.new()
	file.set_value("person", "name", NetworkManager.my_name)
	file.set_value("person", "adresse", _address.text)
	file.save(SETTINGS_FILE)


func _chosen_civ() -> StringName:
	return CivData.RANDOM if _civ.selected == 0 else CivData.CIVS.keys()[_civ.selected - 1]


func _choose() -> void:
	NetworkManager.choose(_chosen_civ(), int(_team.value) - 1)


func _host() -> void:
	_remember_person()
	NetworkManager.summary = _own_summary
	if NetworkManager.host(_chosen_civ()):
		_choose()
		_status.text = "Andere sehen deine Partie im eigenen Netz. Über das Internet muss UDP-Anschluss %d zu diesem Rechner weitergeleitet sein. Adressen: %s" % [NetworkManager.PORT, ", ".join(_own_addresses())]


func _own_addresses() -> PackedStringArray:
	var result: PackedStringArray = []
	for address: String in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			result.append(address)
	return result


func _join(address: String) -> void:
	if address == "":
		_status.text = "Gib eine Adresse ein."
		return
	_address.text = address
	_remember_person()
	if NetworkManager.join(address, _chosen_civ()):
		_status.text = "Verbinde mit %s …" % address


func _show_lobby() -> void:
	if _lobby.visible == false:
		_status.text = "" if NetworkManager.is_host else "Der Spielleiter startet die Partie."
		if not NetworkManager.is_host:
			# The team chosen before joining counts as well.
			_choose.call_deferred()
	_entry.hide()
	_lobby.show()
	_name.editable = false
	_summary.text = NetworkManager.summary
	_host_row.visible = NetworkManager.is_host
	for child: Node in _members.get_children():
		child.queue_free()
	for id: int in NetworkManager.members:
		var member: Dictionary = NetworkManager.members[id]
		var civ: String = "Zufall" if member["civ"] == CivData.RANDOM else Texts.civ_name(member["civ"])
		_members.add_child(EditorDialog.make_label("•  %s   %s   Team %d%s" % [member["name"], civ, member["team"] + 1, "   (Spielleiter)" if id == 1 else ""]))


func _request_start() -> void:
	var computers: int = mini(int(_computers.value), MatchSettings.MAX_PLAYERS - NetworkManager.members.size())
	var teams: Dictionary[int, bool] = {}
	for member: Dictionary in NetworkManager.members.values():
		teams[member["team"]] = true
	if computers == 0 and teams.size() < 2:
		_status.text = "Es gibt noch keine Gegner. Wählt verschiedene Teams oder nehmt Computergegner dazu."
		return
	start_requested.emit(computers, _allied.button_pressed)


func _leave() -> void:
	hide()
	NetworkManager.close()
