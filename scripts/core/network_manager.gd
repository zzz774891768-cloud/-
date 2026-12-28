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
var _peer_latest_states: Dictionary = {} # peer_id -> most recent accepted player state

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

func _send_lobby_snapshot(peer_id: int) -> void:
	if not multiplayer.is_server() or peer_id <= 1:
		return
	# العميل الجديد لا يستلم تلقائياً إدخالات اللاعبين الذين سبقوه؛ نرسل القائمة كاملة له.
	for peer_value in lobby_players.keys():
		var info: Dictionary = lobby_players[peer_value]
		rpc_id(peer_id, "_rpc_lobby_player", int(info.get("id", peer_value)), str(info.get("name", "لاعب")), str(info.get("team", "blue")))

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
	_peer_latest_states.clear()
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
	var my_id: int = get_my_peer_id()
	if multiplayer.is_server():
		lobby_players[my_id] = {"id": my_id, "name": GameState.player_name, "team": GameState.player_team}
		_emit_lobby_list()
		rpc("_rpc_lobby_player", my_id, GameState.player_name, GameState.player_team)
	else:
		rpc_id(1, "_rpc_submit_lobby_player", my_id, GameState.player_name, GameState.player_team)

func start_host_match() -> void:
	if not is_hosting or _peer == null:
		return
	in_lobby = false
	rpc("_rpc_match_start", GameState.selected_map, GameState.game_mode, GameState.team_count, GameState.time_of_day)
	Loader.call_deferred("go", "res://scenes/game_world.tscn")

func broadcast_player_state(pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var my_id: int = get_my_peer_id()
	if multiplayer.is_server():
		rpc("_rpc_player_state", my_id, pos, yaw, hp, team, pname)
	else:
		# العملاء يرسلون إلى المضيف فقط؛ المضيف يعيد بث الحالة إلى بقية العملاء.
		rpc_id(1, "_rpc_submit_player_state", my_id, pos, yaw, hp, team, pname)

# إعلان موثوق مرة واحدة بعد اكتمال إنشاء عالم المباراة، حتى لا يعتمد ظهور
# اللاعب على حزمة حركة غير موثوقة وصلت أثناء تحميل المشهد عند الطرف الآخر.
func announce_player_presence(pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var my_id: int = get_my_peer_id()
	if multiplayer.is_server():
		rpc("_rpc_player_presence", my_id, pos, yaw, hp, team, pname)
	else:
		rpc_id(1, "_rpc_submit_player_presence", my_id, pos, yaw, hp, team, pname)

func get_peer_state_snapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for peer_value in _peer_latest_states.keys():
		var state: Dictionary = _peer_latest_states[peer_value]
		snapshot.append(state.duplicate())
	return snapshot

func _record_peer_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if peer_id <= 0 or peer_id == get_my_peer_id():
		return
	var state: Dictionary = {
		"peer_id": peer_id,
		"pos": pos,
		"yaw": yaw,
		"hp": hp,
		"team": team,
		"name": pname
	}
	_peer_latest_states[peer_id] = state
	peer_state_received.emit(peer_id, pos, yaw, hp, team, pname)

func broadcast_shot(origin: Vector3, end_pos: Vector3) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var sender_id: int = get_my_peer_id()
	if multiplayer.is_server():
		rpc("_rpc_player_shot", sender_id, origin, end_pos)
	else:
		# العميل لا يملك اتصال ENet مباشراً ببقية العملاء؛ يرسل للمضيف ليعيد البث.
		rpc_id(1, "_rpc_submit_player_shot", sender_id, origin, end_pos)

func broadcast_door_state(door_id: int, is_open: bool) -> void:
	if not GameState.is_multiplayer or _peer == null or door_id < 0:
		return
	if multiplayer.is_server():
		rpc("_rpc_door_state", get_my_peer_id(), door_id, is_open)
	else:
		rpc_id(1, "_rpc_submit_door_state", door_id, is_open)

func broadcast_build_order(plot_id: int, tier: int, buyer_name: String) -> void:
	if not GameState.is_multiplayer or _peer == null or plot_id < 0:
		return
	var safe_tier: int = clampi(tier, 0, 2)
	if multiplayer.is_server():
		rpc("_rpc_build_order", plot_id, safe_tier, buyer_name.substr(0, 32))
	else:
		rpc_id(1, "_rpc_submit_build_order", plot_id, safe_tier, buyer_name.substr(0, 32))

func broadcast_kill(killer_team: String, killer_name: String, victim_name: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	if multiplayer.is_server():
		rpc("_rpc_kill_event", get_my_peer_id(), killer_team, killer_name.substr(0, 32), victim_name.substr(0, 32))
	else:
		rpc_id(1, "_rpc_submit_kill_event", killer_team, killer_name.substr(0, 32), victim_name.substr(0, 32))

func send_damage_to_peer(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if not GameState.is_multiplayer or _peer == null or target_peer_id <= 0:
		return
	if amount <= 0:
		return
	var safe_amount: int = mini(amount, 500)
	var safe_name: String = attacker_name.substr(0, 32)
	if multiplayer.is_server():
		_deliver_damage(target_peer_id, safe_amount, safe_name, attacker_team)
	else:
		if target_peer_id == get_my_peer_id():
			return
		# كل طلب ضرر من عميل يمر عبر المضيف؛ العميل لا يستطيع استهداف عميل آخر مباشرة.
		rpc_id(1, "_rpc_submit_damage", target_peer_id, safe_amount, safe_name, attacker_team)

func _deliver_damage(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if target_peer_id == 1:
		peer_damage_received.emit(1, amount, attacker_name, attacker_team)
	elif connected_peers.has(target_peer_id):
		rpc_id(target_peer_id, "_rpc_apply_damage", target_peer_id, amount, attacker_name, attacker_team)

func _trusted_peer_profile(peer_id: int, fallback_name: String, fallback_team: String) -> Dictionary:
	var trusted_name: String = fallback_name.substr(0, 32)
	var trusted_team: String = fallback_team
	if _peer_latest_states.has(peer_id):
		var state: Dictionary = _peer_latest_states[peer_id]
		trusted_name = str(state.get("name", trusted_name)).substr(0, 32)
		trusted_team = str(state.get("team", trusted_team))
	elif lobby_players.has(peer_id):
		var lobby_info: Dictionary = lobby_players[peer_id]
		trusted_name = str(lobby_info.get("name", trusted_name)).substr(0, 32)
		trusted_team = str(lobby_info.get("team", trusted_team))
	if not GameState.ALL_TEAMS.has(trusted_team):
		trusted_team = "blue"
	return {"name": trusted_name, "team": trusted_team}

@rpc("any_peer", "reliable")
func _rpc_submit_lobby_player(peer_id: int, pname: String, team: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id:
		return
	var safe_name: String = pname.strip_edges().substr(0, 24)
	if safe_name.is_empty():
		safe_name = "لاعب %d" % peer_id
	var safe_team: String = team if GameState.get_active_teams().has(team) else GameState.ALL_TEAMS[0]
	lobby_players[peer_id] = {"id": peer_id, "name": safe_name, "team": safe_team}
	_emit_lobby_list()
	rpc("_rpc_lobby_player", peer_id, safe_name, safe_team)

@rpc("authority", "reliable")
func _rpc_lobby_player(peer_id: int, pname: String, team: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or peer_id <= 0:
		return
	var safe_name: String = pname.strip_edges().substr(0, 24)
	if safe_name.is_empty():
		safe_name = "لاعب %d" % peer_id
	var safe_team: String = team if GameState.get_active_teams().has(team) else GameState.ALL_TEAMS[0]
	lobby_players[peer_id] = {"id": peer_id, "name": safe_name, "team": safe_team}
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
	Loader.call_deferred("go", "res://scenes/game_world.tscn")

# يستقبل المضيف إعلان ظهور العميل، ثم يمرره كرسالة صادرة من سلطة المضيف.
@rpc("any_peer", "reliable")
func _rpc_submit_player_presence(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or peer_id != sender_id:
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)
	rpc("_rpc_player_presence", peer_id, pos, yaw, hp, team, pname)

@rpc("authority", "reliable")
func _rpc_player_presence(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)

# تحديثات الحركة تسلك المسار نفسه عبر المضيف، لكن بنمط غير موثوق ومرتب لتقليل التأخير.
@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_player_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or peer_id != sender_id:
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)
	rpc("_rpc_player_state", peer_id, pos, yaw, hp, team, pname)

@rpc("authority", "unreliable_ordered")
func _rpc_player_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)

@rpc("any_peer", "unreliable")
func _rpc_submit_player_shot(peer_id: int, origin: Vector3, end_pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id:
		return
	peer_shot_received.emit(peer_id, origin, end_pos)
	rpc("_rpc_player_shot", peer_id, origin, end_pos)

@rpc("authority", "unreliable")
func _rpc_player_shot(peer_id: int, origin: Vector3, end_pos: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or peer_id <= 0:
		return
	# مطلق النار شغّل الصوت والمؤثر محلياً؛ لا تعِد تشغيلهما عند وصول صدى المضيف.
	if peer_id != get_my_peer_id():
		peer_shot_received.emit(peer_id, origin, end_pos)

@rpc("any_peer", "reliable")
func _rpc_submit_damage(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or target_peer_id <= 0 or target_peer_id == sender_id:
		return
	if target_peer_id != 1 and not connected_peers.has(target_peer_id):
		return
	if amount <= 0:
		return
	var safe_amount: int = mini(amount, 500)
	var profile: Dictionary = _trusted_peer_profile(sender_id, attacker_name, attacker_team)
	_deliver_damage(target_peer_id, safe_amount, str(profile["name"]), str(profile["team"]))

@rpc("authority", "reliable")
func _rpc_apply_damage(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or target_peer_id != get_my_peer_id():
		return
	if amount > 0:
		peer_damage_received.emit(target_peer_id, mini(amount, 500), attacker_name.substr(0, 32), attacker_team)

@rpc("any_peer", "reliable")
func _rpc_submit_door_state(door_id: int, is_open: bool) -> void:
	if not multiplayer.is_server() or door_id < 0:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1:
		return
	# طبّق الحدث على المضيف ثم أرسله إلى بقية العملاء مع هوية مصدره.
	door_state_received.emit(door_id, is_open)
	rpc("_rpc_door_state", sender_id, door_id, is_open)

@rpc("authority", "reliable")
func _rpc_door_state(source_peer_id: int, door_id: int, is_open: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1 or source_peer_id <= 0 or door_id < 0:
		return
	# اللاعب الذي نفّذ الفتح/الإغلاق طبّقه محلياً بالفعل؛ لا نكرر صوته أو تأثيره.
	if source_peer_id != get_my_peer_id():
		door_state_received.emit(door_id, is_open)

@rpc("any_peer", "reliable")
func _rpc_submit_kill_event(killer_team: String, killer_name: String, victim_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1:
		return
	var profile: Dictionary = _trusted_peer_profile(sender_id, killer_name, killer_team)
	var trusted_team: String = str(profile["team"])
	var trusted_name: String = str(profile["name"])
	kill_received.emit(trusted_team, trusted_name, victim_name.substr(0, 32))
	rpc("_rpc_kill_event", sender_id, trusted_team, trusted_name, victim_name.substr(0, 32))

@rpc("authority", "reliable")
func _rpc_kill_event(source_peer_id: int, killer_team: String, killer_name: String, victim_name: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	# لا نكرر حدث القتل على الجهاز الذي أرسله؛ فقد سجله محلياً عند وقوعه.
	if source_peer_id != get_my_peer_id():
		kill_received.emit(killer_team, killer_name.substr(0, 32), victim_name.substr(0, 32))

@rpc("any_peer", "reliable")
func _rpc_submit_build_order(plot_id: int, tier: int, buyer_name: String) -> void:
	if not multiplayer.is_server() or plot_id < 0:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1:
		return
	var profile: Dictionary = _trusted_peer_profile(sender_id, buyer_name, "blue")
	var trusted_name: String = str(profile["name"])
	var safe_tier: int = clampi(tier, 0, 2)
	build_order_received.emit(plot_id, safe_tier, trusted_name)
	rpc("_rpc_build_order", plot_id, safe_tier, trusted_name)

@rpc("authority", "reliable")
func _rpc_build_order(plot_id: int, tier: int, buyer_name: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if plot_id >= 0:
		build_order_received.emit(plot_id, clampi(tier, 0, 2), buyer_name.substr(0, 32))

func send_seat(vehicle_id: int, seat: int) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var sender_id: int = get_my_peer_id()
	if multiplayer.is_server():
		rpc("_rpc_seat", sender_id, vehicle_id, seat)
	else:
		# عملاء ENet لا يتصلون ببعضهم مباشرة؛ المضيف يرحّل حالة المقعد.
		rpc_id(1, "_rpc_submit_seat", sender_id, vehicle_id, seat)

func send_drive(vehicle_id: int, pos: Vector3, yaw: float, speed: float) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var sender_id: int = get_my_peer_id()
	if multiplayer.is_server():
		rpc("_rpc_drive", sender_id, vehicle_id, pos, yaw, speed)
	else:
		# الحركة تمر عبر المضيف ثم تُبث إلى كل الأجهزة بدلاً من إرسالها لعملاء غير متصلين مباشرة.
		rpc_id(1, "_rpc_submit_drive", sender_id, vehicle_id, pos, yaw, speed)

func send_swap_request(driver_peer: int) -> void:
	if not GameState.is_multiplayer or _peer == null or driver_peer <= 0:
		return
	if multiplayer.is_server():
		rpc_id(driver_peer, "_rpc_swap_request", get_my_peer_id())
	else:
		rpc_id(1, "_rpc_submit_swap_request", driver_peer)

func send_swap_answer(peer_id: int, accepted: bool) -> void:
	if not GameState.is_multiplayer or _peer == null or peer_id <= 0:
		return
	if multiplayer.is_server():
		rpc_id(peer_id, "_rpc_swap_answer", get_my_peer_id(), accepted)
	else:
		rpc_id(1, "_rpc_submit_swap_answer", peer_id, accepted)

@rpc("any_peer", "reliable")
func _rpc_submit_seat(peer_id: int, vehicle_id: int, seat: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id:
		return
	seat_received.emit(sender_id, vehicle_id, seat)
	rpc("_rpc_seat", sender_id, vehicle_id, seat)

@rpc("authority", "reliable")
func _rpc_seat(peer_id: int, vehicle_id: int, seat: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	seat_received.emit(peer_id, vehicle_id, seat)

@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_drive(peer_id: int, vehicle_id: int, pos: Vector3, yaw: float, speed: float) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id:
		return
	drive_received.emit(sender_id, vehicle_id, pos, yaw, speed)
	rpc("_rpc_drive", sender_id, vehicle_id, pos, yaw, speed)

@rpc("authority", "unreliable_ordered")
func _rpc_drive(peer_id: int, vehicle_id: int, pos: Vector3, yaw: float, speed: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	drive_received.emit(peer_id, vehicle_id, pos, yaw, speed)

@rpc("any_peer", "reliable")
func _rpc_submit_swap_request(driver_peer: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or driver_peer <= 0 or driver_peer == sender_id:
		return
	if driver_peer == 1:
		swap_requested.emit(sender_id)
	elif connected_peers.has(driver_peer):
		rpc_id(driver_peer, "_rpc_swap_request", sender_id)

@rpc("any_peer", "reliable")
func _rpc_submit_swap_answer(requester_peer: int, accepted: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or requester_peer <= 0 or requester_peer == sender_id:
		return
	if requester_peer == 1:
		swap_answered.emit(sender_id, accepted)
	elif connected_peers.has(requester_peer):
		rpc_id(requester_peer, "_rpc_swap_answer", sender_id, accepted)

@rpc("authority", "reliable")
func _rpc_swap_request(requester_peer: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	swap_requested.emit(requester_peer)

@rpc("authority", "reliable")
func _rpc_swap_answer(responder_peer: int, accepted: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	swap_answered.emit(responder_peer, accepted)

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		# لا تسمح بانضمام متأخر إلى جولة بدأت؛ لا توجد مزامنة دخول متأخر كاملة بعد.
		if not in_lobby:
			if _peer != null:
				_peer.disconnect_peer(id, true)
			return
		connected_peers[id] = true
		peer_joined.emit(id)
		var my_id: int = get_my_peer_id()
		lobby_players[my_id] = {"id": my_id, "name": GameState.player_name, "team": GameState.player_team}
		_emit_lobby_list()
		_send_lobby_snapshot(id)
	else:
		connected_peers[id] = true
		peer_joined.emit(id)
		announce_lobby_info()

func _on_peer_disconnected(id: int) -> void:
	connected_peers.erase(id)
	lobby_players.erase(id)
	_peer_latest_states.erase(id)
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
