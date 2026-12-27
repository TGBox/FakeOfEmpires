extends Node

## Autoload for matches over the network. All computers run the same
## simulation; only commands travel. The host collects them and hands them out
## in turns, so that everybody executes them in the same tick.

signal lobby_changed
signal games_found
signal connection_failed(reason: String)
## A line for the players, such as a chat message or somebody leaving.
signal message(text: String)

const PORT: int = 24517
const SEARCH_PORT: int = 24518
const SEARCH_MARK: String = "FakeOfEmpires"
const ANNOUNCE_SECONDS: float = 1.5
const TICKS_PER_TURN: int = 2
const REPORT_TICKS: int = 20
## The host waits for computers that are further behind than this.
const MAX_LAG_TICKS: int = 80
const MAX_WORLD_BYTES: int = 64 * 1024 * 1024
const MAX_TEXT: int = 120

var is_active: bool = false
var is_host: bool = false
var is_playing: bool = false
## Per connected computer: name, civ and team. Only complete for everybody in
## the lobby; the host keeps it up to date.
var members: Dictionary[int, Dictionary] = {}
var my_name: String = "Spieler"
## Description of the match in the lobby.
var summary: String = ""
## Games in the local network: address to name.
var found_games: Dictionary[String, String] = {}

var _seats: Dictionary[int, int] = {}
var _turns: Array[Array] = []
var _collected: Array[Dictionary] = []
var _epoch: int = 0
var _checksums: Dictionary[int, int] = {}
var _progress: Dictionary[int, int] = {}
var _needs_resync: bool = false
var _announcer: PacketPeerUDP = null
var _listener: PacketPeerUDP = null
var _announce_wait: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _fail("Der Spielleiter ist nicht erreichbar."))
	multiplayer.server_disconnected.connect(_on_host_lost)


func _process(delta: float) -> void:
	if _announcer != null:
		_announce_wait -= delta
		if _announce_wait <= 0.0:
			_announce_wait = ANNOUNCE_SECONDS
			_announcer.put_packet(("%s|%s" % [SEARCH_MARK, my_name]).to_utf8_buffer())
	if _listener != null:
		while _listener.get_available_packet_count() > 0:
			var parts: PackedStringArray = _listener.get_packet().get_string_from_utf8().split("|", true, 1)
			var address: String = _listener.get_packet_ip()
			if parts.size() == 2 and parts[0] == SEARCH_MARK and not found_games.has(address):
				found_games[address] = parts[1].left(24)
				games_found.emit()


# --- lobby ------------------------------------------------------------------

func host(civ: StringName) -> bool:
	close()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	if peer.create_server(PORT, MatchSettings.MAX_PLAYERS - 1) != OK:
		_fail("Der Anschluss %d ist belegt." % PORT)
		return false
	multiplayer.multiplayer_peer = peer
	is_active = true
	is_host = true
	members[1] = {"name": my_name, "civ": civ, "team": 0}
	_announcer = PacketPeerUDP.new()
	_announcer.set_broadcast_enabled(true)
	_announcer.set_dest_address("255.255.255.255", SEARCH_PORT)
	lobby_changed.emit()
	return true


func join(address: String, civ: StringName) -> bool:
	close()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	if peer.create_client(address, PORT) != OK:
		_fail("Die Adresse ist ungültig.")
		return false
	multiplayer.multiplayer_peer = peer
	is_active = true
	members[0] = {"name": my_name, "civ": civ, "team": 0}
	return true


func close() -> void:
	stop_search()
	if _announcer != null:
		_announcer.close()
		_announcer = null
	if is_active:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_active = false
	is_host = false
	is_playing = false
	members.clear()
	_seats.clear()
	_forget_turns()


func search() -> void:
	found_games.clear()
	if _listener == null:
		_listener = PacketPeerUDP.new()
		if _listener.bind(SEARCH_PORT) != OK:
			_listener = null


func stop_search() -> void:
	if _listener != null:
		_listener.close()
		_listener = null


func _fail(reason: String) -> void:
	close()
	connection_failed.emit(reason)


func _version() -> String:
	return ProjectSettings.get_setting("application/config/version")


func _on_connected() -> void:
	var me: Dictionary = members[0]
	members.clear()
	_introduce.rpc_id(1, _version(), me["name"], me["civ"], me["team"])


## Changes the own entry in the lobby.
func choose(civ: StringName, team: int) -> void:
	if is_host:
		_set_member(1, my_name, civ, team)
	elif is_active and not members.is_empty():
		_introduce.rpc_id(1, _version(), my_name, civ, team)


@rpc("any_peer", "call_remote", "reliable")
func _introduce(version: String, name: String, civ: StringName, team: int) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if not is_host:
		return
	if version != _version():
		_reject.rpc_id(sender, "Der Spielleiter hat Version %s, du hast %s." % [_version(), version])
	elif is_playing:
		_reject.rpc_id(sender, "Die Partie läuft bereits.")
	else:
		_set_member(sender, name, civ, team)


func _set_member(id: int, name: String, civ: StringName, team: int) -> void:
	members[id] = {
		"name": name.strip_edges().left(24), "civ": civ if CivData.CIVS.has(civ) else CivData.RANDOM,
		"team": clampi(team, 0, MatchSettings.MAX_PLAYERS - 1),
	}
	publish_lobby()


## Sends the lobby to everybody. Only for the host.
func publish_lobby() -> void:
	_show_lobby.rpc(members, summary)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _show_lobby(new_members: Dictionary, new_summary: String) -> void:
	members.assign(new_members)
	summary = new_summary
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _reject(reason: String) -> void:
	_fail(reason)


## Starts the match for everybody in the lobby. Computer players get the seats
## after the people.
func start(settings: MatchSettings, computers: int, are_computers_allied: bool) -> void:
	settings.teams.clear()
	settings.civs.clear()
	settings.names.clear()
	_seats.clear()
	for id: int in members:
		_seats[id] = settings.teams.size()
		settings.teams.append(members[id]["team"])
		settings.civs.append(members[id]["civ"])
		settings.names.append(members[id]["name"])
	settings.humans = members.size()
	for index: int in mini(computers, MatchSettings.MAX_PLAYERS - members.size()):
		settings.teams.append(MatchSettings.MAX_PLAYERS + (0 if are_computers_allied else index))
		settings.civs.append(CivData.RANDOM)
	if _announcer != null:
		_announcer.close()
		_announcer = null
	_send_world(MapGenerator.create_world(settings))


func _send_world(world: SimWorld) -> void:
	_begin.rpc(var_to_bytes(SimSave.to_data(world)).compress(FileAccess.COMPRESSION_GZIP), _seats, _epoch + 1)


## Everybody, the host included, plays the world that comes out of the same
## bytes. That way differences in creating the map cannot matter.
@rpc("authority", "call_local", "reliable")
func _begin(bytes: PackedByteArray, seats: Dictionary, epoch: int) -> void:
	var data: Variant = bytes_to_var(bytes.decompress_dynamic(MAX_WORLD_BYTES, FileAccess.COMPRESSION_GZIP))
	var world: SimWorld = SimSave.from_data(data) if data is Dictionary else null
	if world == null:
		_fail("Die Partie konnte nicht übertragen werden.")
		return
	_forget_turns()
	_epoch = epoch
	_seats.assign(seats)
	for id: int in _seats:
		if id != 1:
			_progress[id] = world.tick_count
	world.settings.person = _seats[multiplayer.get_unique_id()]
	is_playing = true
	GameManager.continue_match(world)


func _forget_turns() -> void:
	_turns.clear()
	_collected.clear()
	_checksums.clear()
	_progress.clear()
	_needs_resync = false


# --- turns ------------------------------------------------------------------

func send_command(command: Dictionary) -> void:
	if is_host:
		_collect(1, command)
	else:
		_collect_from.rpc_id(1, command, _epoch)


@rpc("any_peer", "call_remote", "reliable")
func _collect_from(command: Dictionary, epoch: int) -> void:
	if is_host and epoch == _epoch:
		_collect(multiplayer.get_remote_sender_id(), command)


func _collect(sender: int, command: Dictionary) -> void:
	if is_playing and _seats.has(sender):
		command["player"] = _seats[sender]
		_collected.append(command)


## Prepares a world for the next tick. Returns false when the turn has not
## arrived yet.
func prepare_tick(world: SimWorld) -> bool:
	if world.tick_count % TICKS_PER_TURN != 0:
		return true
	if is_host:
		if _needs_resync:
			_needs_resync = false
			_send_world.call_deferred(world)
			return false
		if _progress.values().any(func(tick: int) -> bool: return world.tick_count - tick > MAX_LAG_TICKS):
			return false
		_receive_turn.rpc(_collected, _epoch)
		_collected = []
	if _turns.is_empty():
		return false
	if world.tick_count % REPORT_TICKS == 0:
		_check_in(world)
	for command: Dictionary in _turns.pop_front():
		if command["type"] == SimWorld.ABANDON or SimCommand.is_valid(world, command):
			world.issue(command)
	return true


@rpc("authority", "call_local", "reliable")
func _receive_turn(commands: Array, epoch: int) -> void:
	if epoch == _epoch:
		_turns.append(commands)


## Computers that have fallen behind run a little faster.
func catch_up_speed() -> float:
	return 1.0 if is_host else 1.0 + clampf((_turns.size() - 2) * 0.15, 0.0, 3.0)


func _check_in(world: SimWorld) -> void:
	if is_host:
		_checksums[world.tick_count] = world.checksum()
		_checksums.erase(world.tick_count - MAX_LAG_TICKS * 2)
	else:
		_report.rpc_id(1, world.tick_count, world.checksum(), _epoch)


@rpc("any_peer", "call_remote", "reliable")
func _report(tick: int, checksum: int, epoch: int) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if not is_host or epoch != _epoch or not _progress.has(sender):
		return
	_progress[sender] = tick
	if _checksums.has(tick) and _checksums[tick] != checksum:
		push_warning("Computer %d ist bei Tick %d nicht mehr synchron." % [sender, tick])
		_needs_resync = true


# --- pause, speed and chat --------------------------------------------------

func request_pause(is_paused: bool) -> void:
	_set_pace.rpc(is_paused, GameManager.speed_index)


## Only the host changes the speed.
func request_speed(index: int) -> void:
	if is_host:
		_set_pace.rpc(GameManager.is_paused, index)


@rpc("any_peer", "call_local", "reliable")
func _set_pace(is_paused: bool, speed_index: int) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if is_paused != GameManager.is_paused:
		message.emit("%s hat das Spiel %s." % [_name_of(sender), "angehalten" if is_paused else "fortgesetzt"])
	GameManager.apply_pace(is_paused, speed_index if sender == 1 else GameManager.speed_index)


func chat(text: String) -> void:
	text = text.strip_edges()
	if text != "":
		_receive_chat.rpc(text.left(MAX_TEXT))


@rpc("any_peer", "call_local", "reliable")
func _receive_chat(text: String) -> void:
	message.emit("%s: %s" % [_name_of(multiplayer.get_remote_sender_id()), text.left(MAX_TEXT)])


func _name_of(id: int) -> String:
	return members[id]["name"] if members.has(id) else "Jemand"


# --- leaving ----------------------------------------------------------------

func _on_peer_left(id: int) -> void:
	if not is_host or not members.has(id):
		return
	var name: String = _name_of(id)
	members.erase(id)
	_progress.erase(id)
	if is_playing:
		_collected.append({"type": SimWorld.ABANDON, "player": _seats[id]})
		_tell.rpc("%s hat die Partie verlassen. Der Computer übernimmt." % name)
	else:
		publish_lobby()


@rpc("authority", "call_local", "reliable")
func _tell(text: String) -> void:
	message.emit(text)


## The match goes on alone against the computer.
func _on_host_lost() -> void:
	var was_playing: bool = is_playing
	if not was_playing:
		_fail("Der Spielleiter hat die Verbindung getrennt.")
		return
	close()
	GameManager.go_on_alone()
	message.emit("Die Verbindung ist abgebrochen. Der Computer übernimmt deine Mitspieler.")
