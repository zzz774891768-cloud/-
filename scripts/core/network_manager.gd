extends Node

signal room_list_updated(rooms: Array)
signal connection_status(message: String, ok: bool)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal lobby_updated(players: Array)
signal match_started_by_host(map_id: int, mode_id: int, team_count: int, time_of_day: int)
signal peer_state_received(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, name: String)
signal peer_shot_received(peer_id: int, origin: Vector3, end_pos: Vector3)
signal peer_damage_received(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String)
signal door_state_received(door_id: int, is_open: bool)
signal kill_received(killer_team: String, killer_name: String, victim_name: String)
signal build_order_received(plot_id: int, tier: int, buyer_name: String)
signal seat_received(peer_id: int, vehicle_id: int, seat: int)
signal drive_received(peer_id: int, vehicle_id: int, pos: Vector3, yaw: float, speed: float)
signal swap_requested(peer_id: int)
signal swap_answered(peer_id: int, accepted: bool)

const GAME_PORT := 45455
const DISCOVERY_PORT := 45454
const MAX_PLAYERS := 12
const MAGIC := "IRONSQUAD_LAN_V3"

var _peer: ENetMultiplayerPeer = null
var _udp_server: PacketPeerUDP = null
var _udp_client: PacketPeerUDP = null
var _broadcast_timer: float = 0.0
var _prune_timer: float = 0.0
var is_hosting: bool = false
var is_scanning: bool = false
var in_lobby: bool = false
var discovered_rooms: Dictionary = {} # ip -> {name, mode, team_count, ip, time}
var connected_peers: Dictionary = {} # peer_id -> true
var lobby_players: Dictionary = {} # peer_id -> {id, name, team}

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _process(delta: float) -> void:
	if is_hosting and _udp_server != null:
		_broadcast_timer += delta
		if _broadcast_timer >= 1.2:
			_broadcast_timer = 0.0
			var payload := "%s|%s|%d|%d" % [MAGIC, GameState.player_name.replace("|", " "), GameState.game_mode, GameState.team_count]
			_udp_server.set_dest_address("255.255.255.255", DISCOVERY_PORT)
			_udp_server.put_packet(payload.to_utf8_buffer())
	if is_scanning and _udp_client != null:
		var changed := false
		while _udp_client.get_available_packet_count() > 0:
			var pkt := _udp_client.get_packet()
			var sender_ip := _udp_client.get_packet_ip()
			var msg := pkt.get_string_from_utf8()
			var parts := msg.split("|")
			if parts.size() >= 3 and parts[0] == MAGIC:
				var tc := int(parts[3]) if parts.size() >= 4 else 2
				discovered_rooms[sender_ip] = {
					"ip": sender_ip,
					"name": parts[1],
					"mode": int(parts[2]),
					"team_count": clampi(tc, 2, 4),
					"time": Time.get_ticks_msec()
				}
				changed = true
		_prune_timer += delta
		if changed or _prune_timer >= 2.0:
			_prune_timer = 0.0
			_emit_clean_rooms()

func _emit_clean_rooms() -> void:
	var now := Time.get_ticks_msec()
	var list: Array = []
	for ip in discovered_rooms.keys():
		var info: Dictionary = discovered_rooms[ip]
		if now - int(info["time"]) < 6000:
			list.append(info)
		else:
			discovered_rooms.erase(ip)
	room_list_updated.emit(list)

func _emit_lobby_list() -> void:
	var list: Array = []
	for pid in lobby_players.keys():
		list.append(lobby_players[pid])
	lobby_updated.emit(list)

func host_room() -> bool:
	leave_room()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(GAME_PORT, MAX_PLAYERS)
	if err != OK:
		connection_status.emit("تعذر إنشاء الغرفة المحلية", false)
		return false
	multiplayer.multiplayer_peer = _peer
	is_hosting = true
	in_lobby = true
	GameState.is_multiplayer = true
	var my_id := get_my_peer_id()
	lobby_players[my_id] = {"id": my_id, "name": GameState.player_name, "team": GameState.player_team}
	_emit_lobby_list()
	_udp_server = PacketPeerUDP.new()
	_udp_server.set_broadcast_enabled(true)
	connection_status.emit("تم إنشاء الغرفة المحلية (%d فرق • المنفذ %d)" % [GameState.team_count, GAME_PORT], true)
	return true

func start_scanning() -> void:
	stop_scanning()
	discovered_rooms.clear()
	_udp_client = PacketPeerUDP.new()
	var err := _udp_client.bind(DISCOVERY_PORT)
	if err == OK:
		is_scanning = true

func stop_scanning() -> void:
	is_scanning = false
	if _udp_client != null:
		_udp_client.close()
		_udp_client = null

func join_room(ip: String) -> bool:
	stop_scanning()
	leave_room()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip.strip_edges(), GAME_PORT)
	if err != OK:
		connection_status.emit("تعذر الاتصال بعنوان الغرفة: %s" % ip, false)
		return false
	multiplayer.multiplayer_peer = _peer
	in_lobby = true
	GameState.is_multiplayer = true
	connection_status.emit("جاري الاتصال بالغرفة %s..." % ip, true)
	return true

func leave_room() -> void:
	is_hosting = false
	in_lobby = false
	GameState.is_multiplayer = false
	connected_peers.clear()
	lobby_players.clear()
	_emit_lobby_list()
	if _udp_server != null:
		_udp_server.close()
		_udp_server = null
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func get_local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			out.append(ip)
	return out

func get_my_peer_id() -> int:
	if multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()

func announce_lobby_info() -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var my_id := get_my_peer_id()
	lobby_players[my_id] = {"id": my_id, "name": GameState.player_name, "team": GameState.player_team}
	_emit_lobby_list()
	rpc("_rpc_lobby_player", my_id, GameState.player_name, GameState.player_team)

func start_host_match() -> void:
	if not is_hosting or _peer == null:
		return
	in_lobby = false
	rpc("_rpc_match_start", GameState.selected_map, GameState.game_mode, GameState.team_count, GameState.time_of_day)
	get_tree().change_scene_to_file("res://scenes/game_world.tscn")

func broadcast_player_state(pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	rpc("_rpc_player_state", get_my_peer_id(), pos, yaw, hp, team, pname)

func broadcast_shot(origin: Vector3, end_pos: Vector3) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	rpc("_rpc_player_shot", get_my_peer_id(), origin, end_pos)

func broadcast_door_state(door_id: int, is_open: bool) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	rpc("_rpc_door_state", door_id, is_open)

func broadcast_build_order(plot_id: int, tier: int, buyer_name: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	rpc("_rpc_build_order", plot_id, tier, buyer_name)

func broadcast_kill(killer_team: String, killer_name: String, victim_name: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	rpc("_rpc_kill_event", killer_team, killer_name, victim_name)

func send_damage_to_peer(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	rpc_id(target_peer_id, "_rpc_apply_damage", target_peer_id, amount, attacker_name, attacker_team)

@rpc("any_peer", "reliable")
func _rpc_lobby_player(peer_id: int, pname: String, team: String) -> void:
	lobby_players[peer_id] = {"id": peer_id, "name": pname, "team": team}
	_emit_lobby_list()

@rpc("authority", "reliable")
func _rpc_match_start(map_id: int, mode_id: int, tc: int, tod: int) -> void:
	in_lobby = false
	GameState.selected_map = clampi(map_id, 0, 1)
	GameState.game_mode = clampi(mode_id, 0, 4)
	GameState.team_count = clampi(tc, 2, 4)
	GameState.time_of_day = clampi(tod, 0, 2)
	GameState.ensure_valid_player_team()
	match_started_by_host.emit(GameState.selected_map, GameState.game_mode, GameState.team_count, GameState.time_of_day)
	get_tree().change_scene_to_file("res://scenes/game_world.tscn")

@rpc("any_peer", "unreliable_ordered")
func _rpc_player_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if peer_id != get_my_peer_id():
		peer_state_received.emit(peer_id, pos, yaw, hp, team, pname)

@rpc("any_peer", "unreliable")
func _rpc_player_shot(peer_id: int, origin: Vector3, end_pos: Vector3) -> void:
	if peer_id != get_my_peer_id():
		peer_shot_received.emit(peer_id, origin, end_pos)

@rpc("any_peer", "reliable")
func _rpc_apply_damage(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	peer_damage_received.emit(target_peer_id, amount, attacker_name, attacker_team)

@rpc("any_peer", "reliable")
func _rpc_door_state(door_id: int, is_open: bool) -> void:
	door_state_received.emit(door_id, is_open)

@rpc("any_peer", "reliable")
func _rpc_kill_event(killer_team: String, killer_name: String, victim_name: String) -> void:
	kill_received.emit(killer_team, killer_name, victim_name)

@rpc("any_peer", "reliable")
func _rpc_build_order(plot_id: int, tier: int, buyer_name: String) -> void:
	build_order_received.emit(plot_id, tier, buyer_name)

func send_seat(vehicle_id: int, seat: int) -> void:
	if GameState.is_multiplayer and _peer != null:
		rpc("_rpc_seat", vehicle_id, seat)

func send_drive(vehicle_id: int, pos: Vector3, yaw: float, speed: float) -> void:
	if GameState.is_multiplayer and _peer != null:
		rpc("_rpc_drive", vehicle_id, pos, yaw, speed)

func send_swap_request(driver_peer: int) -> void:
	if GameState.is_multiplayer and _peer != null:
		rpc_id(driver_peer, "_rpc_swap_request")

func send_swap_answer(peer_id: int, accepted: bool) -> void:
	if GameState.is_multiplayer and _peer != null:
		rpc_id(peer_id, "_rpc_swap_answer", accepted)

@rpc("any_peer", "reliable")
func _rpc_seat(vehicle_id: int, seat: int) -> void:
	seat_received.emit(multiplayer.get_remote_sender_id(), vehicle_id, seat)

@rpc("any_peer", "unreliable_ordered")
func _rpc_drive(vehicle_id: int, pos: Vector3, yaw: float, speed: float) -> void:
	drive_received.emit(multiplayer.get_remote_sender_id(), vehicle_id, pos, yaw, speed)

@rpc("any_peer", "reliable")
func _rpc_swap_request() -> void:
	swap_requested.emit(multiplayer.get_remote_sender_id())

@rpc("any_peer", "reliable")
func _rpc_swap_answer(accepted: bool) -> void:
	swap_answered.emit(multiplayer.get_remote_sender_id(), accepted)

func _on_peer_connected(id: int) -> void:
	connected_peers[id] = true
	peer_joined.emit(id)
	announce_lobby_info()

func _on_peer_disconnected(id: int) -> void:
	connected_peers.erase(id)
	lobby_players.erase(id)
	_emit_lobby_list()
	peer_left.emit(id)

func _on_connected_to_server() -> void:
	connection_status.emit("تم الانضمام لغرفة الانتظار! اختر فرقتك وانتظر المضيف للبدء.", true)
	announce_lobby_info()

func _on_connection_failed() -> void:
	connection_status.emit("فشل الاتصال — تأكد أنكم على نفس الواي فاي أو نقطة الاتصال", false)
	leave_room()

func _on_server_disconnected() -> void:
	leave_room()
	if get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/main_menu.tscn":
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
