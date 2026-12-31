extends Node

signal room_list_updated(rooms: Array)
signal connection_status(message: String, ok: bool)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal lobby_updated(players: Array)
signal match_started_by_host(map_id: int, mode_id: int, team_count: int, time_of_day: int)
signal match_start_committed(match_token: String)
signal match_start_aborted(reason: String)
signal peer_state_received(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, name: String)
signal peer_shot_received(peer_id: int, origin: Vector3, end_pos: Vector3)
signal bot_shot_received(bot_id: int, origin: Vector3, end_pos: Vector3)
signal peer_damage_received(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String)
signal door_state_received(door_id: int, is_open: bool)
signal kill_received(killer_team: String, killer_name: String, victim_name: String)
signal build_order_received(plot_id: int, tier: int, buyer_name: String)
signal seat_received(peer_id: int, vehicle_id: int, seat: int)
signal seat_swap_received(vehicle_id: int, new_driver: int, old_driver: int, old_driver_seat: int)
signal drive_received(peer_id: int, vehicle_id: int, pos: Vector3, yaw: float, speed: float)
signal swap_requested(peer_id: int)
signal swap_answered(peer_id: int, accepted: bool)
signal diagnostics_updated(text: String)
signal peer_snapshot_received(peer_id: int, snapshot: Dictionary)
signal authoritative_world_state_received(bots: Array, vehicles: Array, civilians: Array, match_state: Dictionary)
signal pickup_state_received(item_id: int, active: bool, kind: String, recipient_peer_id: int, respawn_remaining: float)
signal grenade_spawn_received(grenade_id: int, owner_peer_id: int, origin: Vector3, initial_velocity: Vector3)
signal grenade_explosion_received(grenade_id: int, position: Vector3)
signal smoke_spawn_received(owner_peer_id: int, position: Vector3)
signal bomb_interact_requested(peer_id: int, team: String)

enum SessionState { IDLE, HOSTING, CONNECTING, LOBBY, MATCH_PREPARING, MATCH }
enum MatchPreparationPhase { NONE, WAITING_CONFIG_ACKS, LOADING_WORLD, WAITING_WORLD_READY, RUNNING, ABORTED }

const GAME_PORT := 45455
const DISCOVERY_PORT := 45454
const MAX_PLAYERS := 12
const MAGIC := "IRONSQUAD_LAN_V16"
const LEGACY_MAGICS: Array[String] = ["IRONSQUAD_LAN_V15", "IRONSQUAD_LAN_V14", "IRONSQUAD_LAN_V13", "IRONSQUAD_LAN_V12", "IRONSQUAD_LAN_V11", "IRONSQUAD_LAN_V10", "IRONSQUAD_LAN_V9", "IRONSQUAD_LAN_V8", "IRONSQUAD_LAN_V7", "IRONSQUAD_LAN_V6", "IRONSQUAD_LAN_V5", "IRONSQUAD_LAN_V4", "IRONSQUAD_LAN_V3"]
const GAME_VERSION := "8.0.53"
const NETWORK_PROTOCOL_VERSION := 16
# حدود إسقاط AEQD لنطاق اليمن الوطني (41.5–55E, 11.5–19.5N) مع هامش أمان.
# تشمل سقطرى؛ الارتفاع يسمح بقمم اليمن العالية وبيانات DEM.
const WORLD_MIN_X_M := -350000.0
const WORLD_MAX_X_M := 1230000.0
const WORLD_MIN_Z_M := -550000.0
const WORLD_MAX_Z_M := 490000.0
const WORLD_MIN_Y_M := -1000.0
const WORLD_MAX_Y_M := 7500.0
const CLIENT_CONNECT_TIMEOUT_MS := 20000
const CLIENT_HANDSHAKE_TIMEOUT_MS := 12000
const PEER_HANDSHAKE_TIMEOUT_MS := 10000
const MATCH_CONFIG_ACK_TIMEOUT_MS := 20000
const MATCH_WORLD_READY_TIMEOUT_MS := 240000
const MATCH_CONFIG_SCHEMA := 2
const MATCH_CITY_IDS: Array[String] = ["north", "east", "west"]
const ENET_TIMEOUT_FACTOR := 32
const ENET_TIMEOUT_MIN_MS := 25000
const ENET_TIMEOUT_MAX_MS := 90000
const DISCOVERY_TTL_MS := 6500
const MAX_DIAGNOSTIC_LINES := 120
const MAX_DIAGNOSTIC_FILE_BYTES := 262144
const DIAGNOSTIC_FILE := "user://lan_network.log"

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
var _peer_latest_snapshots: Dictionary = {} # peer_id -> rich state for remote players
var _entity_damage_last_msec: Dictionary = {} # peer_id -> last accepted authoritative damage request
var _peer_vehicle_seats: Dictionary = {} # peer_id -> Vector2i(vehicle_id, seat) validated by host
var _pending_vehicle_swaps: Dictionary = {} # requester peer -> {driver, vehicle_id, seat, at}
var _grenade_last_throw_msec: Dictionary = {} # peer_id -> last grenade request
var _smoke_last_throw_msec: Dictionary = {} # peer_id -> last smoke request
var _vehicle_repair_last_msec: Dictionary = {} # peer_id -> last vehicle repair request
var _player_noise_last_msec: Dictionary = {} # peer_id -> last accepted noise event
var _last_player_damage_credit: Dictionary = {} # victim peer_id -> latest host-accepted attacker attribution
var _pending_authority_hits: Array[Dictionary] = [] # requests checked inside the physics callback
var _next_grenade_network_id: int = 1
var _pending_handshakes: Dictionary = {} # peer_id -> ticks_msec when ENet connected
var _rejecting_peers: Dictionary = {} # peer_id -> true while rejection notice is sent
var session_state: int = SessionState.IDLE
var connection_target_ip: String = ""
var last_status_message: String = ""
var last_status_ok: bool = true
var offline_confirmation_required: bool = false
var _connection_started_msec: int = 0
var _enet_connection_established: bool = false
var _diagnostic_lines: PackedStringArray = PackedStringArray()
var _match_phase: int = MatchPreparationPhase.NONE
var _active_match_token: String = ""
var _active_match_config: Dictionary = {}
var _match_expected_peers: Dictionary = {}
var _match_config_acks: Dictionary = {}
var _match_ready_peers: Dictionary = {}
var _match_phase_started_msec: int = 0
var _local_match_ready_sent: bool = false
var _application_paused: bool = false
var _application_paused_at_msec: int = 0
var _auto_reconnect_active: bool = false
var _auto_reconnect_ip: String = ""
var _auto_reconnect_attempts: int = 0
var _auto_reconnect_timer: float = 0.0
var _pending_late_joins: Dictionary = {} # peer_id -> {token, stage, at}
var _late_joining_client: bool = false
var _late_join_client_token: String = ""

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_load_network_diagnostics()
	if is_instance_valid(Loader) and not Loader.transition_failed.is_connected(_on_loader_transition_failed):
		Loader.transition_failed.connect(_on_loader_transition_failed)
	_log_network_event("مدير الشبكة جاهز؛ الإصدار %s والبروتوكول %d" % [GAME_VERSION, NETWORK_PROTOCOL_VERSION])

func _physics_process(_delta: float) -> void:
	# Godot يقفل مساحة الفيزياء خارج callback الفيزياء؛ نفّذ فحوص الأشعة هنا فقط.
	if not GameState.is_multiplayer or not multiplayer.is_server():
		return
	var processed := 0
	while not _pending_authority_hits.is_empty() and processed < 16:
		var request: Dictionary = _pending_authority_hits.pop_front()
		processed += 1
		match str(request.get("kind", "")):
			"peer_damage":
				_apply_authoritative_peer_damage(request)
			"bot_damage":
				_apply_bot_damage_from_peer(int(request.get("peer_id", -1)), int(request.get("bot_id", -1)), int(request.get("amount", 0)))

func _queue_authority_hit(request: Dictionary) -> void:
	if not multiplayer.is_server() or _pending_authority_hits.size() >= 64:
		return
	_pending_authority_hits.append(request)

func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _auto_reconnect_active and session_state == SessionState.IDLE and not _application_paused:
		_auto_reconnect_timer -= delta
		if _auto_reconnect_timer <= 0.0:
			if _auto_reconnect_attempts <= 0:
				_auto_reconnect_active = false
				_log_network_event("انتهت محاولات استعادة الاتصال المحدودة؛ بقيت الجلسة متوقفة دون تحويل تلقائي إلى الفردي")
				_set_connection_status("تعذر استعادة اتصال الغرفة بعد محاولتين. يمكنك إعادة المحاولة يدوياً أو اختيار اللعب الفردي بشكل صريح.", false)
				call_deferred("start_scanning")
			else:
				_auto_reconnect_attempts -= 1
				_auto_reconnect_timer = 2.5
				_log_network_event("محاولة استعادة غرفة الانتظار %s؛ المتبقي=%d" % [_auto_reconnect_ip, _auto_reconnect_attempts])
				_set_connection_status("انقطع الاتصال مؤقتاً. جارٍ محاولة العودة إلى غرفة المضيف…", false)
				join_room(_auto_reconnect_ip, true)
	if multiplayer.is_server() and not _pending_vehicle_swaps.is_empty():
		for requester_value in _pending_vehicle_swaps.keys():
			var pending_swap: Dictionary = _pending_vehicle_swaps[requester_value]
			if now - int(pending_swap.get("at", now)) > 10000:
				var expired_requester := int(requester_value)
				var expired_driver := int(pending_swap.get("driver", -1))
				_pending_vehicle_swaps.erase(requester_value)
				if expired_requester == 1:
					swap_answered.emit(expired_requester, false)
				elif connected_peers.has(expired_requester):
					rpc_id(expired_requester, "_rpc_swap_answer", expired_requester, false)
	if multiplayer.is_server() and _match_phase == MatchPreparationPhase.WAITING_CONFIG_ACKS and _match_phase_started_msec > 0:
		if now - _match_phase_started_msec >= MATCH_CONFIG_ACK_TIMEOUT_MS:
			_abort_match_preparation("انتهت مهلة تأكيد إعدادات المباراة. لم يؤكد أحد الأجهزة استلام الإعدادات؛ لم تبدأ المباراة على أي جهاز.")
	elif multiplayer.is_server() and (_match_phase == MatchPreparationPhase.LOADING_WORLD or _match_phase == MatchPreparationPhase.WAITING_WORLD_READY) and _match_phase_started_msec > 0:
		if now - _match_phase_started_msec >= MATCH_WORLD_READY_TIMEOUT_MS:
			_abort_match_preparation("تجاوز تجهيز عالم المباراة أربع دقائق. قد يكون أحد الهواتف بطيئاً أو تعذّر عليه تحميل الموارد؛ أُلغيت البداية للجميع بدلاً من تشغيل مباراتين منفصلتين.")
	if multiplayer.is_server() and not _pending_late_joins.is_empty():
		var expired_late_peers: Array[int] = []
		for peer_value in _pending_late_joins.keys():
			var late_info: Dictionary = _pending_late_joins[peer_value]
			if now - int(late_info.get("at", now)) > 240000:
				expired_late_peers.append(int(peer_value))
		for late_peer in expired_late_peers:
			_pending_late_joins.erase(late_peer)
			_log_network_event("انتهت مهلة الانضمام المتأخر peer_id=%d؛ أُزيل دون التأثير في الجولة" % late_peer)
			if _peer != null and connected_peers.has(late_peer):
				rpc_id(late_peer, "_rpc_late_join_failed", "انتهت مهلة تجهيز حالة المباراة. بقيت الجولة مستمرة لبقية اللاعبين.")
				_peer.disconnect_peer(late_peer, true)
	if session_state == SessionState.CONNECTING and _connection_started_msec > 0:
		var stage_timeout := CLIENT_HANDSHAKE_TIMEOUT_MS if _enet_connection_established else CLIENT_CONNECT_TIMEOUT_MS
		if now - _connection_started_msec >= stage_timeout:
			if _enet_connection_established:
				_fail_client_connection("اكتمل اتصال ENet، لكن المضيف لم يؤكد مصافحة الإصدار خلال 12 ثانية. قد يكون الهاتف الآخر يستخدم إصداراً أقدم أو بروتوكولاً مختلفاً.")
			else:
				_fail_client_connection("انتهت مهلة الاتصال بالمضيف بعد 20 ثانية. تحقق من عنوان IP ومن اتصال الهاتفين بالشبكة نفسها.")
	if multiplayer.is_server() and not _pending_handshakes.is_empty():
		var expired_peers: Array[int] = []
		for peer_value in _pending_handshakes.keys():
			if now - int(_pending_handshakes[peer_value]) >= PEER_HANDSHAKE_TIMEOUT_MS:
				expired_peers.append(int(peer_value))
		for peer_id in expired_peers:
			_pending_handshakes.erase(peer_id)
			_log_network_event("انتهت مهلة مصافحة العميل peer_id=%d؛ سيتم رفض الاتصال غير المكتمل" % peer_id)
			if _peer != null:
				_peer.disconnect_peer(peer_id, true)
			if session_state == SessionState.HOSTING:
				_set_connection_status("انتهت مهلة التحقق من عميل peer_id=%d؛ لم يُضف إلى الغرفة." % peer_id, false)
	var advertise_lobby := session_state == SessionState.HOSTING and is_hosting and in_lobby
	var advertise_active_match := session_state == SessionState.MATCH and is_hosting and GameState.match_active and _match_phase == MatchPreparationPhase.RUNNING
	if (advertise_lobby or advertise_active_match) and _udp_server != null:
		_broadcast_timer += delta
		if _broadcast_timer >= 1.2:
			_broadcast_timer = 0.0
			var safe_name := GameState.player_name.replace("|", " ").replace("\n", " ").replace("\r", " ").substr(0, 24)
			var room_state := "MATCH" if advertise_active_match else "LOBBY"
			var payload := "%s|%s|%d|%d|%s|%d|%d|%s" % [MAGIC, safe_name, GameState.game_mode, GameState.team_count, GAME_VERSION, NETWORK_PROTOCOL_VERSION, GAME_PORT, room_state]
			var dest_err := _udp_server.set_dest_address("255.255.255.255", DISCOVERY_PORT)
			if dest_err == OK:
				var send_err := _udp_server.put_packet(payload.to_utf8_buffer())
				if send_err != OK:
					_log_network_event("فشل إرسال إعلان UDP؛ الخطأ=%d" % send_err)
			else:
				_log_network_event("فشل إعداد عنوان بث UDP؛ الخطأ=%d" % dest_err)
	if is_scanning and _udp_client != null:
		var changed := false
		while _udp_client.get_available_packet_count() > 0:
			var pkt := _udp_client.get_packet()
			var sender_ip := _udp_client.get_packet_ip()
			var msg := pkt.get_string_from_utf8()
			var parts := msg.split("|")
			if parts.size() >= 4 and (parts[0] == MAGIC or LEGACY_MAGICS.has(parts[0])) and sender_ip.is_valid_ip_address():
				var is_current_discovery := parts[0] == MAGIC
				# الإعلانات القديمة تُعرض للتشخيص فقط؛ لا يُسمح بالاتصال إلا ببصمة V11 والبروتوكول المطابق.
				var has_protocol_info := parts.size() >= 8
				var room_version := str(parts[4]) if has_protocol_info else "إصدار أقدم (LAN V3)"
				var room_protocol := int(parts[5]) if has_protocol_info else -1
				var room_port := int(parts[6]) if has_protocol_info else GAME_PORT
				var room_state := str(parts[7]) if has_protocol_info else "LOBBY"
				var room_compatible := is_current_discovery and has_protocol_info and room_version == GAME_VERSION and room_protocol == NETWORK_PROTOCOL_VERSION and room_port == GAME_PORT
				if room_state == "LOBBY" or room_state == "MATCH":
					var tc := int(parts[3])
					discovered_rooms[sender_ip] = {
						"ip": sender_ip,
						"name": str(parts[1]).substr(0, 24),
						"mode": clampi(int(parts[2]), 0, 4),
						"team_count": clampi(tc, 2, 4),
						"version": room_version,
						"protocol": room_protocol,
						"port": room_port,
						"compatible": room_compatible,
						"state": room_state,
						"time": now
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
		if now - int(info.get("time", 0)) < DISCOVERY_TTL_MS:
			list.append(info)
		else:
			discovered_rooms.erase(ip)
	room_list_updated.emit(list)

func _load_network_diagnostics() -> void:
	if not FileAccess.file_exists(DIAGNOSTIC_FILE):
		return
	var file := FileAccess.open(DIAGNOSTIC_FILE, FileAccess.READ)
	if file == null:
		return
	var stored_size := file.get_length()
	var stored_text := file.get_as_text()
	file.close()
	var stored_lines := stored_text.split("\n", false)
	var first_line := maxi(0, stored_lines.size() - MAX_DIAGNOSTIC_LINES)
	for index in range(first_line, stored_lines.size()):
		if not stored_lines[index].strip_edges().is_empty():
			_diagnostic_lines.append(stored_lines[index])
	while _diagnostic_lines.size() > MAX_DIAGNOSTIC_LINES:
		_diagnostic_lines.remove_at(0)
	if stored_size > MAX_DIAGNOSTIC_FILE_BYTES:
		var trimmed_file := FileAccess.open(DIAGNOSTIC_FILE, FileAccess.WRITE)
		if trimmed_file != null:
			for line in _diagnostic_lines:
				trimmed_file.store_line(line)
			trimmed_file.close()

func _set_connection_status(message: String, ok: bool) -> void:
	last_status_message = message
	last_status_ok = ok
	_log_network_event(message)
	connection_status.emit(message, ok)

func get_last_status_message() -> String:
	return last_status_message

func report_status(message: String, ok: bool = false) -> void:
	_set_connection_status(message, ok)

func is_connection_pending() -> bool:
	return session_state == SessionState.CONNECTING

func is_match_session() -> bool:
	return session_state == SessionState.MATCH_PREPARING or session_state == SessionState.MATCH

func is_match_preparing() -> bool:
	return _match_phase == MatchPreparationPhase.WAITING_CONFIG_ACKS \
		or _match_phase == MatchPreparationPhase.LOADING_WORLD \
		or _match_phase == MatchPreparationPhase.WAITING_WORLD_READY

func clear_offline_confirmation() -> void:
	offline_confirmation_required = false

func _log_network_event(message: String) -> void:
	var peer_id := 1
	if multiplayer.multiplayer_peer != null:
		peer_id = multiplayer.get_unique_id()
	var state_name := "IDLE"
	match session_state:
		SessionState.HOSTING: state_name = "HOSTING"
		SessionState.CONNECTING: state_name = "CONNECTING"
		SessionState.LOBBY: state_name = "LOBBY"
		SessionState.MATCH_PREPARING: state_name = "MATCH_PREPARING"
		SessionState.MATCH: state_name = "MATCH"
	var line := "%s | role=%s | peer_id=%d | target=%s | %s" % [Time.get_datetime_string_from_system(), state_name, peer_id, connection_target_ip, message]
	_diagnostic_lines.append(line)
	while _diagnostic_lines.size() > MAX_DIAGNOSTIC_LINES:
		_diagnostic_lines.remove_at(0)
	print("[LAN] " + line)
	var file: FileAccess = null
	if FileAccess.file_exists(DIAGNOSTIC_FILE):
		file = FileAccess.open(DIAGNOSTIC_FILE, FileAccess.READ_WRITE)
	else:
		file = FileAccess.open(DIAGNOSTIC_FILE, FileAccess.WRITE)
	if file != null:
		file.seek_end()
		file.store_line(line)
		file.close()
	diagnostics_updated.emit(get_diagnostics_text())

func get_diagnostics_text() -> String:
	return "\n".join(_diagnostic_lines)

func has_pending_connections() -> bool:
	return not _pending_handshakes.is_empty()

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
	stop_scanning()
	leave_room()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(GAME_PORT, MAX_PLAYERS)
	if err != OK:
		_peer.close()
		_peer = null
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_set_connection_status("تعذر إنشاء الغرفة المحلية على المنفذ %d (رمز الخطأ %d). أغلق أي نسخة أخرى من اللعبة أو تحقق من صلاحيات الشبكة." % [GAME_PORT, err], false)
		call_deferred("start_scanning")
		return false
	multiplayer.multiplayer_peer = _peer
	session_state = SessionState.HOSTING
	is_hosting = true
	in_lobby = true
	connection_target_ip = ""
	offline_confirmation_required = false
	GameState.is_multiplayer = true
	var my_id := get_my_peer_id()
	lobby_players[my_id] = {"id": my_id, "name": GameState.player_name, "team": GameState.player_team}
	_emit_lobby_list()
	_udp_server = PacketPeerUDP.new()
	_udp_server.set_broadcast_enabled(true)
	_broadcast_timer = 1.2
	_log_network_event("تم فتح ENet server على UDP:%d؛ المضيف peer_id=%d؛ العنوان المحلي=%s" % [GAME_PORT, my_id, ", ".join(get_local_ips())])
	_set_connection_status("تم إنشاء غرفة الانتظار. المنفذ UDP %d؛ جارٍ إعلانها على الشبكة المحلية." % GAME_PORT, true)
	return true

func start_scanning() -> void:
	if session_state != SessionState.IDLE:
		return
	stop_scanning()
	discovered_rooms.clear()
	_udp_client = PacketPeerUDP.new()
	var err := _udp_client.bind(DISCOVERY_PORT, "0.0.0.0", 65536)
	if err == OK:
		is_scanning = true
		_prune_timer = 0.0
		_log_network_event("بدأ اكتشاف الغرف عبر UDP broadcast/listen على المنفذ %d" % DISCOVERY_PORT)
	else:
		_udp_client.close()
		_udp_client = null
		is_scanning = false
		_set_connection_status("تعذر تشغيل اكتشاف الغرف على UDP:%d (رمز الخطأ %d). يمكنك إدخال عنوان IP يدوياً." % [DISCOVERY_PORT, err], false)

func stop_scanning() -> void:
	var had_rooms := not discovered_rooms.is_empty()
	is_scanning = false
	if _udp_client != null:
		_udp_client.close()
		_udp_client = null
	discovered_rooms.clear()
	if had_rooms:
		room_list_updated.emit([])

func join_room(ip: String, auto_retry: bool = false) -> bool:
	var address := ip.strip_edges()
	if not auto_retry:
		_auto_reconnect_active = false
		_auto_reconnect_ip = ""
		_auto_reconnect_attempts = 0
		_auto_reconnect_timer = 0.0
	if session_state == SessionState.CONNECTING:
		_set_connection_status("يوجد طلب اتصال جارٍ بالفعل. انتظر اكتماله أو فشله قبل محاولة أخرى.", false)
		return false
	if session_state == SessionState.HOSTING or is_match_session():
		_set_connection_status("لا يمكن الانضمام إلى غرفة أخرى أثناء استضافة غرفة أو خوض مباراة. أنهِ الجلسة الحالية أولاً.", false)
		return false
	if not address.is_valid_ip_address():
		_set_connection_status("عنوان IP غير صالح: %s. أدخل عنوان IPv4 أو IPv6 صحيحاً." % address, false)
		return false
	stop_scanning()
	leave_room(false)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, GAME_PORT)
	if err != OK:
		_peer.close()
		_peer = null
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_set_connection_status("تعذر إنشاء اتصال ENet مع %s:%d (رمز الخطأ %d)." % [address, GAME_PORT, err], false)
		call_deferred("start_scanning")
		return false
	multiplayer.multiplayer_peer = _peer
	session_state = SessionState.CONNECTING
	is_hosting = false
	in_lobby = false
	GameState.is_multiplayer = false
	connection_target_ip = address
	_connection_started_msec = Time.get_ticks_msec()
	_enet_connection_established = false
	offline_confirmation_required = false
	_log_network_event("بدأ ENet create_client إلى %s:%d؛ الاتصال لم يُعتمد بعد؛ peer_id الحالي=%d" % [address, GAME_PORT, get_my_peer_id()])
	_set_connection_status("جاري الاتصال بالمضيف %s:%d. لن تدخل غرفة الانتظار إلا بعد نجاح ENet ومصادقة إصدار اللعبة." % [address, GAME_PORT], true)
	return true

func leave_room(cancel_auto_reconnect: bool = true) -> void:
	if cancel_auto_reconnect:
		_auto_reconnect_active = false
		_auto_reconnect_ip = ""
		_auto_reconnect_attempts = 0
		_auto_reconnect_timer = 0.0
	_pending_authority_hits.clear()
	_player_noise_last_msec.clear()
	_pending_late_joins.clear()
	_late_joining_client = false
	_late_join_client_token = ""
	var old_peer := _peer
	_peer = null
	session_state = SessionState.IDLE
	is_hosting = false
	in_lobby = false
	connection_target_ip = ""
	_connection_started_msec = 0
	_enet_connection_established = false
	_pending_handshakes.clear()
	_rejecting_peers.clear()
	connected_peers.clear()
	lobby_players.clear()
	_peer_latest_states.clear()
	_peer_latest_snapshots.clear()
	_entity_damage_last_msec.clear()
	_peer_vehicle_seats.clear()
	_pending_vehicle_swaps.clear()
	_grenade_last_throw_msec.clear()
	_next_grenade_network_id = 1
	_match_phase = MatchPreparationPhase.NONE
	_active_match_token = ""
	_active_match_config.clear()
	_match_expected_peers.clear()
	_match_config_acks.clear()
	_match_ready_peers.clear()
	_match_phase_started_msec = 0
	_local_match_ready_sent = false
	GameState.multiplayer_city_levels.clear()
	GameState.multiplayer_world_seed = 0
	stop_scanning()
	if _udp_server != null:
		_udp_server.close()
		_udp_server = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if old_peer != null:
		old_peer.close()
	GameState.is_multiplayer = false
	_emit_lobby_list()
	_log_network_event("تم إغلاق جلسة الشبكة محلياً")

func get_local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for ip in IP.get_local_addresses():
		if not ip.contains("."):
			continue
		var octets := ip.split(".")
		if octets.size() != 4:
			continue
		var first := int(octets[0])
		var second := int(octets[1])
		var is_private := first == 10 or (first == 172 and second >= 16 and second <= 31) or (first == 192 and second == 168)
		if is_private and not ip.begins_with("127."):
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
	if not is_hosting or _peer == null or not in_lobby or session_state != SessionState.HOSTING:
		_set_connection_status("لا يمكن بدء المباراة: المضيف ليس في غرفة انتظار نشطة.", false)
		return
	if has_pending_connections():
		_set_connection_status("يوجد لاعب يتصل بالغرفة ولم تكتمل مصافحة التحقق بعد. انتظر اكتمال انضمامه.", false)
		return
	if _match_phase != MatchPreparationPhase.NONE:
		_set_connection_status("توجد عملية بدء مباراة قيد التنفيذ أو أُلغيت. لا يمكن بدء محاولة ثانية في الجلسة نفسها.", false)
		return

	GameState.team_count = clampi(GameState.team_count, 2, 4)
	GameState.selected_map = 0
	GameState.game_mode = GameState.GameMode.FREE_ROAM
	GameState.time_of_day = clampi(GameState.time_of_day, 0, 2)
	GameState.weather = clampi(GameState.weather, 0, 3)
	GameState.match_duration = clampi(GameState.match_duration, 180, 600)
	GameState.target_score = clampi(GameState.target_score, 15, 60)
	GameState.difficulty = clampi(GameState.difficulty, 0, 2)
	if GameState.game_mode == GameState.GameMode.ZOMBIE or GameState.game_mode == GameState.GameMode.FREE_ROAM:
		GameState.player_team = GameState.ALL_TEAMS[0]
	else:
		GameState.ensure_valid_player_team()

	_active_match_token = "%d-%d-%d" % [Time.get_ticks_msec(), get_instance_id(), randi()]
	_active_match_config = _build_authoritative_match_config()
	GameState.multiplayer_world_seed = int(_active_match_config["world_seed"])
	_match_expected_peers.clear()
	_match_expected_peers[1] = true
	for peer_value in connected_peers.keys():
		var peer_id := int(peer_value)
		if peer_id > 1:
			_match_expected_peers[peer_id] = true
	_match_config_acks.clear()
	_match_config_acks[1] = true
	_match_ready_peers.clear()
	_match_phase = MatchPreparationPhase.WAITING_CONFIG_ACKS
	_match_phase_started_msec = Time.get_ticks_msec()
	_local_match_ready_sent = false
	in_lobby = false
	session_state = SessionState.MATCH_PREPARING
	GameState.is_multiplayer = true
	GameState.match_active = false
	GameState.multiplayer_city_levels = _active_match_config["city_levels"].duplicate(true)
	# نبقي UDP discovery socket مفتوحاً؛ عند اعتماد الجولة سيعلن المضيف الحالة MATCH
	# حتى يتمكن لاعب متأخر من العثور على الغرفة والانضمام إليها.
	_log_network_event("بدء بروتوكول تجهيز المباراة token=%s؛ اللاعبون المتوقعون=%s؛ الإعدادات=%s" % [_active_match_token, str(_match_expected_peers.keys()), str(_active_match_config)])
	_set_connection_status("أرسل المضيف إعدادات المباراة إلى جميع اللاعبين. لن يبدأ التحميل قبل تأكيد استلامها من كل جهاز.", true)
	rpc("_rpc_prepare_match", _active_match_token, _active_match_config)
	_try_begin_match_world_loading()

func _build_authoritative_match_config() -> Dictionary:
	var city_levels: Dictionary = {}
	for city_id in MATCH_CITY_IDS:
		city_levels[city_id] = clampi(Progress.city_level(city_id), 0, 3)
	return {
		"schema": MATCH_CONFIG_SCHEMA,
		"world_mode": "yemen_open_world",
		"world_seed": randi(),
		"map": 0,
		"mode": GameState.game_mode,
		"team_count": GameState.team_count,
		"time_of_day": GameState.time_of_day,
		"weather": GameState.weather,
		"duration": GameState.match_duration,
		"target_score": GameState.target_score,
		"difficulty": GameState.difficulty,
		"civilians_enabled": GameState.civilians_enabled,
		"city_levels": city_levels
	}

func _validate_and_apply_match_config(config: Dictionary) -> String:
	if int(config.get("schema", -1)) != MATCH_CONFIG_SCHEMA:
		return "إصدار بنية إعدادات المباراة غير مدعوم."
	if str(config.get("world_mode", "")) != "yemen_open_world":
		return "هذه المباراة لا تستخدم عالم اليمن المفتوح الموحد؛ أعد إنشاء الغرفة بالإصدار نفسه."
	var required_ints := ["world_seed", "map", "mode", "team_count", "time_of_day", "weather", "duration", "target_score", "difficulty"]
	for key in required_ints:
		if typeof(config.get(key, null)) != TYPE_INT:
			return "إعداد المباراة '%s' مفقود أو من نوع غير صحيح." % key
	if typeof(config.get("civilians_enabled", null)) != TYPE_BOOL:
		return "إعداد المدنيين مفقود أو من نوع غير صحيح."
	var city_value: Variant = config.get("city_levels", null)
	if typeof(city_value) != TYPE_DICTIONARY:
		return "بيانات مستويات المدن مفقودة أو غير صحيحة."
	var city_levels: Dictionary = city_value
	var safe_city_levels: Dictionary = {}
	for city_id in MATCH_CITY_IDS:
		if typeof(city_levels.get(city_id, null)) != TYPE_INT:
			return "مستوى المدينة '%s' غير موجود أو غير صحيح." % city_id
		safe_city_levels[city_id] = clampi(int(city_levels[city_id]), 0, 3)

	var map_id := int(config["map"])
	var mode_id := int(config["mode"])
	var team_count_value := int(config["team_count"])
	var time_value := int(config["time_of_day"])
	var weather_value := int(config["weather"])
	var duration_value := int(config["duration"])
	var target_value := int(config["target_score"])
	var difficulty_value := int(config["difficulty"])
	if map_id != 0 or mode_id != GameState.GameMode.FREE_ROAM:
		return "إعداد عالم اليمن المرسل غير مدعوم؛ يجب استخدام عالم اليمن المفتوح الدائم."
	if team_count_value < 2 or team_count_value > 4 or time_value < 0 or time_value > 2:
		return "عدد الفرق أو وقت اليوم المرسل خارج النطاق المدعوم."
	if weather_value < 0 or weather_value > 3 or duration_value < 180 or duration_value > 600:
		return "الطقس أو مدة المباراة المرسلة خارج النطاق المدعوم."
	if target_value < 15 or target_value > 60 or difficulty_value < 0 or difficulty_value > 2:
		return "هدف النقاط أو صعوبة البوتات المرسلة خارج النطاق المدعوم."

	GameState.selected_map = 0
	GameState.game_mode = GameState.GameMode.FREE_ROAM
	GameState.team_count = team_count_value
	GameState.time_of_day = time_value
	GameState.weather = weather_value
	GameState.match_duration = duration_value
	GameState.target_score = target_value
	GameState.difficulty = difficulty_value
	GameState.civilians_enabled = bool(config["civilians_enabled"])
	GameState.multiplayer_city_levels = safe_city_levels
	GameState.multiplayer_world_seed = int(config["world_seed"])
	if mode_id == GameState.GameMode.ZOMBIE or mode_id == GameState.GameMode.FREE_ROAM:
		GameState.player_team = GameState.ALL_TEAMS[0]
	else:
		GameState.ensure_valid_player_team()
	GameState.is_multiplayer = true
	GameState.match_active = false
	return ""

func _try_begin_match_world_loading() -> void:
	if not multiplayer.is_server() or _match_phase != MatchPreparationPhase.WAITING_CONFIG_ACKS:
		return
	for peer_value in _match_expected_peers.keys():
		if not _match_config_acks.has(int(peer_value)):
			return
	_match_phase = MatchPreparationPhase.LOADING_WORLD
	_match_phase_started_msec = Time.get_ticks_msec()
	_log_network_event("أكدت جميع الأجهزة استلام إعدادات المباراة؛ بدء تحميل المشهد token=%s" % _active_match_token)
	_set_connection_status("تم تأكيد إعدادات جميع الأجهزة. جارٍ تحميل الخريطة على المضيف والعملاء.", true)
	rpc("_rpc_begin_match_world_load", _active_match_token)
	Loader.call_deferred("go", "res://scenes/game_world.tscn")

func _begin_client_match_world_loading(token: String) -> void:
	if token != _active_match_token or session_state != SessionState.MATCH_PREPARING:
		return
	if _match_phase == MatchPreparationPhase.LOADING_WORLD or _match_phase == MatchPreparationPhase.WAITING_WORLD_READY:
		return
	_match_phase = MatchPreparationPhase.LOADING_WORLD
	_match_phase_started_msec = Time.get_ticks_msec()
	_set_connection_status("وصل أمر المضيف. جارٍ تحميل الخريطة وإعداد اللاعب؛ لن يبدأ التحكم حتى تجهز جميع الأجهزة.", true)
	Loader.call_deferred("go", "res://scenes/game_world.tscn")

func notify_local_match_world_ready() -> void:
	if not GameState.is_multiplayer or not is_match_preparing() or _local_match_ready_sent:
		return
	if _match_phase != MatchPreparationPhase.LOADING_WORLD and _match_phase != MatchPreparationPhase.WAITING_WORLD_READY:
		return
	_local_match_ready_sent = true
	_match_phase = MatchPreparationPhase.WAITING_WORLD_READY
	if multiplayer.is_server():
		_match_ready_peers[1] = true
		_log_network_event("اكتمل تحميل العالم وتجهيز المضيف؛ ينتظر بقية الندود")
		_try_commit_match_start()
	else:
		_log_network_event("اكتمل تحميل العالم واختيار الفريق محلياً؛ إرسال تأكيد الجاهزية إلى المضيف")
		rpc_id(1, "_rpc_client_match_world_ready", _active_match_token, GameState.player_team)
		_set_connection_status("جهازك جاهز. تنتظر إشارة البدء النهائية من المضيف وبقية اللاعبين.", true)

func _try_commit_match_start() -> void:
	if not multiplayer.is_server() or _match_phase != MatchPreparationPhase.WAITING_WORLD_READY:
		return
	for peer_value in _match_expected_peers.keys():
		if not _match_ready_peers.has(int(peer_value)):
			return
	_log_network_event("أصبحت جميع الأجهزة جاهزة؛ اعتماد بدء المباراة token=%s" % _active_match_token)
	rpc("_rpc_commit_match_start", _active_match_token)
	_apply_match_start_commit(_active_match_token)

func _apply_match_start_commit(token: String) -> void:
	if token != _active_match_token or _match_phase == MatchPreparationPhase.RUNNING:
		return
	_match_phase = MatchPreparationPhase.RUNNING
	_match_phase_started_msec = 0
	session_state = SessionState.MATCH
	in_lobby = false
	GameState.is_multiplayer = true
	GameState.match_active = true
	_log_network_event("تم اعتماد بدء المباراة بعد جاهزية جميع الأجهزة")
	_set_connection_status("بدأت المباراة الآن على جميع الأجهزة. اتصال LAN مستمر.", true)
	match_started_by_host.emit(GameState.selected_map, GameState.game_mode, GameState.team_count, GameState.time_of_day)
	match_start_committed.emit(token)

func _abort_match_preparation(reason: String) -> void:
	if _match_phase == MatchPreparationPhase.NONE or _match_phase == MatchPreparationPhase.RUNNING or _match_phase == MatchPreparationPhase.ABORTED:
		return
	var safe_reason := reason.strip_edges().substr(0, 240)
	if safe_reason.is_empty():
		safe_reason = "تعذر تجهيز المباراة على جميع الأجهزة."
	var token := _active_match_token
	_match_phase = MatchPreparationPhase.ABORTED
	_match_phase_started_msec = 0
	GameState.match_active = false
	GameState.is_multiplayer = true
	in_lobby = false
	_stop_room_advertising()
	offline_confirmation_required = true
	_log_network_event("إلغاء تجهيز المباراة token=%s؛ السبب=%s" % [token, safe_reason])
	_set_connection_status(safe_reason, false)
	if multiplayer.is_server() and _peer != null:
		rpc("_rpc_match_start_aborted", token, safe_reason)
	match_start_aborted.emit(safe_reason)
	if is_instance_valid(Loader):
		Loader.show_failure("أُلغيت بداية المباراة لجميع الأجهزة.\n%s\nلن تتحول الجلسة إلى لعب فردي تلقائياً. أعد إلى القائمة ثم أنشئ غرفة جديدة أو اختر اللعب الفردي صراحةً." % safe_reason)

func _on_loader_transition_failed(path: String, error_code: int) -> void:
	if path != "res://scenes/game_world.tscn" or not is_match_preparing():
		return
	var reason := "تعذر تحميل مشهد المباراة (%s). لم نبدأ اللعب حتى لا تنفصل الأجهزة." % error_string(error_code)
	if multiplayer.is_server():
		_abort_match_preparation(reason)
	else:
		if _peer != null and _active_match_token != "":
			rpc_id(1, "_rpc_client_match_world_failed", _active_match_token, reason)
		Loader.show_failure(reason)

func _stop_room_advertising() -> void:
	if _udp_server != null:
		_udp_server.close()
		_udp_server = null
	_broadcast_timer = 0.0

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

func _is_valid_network_position(value: Vector3) -> bool:
	# لا تستخدم مسافة من أصل صنعاء كحد للنطاق: يجب قبول إحداثيات حضرموت والمهرة وسقطرى
	# وارتفاعات الجبال. القيم خارج مستطيل الإسقاط الوطني تُرفض لحماية بروتوكول LAN.
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z) \
		and value.x >= WORLD_MIN_X_M and value.x <= WORLD_MAX_X_M \
		and value.y >= WORLD_MIN_Y_M and value.y <= WORLD_MAX_Y_M \
		and value.z >= WORLD_MIN_Z_M and value.z <= WORLD_MAX_Z_M

func _is_valid_network_velocity(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z) and absf(value.x) <= 100.0 and absf(value.y) <= 100.0 and absf(value.z) <= 100.0

func _record_peer_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if peer_id <= 0 or peer_id == get_my_peer_id() or not _is_valid_network_position(pos) or not is_finite(yaw):
		return
	var profile := _trusted_peer_profile(peer_id, pname, team)
	var safe_team := str(profile["team"])
	if not GameState.ALL_TEAMS.has(safe_team):
		safe_team = "blue"
	var safe_name := str(profile["name"]).strip_edges().substr(0, 32)
	if safe_name.is_empty():
		safe_name = "لاعب %d" % peer_id
	var safe_hp := clampi(hp, 0, 250)
	var safe_yaw := wrapf(yaw, -PI * 4.0, PI * 4.0)
	var state: Dictionary = {
		"peer_id": peer_id,
		"pos": pos,
		"yaw": safe_yaw,
		"hp": safe_hp,
		"team": safe_team,
		"name": safe_name
	}
	_peer_latest_states[peer_id] = state
	peer_state_received.emit(peer_id, pos, safe_yaw, safe_hp, safe_team, safe_name)

func broadcast_player_noise(origin: Vector3, radius: float) -> void:
	if not GameState.is_multiplayer or _peer == null or multiplayer.is_server():
		return
	rpc_id(1, "_rpc_submit_player_noise", origin, clampf(radius, 4.0, 45.0))

@rpc("any_peer", "unreliable")
func _rpc_submit_player_noise(origin: Vector3, radius: float) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not connected_peers.has(sender) or not _peer_latest_snapshots.has(sender):
		return
	var now := Time.get_ticks_msec()
	if now - int(_player_noise_last_msec.get(sender, 0)) < 100:
		return
	if not is_finite(origin.x) or not is_finite(origin.y) or not is_finite(origin.z) or not is_finite(radius):
		return
	var player_pos := _network_peer_position(sender)
	if player_pos == Vector3.INF or player_pos.distance_to(origin) > 5.0 or not _is_valid_network_position(origin):
		return
	_player_noise_last_msec[sender] = now
	var team := _network_peer_team(sender)
	if not GameState.ALL_TEAMS.has(team):
		team = "blue"
	GameState.emit_noise(origin, clampf(radius, 4.0, 45.0), team)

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
	# يحتفظ المضيف بآخر مصدر ضرر اعتمده لكل لاعب؛ عند موته لا يعتمد اسم/فريقاً يرسله العميل وحده.
	if GameState.is_multiplayer and target_peer_id > 0 and (GameState.ALL_TEAMS.has(attacker_team) or attacker_team == "zombie"):
		_last_player_damage_credit[target_peer_id] = {
			"name": attacker_name.substr(0, 32),
			"team": attacker_team,
			"at": Time.get_ticks_msec()
		}
	if target_peer_id == 1:
		peer_damage_received.emit(1, amount, attacker_name, attacker_team)
	elif connected_peers.has(target_peer_id):
		rpc_id(target_peer_id, "_rpc_apply_damage", target_peer_id, amount, attacker_name, attacker_team)

func _network_peer_position(peer_id: int) -> Vector3:
	if peer_id == 1:
		var host_player := get_tree().get_first_node_in_group("players") as Node3D
		return host_player.global_position if host_player != null else Vector3.INF
	if not _peer_latest_snapshots.has(peer_id):
		return Vector3.INF
	var snapshot: Dictionary = _peer_latest_snapshots[peer_id]
	var position_value: Variant = snapshot.get("pos", Vector3.INF)
	return position_value if typeof(position_value) == TYPE_VECTOR3 else Vector3.INF

func _network_peer_team(peer_id: int) -> String:
	if peer_id == 1:
		return str(GameState.player_team)
	if _peer_latest_snapshots.has(peer_id):
		return str(_peer_latest_snapshots[peer_id].get("team", ""))
	if _peer_latest_states.has(peer_id):
		return str(_peer_latest_states[peer_id].get("team", ""))
	if lobby_players.has(peer_id):
		return str(lobby_players[peer_id].get("team", ""))
	return ""

func _has_clear_network_shot(peer_id: int, target_position: Vector3) -> bool:
	var attacker_position := _network_peer_position(peer_id)
	if attacker_position == Vector3.INF or target_position == Vector3.INF:
		return false
	var ray_start := attacker_position + Vector3(0.0, 1.45, 0.0)
	var ray_end := target_position + Vector3(0.0, 1.0, 0.0)
	if ray_start.distance_to(ray_end) < 0.25:
		return true
	var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
	# فحص العوائق الثابتة والمركبات فقط؛ أجسام اللاعبين/البوتات لا تحجب خط الرؤية هنا.
	query.collision_mask = 1 | 4
	query.collide_with_areas = false
	var excluded: Array[RID] = []
	if peer_id == 1:
		var host_player := get_tree().get_first_node_in_group("players") as PlayerController
		if host_player != null:
			excluded.append(host_player.get_rid())
			if host_player.current_vehicle != null and is_instance_valid(host_player.current_vehicle):
				excluded.append(host_player.current_vehicle.get_rid())
	else:
		for node in get_tree().get_nodes_in_group("remote_players"):
			if is_instance_valid(node) and int(node.get("peer_id")) == peer_id and node is CollisionObject3D:
				excluded.append((node as CollisionObject3D).get_rid())
				break
		var snapshot: Dictionary = _peer_latest_snapshots.get(peer_id, {})
		var vehicle_id := int(snapshot.get("vehicle_id", -1))
		if vehicle_id >= 0:
			var occupied_vehicle := _find_net_entity("vehicles", "net_id", vehicle_id) as CollisionObject3D
			if occupied_vehicle != null:
				excluded.append(occupied_vehicle.get_rid())
	query.exclude = excluded
	var viewport := get_viewport()
	var world: World3D = null
	if viewport != null:
		world = viewport.find_world_3d()
	if world == null:
		return false
	return world.direct_space_state.intersect_ray(query).is_empty()

func _trusted_peer_profile(peer_id: int, fallback_name: String, fallback_team: String) -> Dictionary:
	# على المضيف تكون قائمة الغرفة هي المصدر الوحيد لاسم اللاعب وفريقه؛ لا يجوز
	# أن يغيّر العميل هويته بإرسال team/name مختلفين مع كل لقطة حركة.
	var trusted_name := fallback_name.strip_edges().substr(0, 32)
	var trusted_team := fallback_team
	if multiplayer.is_server():
		if lobby_players.has(peer_id):
			var roster_entry: Dictionary = lobby_players[peer_id]
			trusted_name = str(roster_entry.get("name", "لاعب %d" % peer_id)).strip_edges().substr(0, 32)
			trusted_team = str(roster_entry.get("team", GameState.ALL_TEAMS[0]))
		else:
			trusted_name = "لاعب %d" % peer_id
			trusted_team = GameState.ALL_TEAMS[0]
	# على العميل، fallback هو الملف الذي نظّفه المضيف وأرسله عبر RPC authority.
	# لا نُبقي قيمة أقدم من _peer_latest_states كي لا يتأخر تحديث الفريق المعتمد.
	if trusted_name.is_empty():
		trusted_name = "لاعب %d" % peer_id
	if not GameState.ALL_TEAMS.has(trusted_team):
		trusted_team = GameState.ALL_TEAMS[0]
	return {"name": trusted_name, "team": trusted_team}

@rpc("any_peer", "reliable")
func _rpc_submit_lobby_player(peer_id: int, pname: String, team: String) -> void:
	if not multiplayer.is_server() or session_state != SessionState.HOSTING or not in_lobby:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id or not connected_peers.has(sender_id):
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
func _rpc_lobby_player_left(peer_id: int) -> void:
	if multiplayer.get_remote_sender_id() != 1 or peer_id <= 1:
		return
	connected_peers.erase(peer_id)
	lobby_players.erase(peer_id)
	_peer_latest_states.erase(peer_id)
	_peer_latest_snapshots.erase(peer_id)
	_peer_vehicle_seats.erase(peer_id)	
	_entity_damage_last_msec.erase(peer_id)
	_grenade_last_throw_msec.erase(peer_id)
	_smoke_last_throw_msec.erase(peer_id)
	_vehicle_repair_last_msec.erase(peer_id)
	_emit_lobby_list()
	peer_left.emit(peer_id)
	_log_network_event("أبلغ المضيف هذا الجهاز بمغادرة اللاعب peer_id=%d" % peer_id)

func _reject_match_preparation(token: String, reason: String) -> void:
	_active_match_token = token
	_match_phase = MatchPreparationPhase.ABORTED
	_match_phase_started_msec = 0
	in_lobby = false
	session_state = SessionState.MATCH_PREPARING
	GameState.is_multiplayer = true
	GameState.match_active = false
	offline_confirmation_required = true
	_stop_room_advertising()
	_set_connection_status("رفض هذا الجهاز تجهيز المباراة: %s" % reason, false)
	rpc_id(1, "_rpc_client_match_config_ack", token, false, reason.substr(0, 200))
	Loader.show_failure("رفض الجهاز إعدادات أو حالة بدء المباراة. لم تبدأ أي مباراة منفصلة.\n%s\nأعد إلى القائمة، ثم تحقق من توافق الإصدار والإعدادات." % reason)

@rpc("authority", "reliable")
func _rpc_prepare_match(token: String, config: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or token.strip_edges().is_empty():
		return
	if session_state == SessionState.MATCH_PREPARING and token == _active_match_token and _match_phase != MatchPreparationPhase.ABORTED:
		rpc_id(1, "_rpc_client_match_config_ack", token, true, "")
		return
	if session_state != SessionState.LOBBY or not GameState.is_multiplayer:
		_reject_match_preparation(token, "الجهاز ليس في غرفة انتظار LAN معتمدة.")
		return
	var validation_error := _validate_and_apply_match_config(config)
	if not validation_error.is_empty():
		_log_network_event("رفض إعدادات المباراة المرسلة؛ %s" % validation_error)
		_reject_match_preparation(token, validation_error)
		return
	_active_match_token = token
	_active_match_config = config.duplicate(true)
	_match_phase = MatchPreparationPhase.WAITING_CONFIG_ACKS
	_match_phase_started_msec = Time.get_ticks_msec()
	_match_expected_peers.clear()
	_match_expected_peers[1] = true
	_match_config_acks.clear()
	_match_ready_peers.clear()
	_local_match_ready_sent = false
	in_lobby = false
	session_state = SessionState.MATCH_PREPARING
	GameState.match_active = false
	_stop_room_advertising()
	_log_network_event("استلم العميل إعدادات المباراة وطبقها؛ token=%s config=%s" % [token, str(config)])
	_set_connection_status("استلم جهازك إعدادات المضيف وتحقق منها. ينتظر أمر بدء تحميل الخريطة.", true)
	rpc_id(1, "_rpc_client_match_config_ack", token, true, "")

@rpc("any_peer", "reliable")
func _rpc_client_match_config_ack(token: String, accepted: bool, reason: String) -> void:
	if not multiplayer.is_server() or _match_phase != MatchPreparationPhase.WAITING_CONFIG_ACKS:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or token != _active_match_token or not _match_expected_peers.has(sender_id):
		_log_network_event("تجاهل تأكيد إعدادات غير متوقع من peer_id=%d" % sender_id)
		return
	if not accepted:
		var profile := str(lobby_players.get(sender_id, {}).get("name", "اللاعب %d" % sender_id))
		_abort_match_preparation("تعذر على %s تطبيق إعدادات المباراة: %s" % [profile, reason.substr(0, 160)])
		return
	_match_config_acks[sender_id] = true
	_log_network_event("أكد peer_id=%d استلام إعدادات المباراة (%d/%d)" % [sender_id, _match_config_acks.size(), _match_expected_peers.size()])
	_try_begin_match_world_loading()

@rpc("authority", "reliable")
func _rpc_begin_match_world_load(token: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_begin_client_match_world_loading(token)

@rpc("any_peer", "reliable")
func _rpc_client_match_world_ready(token: String, selected_team: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or token != _active_match_token or not _match_expected_peers.has(sender_id):
		return
	if _match_phase != MatchPreparationPhase.LOADING_WORLD and _match_phase != MatchPreparationPhase.WAITING_WORLD_READY:
		return
	if not GameState.get_active_teams().has(selected_team):
		_abort_match_preparation("أرسل أحد الأجهزة اختيار فريق غير متوافق مع إعدادات المضيف.")
		return
	_match_ready_peers[sender_id] = true
	if lobby_players.has(sender_id):
		var player_info: Dictionary = lobby_players[sender_id]
		player_info["team"] = selected_team
		lobby_players[sender_id] = player_info
	_emit_lobby_list()
	_log_network_event("أكد peer_id=%d جاهزية العالم والفريق (%d/%d)" % [sender_id, _match_ready_peers.size(), _match_expected_peers.size()])
	_try_commit_match_start()

@rpc("any_peer", "reliable")
func _rpc_client_match_world_failed(token: String, reason: String) -> void:
	if not multiplayer.is_server() or token != _active_match_token:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or not _match_expected_peers.has(sender_id):
		return
	var profile := str(lobby_players.get(sender_id, {}).get("name", "اللاعب %d" % sender_id))
	_abort_match_preparation("فشل تحميل العالم على جهاز %s: %s" % [profile, reason.substr(0, 160)])

@rpc("authority", "reliable")
func _rpc_commit_match_start(token: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or token != _active_match_token:
		return
	if _match_phase != MatchPreparationPhase.WAITING_WORLD_READY:
		return
	_apply_match_start_commit(token)

@rpc("authority", "reliable")
func _rpc_match_start_aborted(token: String, reason: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or token != _active_match_token:
		return
	if _match_phase == MatchPreparationPhase.RUNNING or _match_phase == MatchPreparationPhase.ABORTED:
		return
	_match_phase = MatchPreparationPhase.ABORTED
	_match_phase_started_msec = 0
	GameState.match_active = false
	offline_confirmation_required = true
	_log_network_event("استلم العميل إلغاء بدء المباراة من المضيف: %s" % reason)
	_set_connection_status(reason, false)
	match_start_aborted.emit(reason)
	Loader.show_failure("ألغى المضيف بداية المباراة لأن جميع الأجهزة لم تجهز بنجاح.\n%s\nلن تبدأ مباراة منفصلة تلقائياً." % reason)

# يستقبل المضيف إعلان ظهور العميل، ثم يمرره كرسالة صادرة من سلطة المضيف.
@rpc("any_peer", "reliable")
func _rpc_submit_player_presence(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or peer_id != sender_id or not connected_peers.has(sender_id):
		return
	if not _is_valid_network_position(pos) or not is_finite(yaw):
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)
	var accepted: Dictionary = _peer_latest_states.get(peer_id, {})
	if accepted.is_empty():
		return
	rpc("_rpc_player_presence", peer_id, accepted["pos"], accepted["yaw"], accepted["hp"], accepted["team"], accepted["name"])

@rpc("authority", "reliable")
func _rpc_player_presence(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)

# تحديثات الحركة تسلك المسار نفسه عبر المضيف، لكن بنمط غير موثوق ومرتب لتقليل التأخير.
@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_player_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or peer_id != sender_id or not connected_peers.has(sender_id):
		return
	if not _is_valid_network_position(pos) or not is_finite(yaw):
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)
	var accepted: Dictionary = _peer_latest_states.get(peer_id, {})
	if accepted.is_empty():
		return
	rpc("_rpc_player_state", peer_id, accepted["pos"], accepted["yaw"], accepted["hp"], accepted["team"], accepted["name"])

@rpc("authority", "unreliable_ordered")
func _rpc_player_state(peer_id: int, pos: Vector3, yaw: float, hp: int, team: String, pname: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_record_peer_state(peer_id, pos, yaw, hp, team, pname)

@rpc("any_peer", "unreliable")
func _rpc_submit_player_shot(peer_id: int, origin: Vector3, end_pos: Vector3) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id or not connected_peers.has(sender_id):
		return
	if not _peer_latest_snapshots.has(sender_id):
		return
	var sender_pos: Vector3 = _peer_latest_snapshots[sender_id].get("pos", Vector3.INF)
	if typeof(origin) != TYPE_VECTOR3 or typeof(end_pos) != TYPE_VECTOR3 or sender_pos == Vector3.INF:
		return
	if not is_finite(origin.x) or not is_finite(origin.y) or not is_finite(origin.z) or not is_finite(end_pos.x) or not is_finite(end_pos.y) or not is_finite(end_pos.z):
		return
	if sender_pos.distance_to(origin) > 8.5 or origin.distance_to(end_pos) > 275.0 or not _is_valid_network_position(origin) or not _is_valid_network_position(end_pos):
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

func broadcast_bot_shot(bot_id: int, origin: Vector3, end_pos: Vector3) -> void:
	if not GameState.is_multiplayer or _peer == null or not multiplayer.is_server() or bot_id < 0:
		return
	rpc("_rpc_bot_shot", bot_id, origin, end_pos)

@rpc("authority", "unreliable")
func _rpc_bot_shot(bot_id: int, origin: Vector3, end_pos: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or bot_id < 0:
		return
	if not _is_valid_network_position(origin) or not _is_valid_network_position(end_pos) or origin.distance_to(end_pos) > 275.0:
		return
	bot_shot_received.emit(bot_id, origin, end_pos)

@rpc("any_peer", "reliable")
func _rpc_submit_damage(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or target_peer_id <= 0 or target_peer_id == sender_id:
		return
	if target_peer_id != 1 and not connected_peers.has(target_peer_id):
		return
	if amount <= 0 or not _damage_request_rate_allowed(sender_id):
		return
	var attacker_pos := _network_peer_position(sender_id)
	var victim_pos := _network_peer_position(target_peer_id)
	var max_damage := _max_expected_player_hit_damage(sender_id)
	if attacker_pos == Vector3.INF or victim_pos == Vector3.INF or max_damage <= 0 or amount > max_damage:
		return
	# لا تنفذ RayCast داخل callback الخاص بـ RPC؛ فحص خط الرؤية يتم مرة واحدة
	# داخل _physics_process في _apply_authoritative_peer_damage بعد وضع الطلب في الطابور.
	if not _is_peer_weapon_in_range(sender_id, victim_pos):
		return
	var profile: Dictionary = _trusted_peer_profile(sender_id, attacker_name, attacker_team)
	var trusted_team := str(profile["team"])
	var victim_team := _network_peer_team(target_peer_id)
	if GameState.game_mode != GameState.GameMode.FREE_ROAM and GameState.ALL_TEAMS.has(trusted_team) and trusted_team == victim_team:
		return
	var safe_amount: int = mini(amount, 500)
	_queue_authority_hit({
		"kind": "peer_damage", "sender_id": sender_id, "target_peer_id": target_peer_id,
		"amount": safe_amount, "attacker_name": str(profile["name"]), "attacker_team": trusted_team
	})

func _apply_authoritative_peer_damage(request: Dictionary) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender_id := int(request.get("sender_id", -1))
	var target_peer_id := int(request.get("target_peer_id", -1))
	if sender_id <= 1 or not connected_peers.has(sender_id) or target_peer_id <= 0:
		return
	if target_peer_id != 1 and not connected_peers.has(target_peer_id):
		return
	if sender_id == target_peer_id:
		return
	var attacker_pos := _network_peer_position(sender_id)
	var victim_pos := _network_peer_position(target_peer_id)
	var amount := int(request.get("amount", 0))
	var max_damage := _max_expected_player_hit_damage(sender_id)
	if attacker_pos == Vector3.INF or victim_pos == Vector3.INF or max_damage <= 0 or amount <= 0 or amount > max_damage:
		return
	if not _is_peer_weapon_in_range(sender_id, victim_pos) or not _has_clear_network_shot(sender_id, victim_pos):
		return
	var attacker_team := str(request.get("attacker_team", ""))
	if GameState.game_mode != GameState.GameMode.FREE_ROAM and GameState.ALL_TEAMS.has(attacker_team) and attacker_team == _network_peer_team(target_peer_id):
		return
	_deliver_damage(target_peer_id, amount, str(request.get("attacker_name", "لاعب")).substr(0, 32), attacker_team)

@rpc("authority", "reliable")
func _rpc_apply_damage(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or target_peer_id != get_my_peer_id():
		return
	if amount > 0:
		peer_damage_received.emit(target_peer_id, mini(amount, 500), attacker_name.substr(0, 32), attacker_team)

@rpc("any_peer", "reliable")
func _rpc_submit_door_state(door_id: int, is_open: bool) -> void:
	if not multiplayer.is_server() or not GameState.match_active or door_id < 0:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or not connected_peers.has(sender_id):
		return
	var door: Node3D = null
	for candidate in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(candidate) and candidate is Node3D and int(candidate.get("door_id")) == door_id:
			door = candidate as Node3D
			break
	if door == null or not _peer_is_near_entity(sender_id, door.global_position, 8.0):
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
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or not connected_peers.has(sender_id):
		return
	# لا نأخذ هوية القاتل من العميل القتيل؛ نعتمد آخر ضرر أرسله المضيف فعلياً لهذا اللاعب.
	var credit: Dictionary = _last_player_damage_credit.get(sender_id, {})
	var credit_age := Time.get_ticks_msec() - int(credit.get("at", 0))
	var trusted_team := ""
	var trusted_name := "البيئة"
	if not credit.is_empty() and credit_age >= 0 and credit_age <= 15000:
		trusted_team = str(credit.get("team", ""))
		trusted_name = str(credit.get("name", "البيئة")).substr(0, 32)
	elif GameState.ALL_TEAMS.has(killer_team):
		# احتياط للأحداث البيئية/الضرر غير المباشر الذي لا يستهدف لاعباً عبر RPC.
		trusted_team = ""
		trusted_name = "البيئة"
	_last_player_damage_credit.erase(sender_id)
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
	if not multiplayer.is_server() or not GameState.match_active or plot_id < 0 or tier < 0 or tier > 2:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or not connected_peers.has(sender_id):
		return
	var managers := get_tree().get_nodes_in_group("construction_manager")
	if managers.is_empty():
		return
	var construction := managers[0]
	if not construction.has_method("get_plot_states"):
		return
	var plot_states: Array = construction.call("get_plot_states")
	if plot_id >= plot_states.size() or str(plot_states[plot_id].get("state", "")) != "empty":
		return
	var profile: Dictionary = _trusted_peer_profile(sender_id, buyer_name, "blue")
	var trusted_name: String = str(profile["name"])
	build_order_received.emit(plot_id, tier, trusted_name)
	rpc("_rpc_build_order", plot_id, tier, trusted_name)

@rpc("authority", "reliable")
func _rpc_build_order(plot_id: int, tier: int, buyer_name: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if plot_id >= 0:
		build_order_received.emit(plot_id, clampi(tier, 0, 2), buyer_name.substr(0, 32))

func request_seat_change(vehicle_id: int, seat: int) -> void:
	if not GameState.is_multiplayer or _peer == null or vehicle_id < 0 or seat < 0:
		return
	var sender_id: int = get_my_peer_id()
	if multiplayer.is_server():
		var car := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
		if car == null or seat >= car.seats.size() or car.is_destroyed:
			return
		var occupant: Node = car.seats[seat]
		if occupant != null and is_instance_valid(occupant):
			return
		for owner_value in _peer_vehicle_seats.keys():
			var owner_id := int(owner_value)
			var claim: Vector2i = _peer_vehicle_seats[owner_id]
			if owner_id != sender_id and claim.x == vehicle_id and claim.y == seat:
				return
		_peer_vehicle_seats[sender_id] = Vector2i(vehicle_id, seat)
		seat_received.emit(sender_id, vehicle_id, seat)
		rpc("_rpc_seat", sender_id, vehicle_id, seat)
	else:
		rpc_id(1, "_rpc_submit_seat", sender_id, vehicle_id, seat)

func send_seat(vehicle_id: int, seat: int) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var sender_id: int = get_my_peer_id()
	if multiplayer.is_server():
		if vehicle_id < 0 or seat < 0:
			_peer_vehicle_seats.erase(sender_id)
		else:
			var local_car := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
			if local_car == null or seat >= local_car.seats.size() or local_car.seats[seat] == null or not is_instance_valid(local_car.seats[seat]):
				_log_network_event("رفض حالة مقعد محلية غير صالحة: peer=%d vehicle=%d seat=%d" % [sender_id, vehicle_id, seat])
				return
			_peer_vehicle_seats[sender_id] = Vector2i(vehicle_id, seat)
		seat_received.emit(sender_id, vehicle_id, seat)
		rpc("_rpc_seat", sender_id, vehicle_id, seat)
	else:
		# لا يحجز العميل المقعد لدى المضيف من تلقاء نفسه؛ المضيف يعيد
		# الحالة المعتمدة أو يعيد المقعد السابق عند رفض الطلب.
		rpc_id(1, "_rpc_submit_seat", sender_id, vehicle_id, seat)

func broadcast_peer_seat_state(peer_id: int, vehicle_id: int, seat: int) -> void:
	if not GameState.is_multiplayer or _peer == null or not multiplayer.is_server() or peer_id <= 1:
		return
	if vehicle_id >= 0 and seat >= 0:
		return
	_peer_vehicle_seats.erase(peer_id)
	seat_received.emit(peer_id, -1, -1)
	rpc("_rpc_seat", peer_id, -1, -1)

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
	var requester := get_my_peer_id()
	if multiplayer.is_server():
		_authority_request_vehicle_swap(requester, driver_peer)
	else:
		rpc_id(1, "_rpc_submit_swap_request", driver_peer)

func send_swap_answer(requester_peer: int, accepted: bool) -> void:
	if not GameState.is_multiplayer or _peer == null or requester_peer <= 0:
		return
	var driver_peer := get_my_peer_id()
	if multiplayer.is_server():
		_authority_complete_vehicle_swap(driver_peer, requester_peer, accepted)
	else:
		rpc_id(1, "_rpc_submit_swap_answer", requester_peer, accepted)

@rpc("any_peer", "reliable")
func _rpc_submit_seat(peer_id: int, vehicle_id: int, seat: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id or not connected_peers.has(sender_id):
		return
	var accepted := false
	var requested := Vector2i(vehicle_id, seat)
	var previous: Vector2i = _peer_vehicle_seats.get(sender_id, Vector2i(-1, -1))
	if vehicle_id < 0 and seat < 0:
		_peer_vehicle_seats.erase(sender_id)
		accepted = true
	else:
		var car := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
		if car != null and seat >= 0 and seat < car.seats.size() and not car.is_destroyed:
			# السماح بهامش أكبر قليلاً يعالج تأخر Snapshot على الأجهزة القديمة،
			# لكن لا نعتمد أي حجز بعيد عن المركبة.
			var near_car := _peer_is_near_entity(sender_id, car.global_position, 10.0)
			var occupant: Node = car.seats[seat]
			var occupant_ok := occupant == null or not is_instance_valid(occupant) or (occupant is RemotePlayer and int((occupant as RemotePlayer).peer_id) == sender_id)
			var claim_ok := true
			for owner_value in _peer_vehicle_seats.keys():
				var owner_id := int(owner_value)
				var claim: Vector2i = _peer_vehicle_seats[owner_id]
				if owner_id != sender_id and claim.x == vehicle_id and claim.y == seat:
					claim_ok = false
					break
			if near_car and occupant_ok and claim_ok:
				_peer_vehicle_seats[sender_id] = requested
				accepted = true
	if not accepted:
		# رد موثوق حتى لا يبقى العميل محجوزاً محلياً في مقعد رفضه المضيف.
		_log_network_event("رفض حجز مقعد peer=%d requested=%s previous=%s" % [sender_id, str(requested), str(previous)])
		rpc_id(sender_id, "_rpc_seat", sender_id, previous.x, previous.y)
		return
	seat_received.emit(sender_id, vehicle_id, seat)
	rpc("_rpc_seat", sender_id, vehicle_id, seat)

@rpc("authority", "reliable")
func _rpc_seat(peer_id: int, vehicle_id: int, seat: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	seat_received.emit(peer_id, vehicle_id, seat)

@rpc("authority", "reliable")
func _rpc_seat_swap(vehicle_id: int, new_driver: int, old_driver: int, old_driver_seat: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	seat_swap_received.emit(vehicle_id, new_driver, old_driver, old_driver_seat)

@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_drive(peer_id: int, vehicle_id: int, pos: Vector3, yaw: float, speed: float) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id or not connected_peers.has(sender_id):
		return
	var car := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
	if car == null or typeof(pos) != TYPE_VECTOR3 or not is_finite(yaw) or not is_finite(speed):
		return
	var claim: Vector2i = _peer_vehicle_seats.get(sender_id, Vector2i(-1, -1))
	if claim.x != vehicle_id or claim.y != 0:
		return
	if not _is_valid_network_position(pos):
		return
	if pos.distance_to(car.global_position) > 36.0:
		return
	var safe_speed := clampf(speed, -car.max_speed * 1.5, car.max_speed * 1.5)
	drive_received.emit(sender_id, vehicle_id, pos, wrapf(yaw, -PI * 4.0, PI * 4.0), safe_speed)
	rpc("_rpc_drive", sender_id, vehicle_id, pos, wrapf(yaw, -PI * 4.0, PI * 4.0), safe_speed)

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
	_authority_request_vehicle_swap(sender_id, driver_peer)

func _authority_request_vehicle_swap(requester_peer: int, driver_peer: int) -> void:
	if not multiplayer.is_server() or requester_peer <= 0 or driver_peer <= 0 or requester_peer == driver_peer:
		return
	if driver_peer > 1 and not connected_peers.has(driver_peer):
		return
	var requester_seat: Vector2i = _peer_vehicle_seats.get(requester_peer, Vector2i(-1, -1))
	var driver_seat: Vector2i = _peer_vehicle_seats.get(driver_peer, Vector2i(-1, -1))
	if requester_seat.x < 0 or requester_seat.y <= 0 or driver_seat.x != requester_seat.x or driver_seat.y != 0:
		_log_network_event("رفض طلب تبديل القيادة: requester=%d driver=%d requester_seat=%s driver_seat=%s" % [requester_peer, driver_peer, str(requester_seat), str(driver_seat)])
		if requester_peer == 1:
			swap_answered.emit(requester_peer, false)
		else:
			rpc_id(requester_peer, "_rpc_swap_answer", requester_peer, false)
		return
	_pending_vehicle_swaps[requester_peer] = {
		"driver": driver_peer,
		"vehicle_id": requester_seat.x,
		"seat": requester_seat.y,
		"at": Time.get_ticks_msec()
	}
	if driver_peer == 1:
		swap_requested.emit(requester_peer)
	else:
		rpc_id(driver_peer, "_rpc_swap_request", requester_peer)

@rpc("any_peer", "reliable")
func _rpc_submit_swap_answer(requester_peer: int, accepted: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or requester_peer <= 0 or requester_peer == sender_id:
		return
	_authority_complete_vehicle_swap(sender_id, requester_peer, accepted)

func _authority_complete_vehicle_swap(driver_peer: int, requester_peer: int, accepted: bool) -> void:
	if not multiplayer.is_server() or not _pending_vehicle_swaps.has(requester_peer):
		return
	var pending: Dictionary = _pending_vehicle_swaps[requester_peer]
	_pending_vehicle_swaps.erase(requester_peer)
	if int(pending.get("driver", -1)) != driver_peer:
		return
	var vehicle_id := int(pending.get("vehicle_id", -1))
	var passenger_seat := int(pending.get("seat", -1))
	var requester_seat: Vector2i = _peer_vehicle_seats.get(requester_peer, Vector2i(-1, -1))
	var driver_seat: Vector2i = _peer_vehicle_seats.get(driver_peer, Vector2i(-1, -1))
	var valid_now := requester_seat == Vector2i(vehicle_id, passenger_seat) and driver_seat == Vector2i(vehicle_id, 0)
	var car := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
	var accepted_now := accepted and valid_now and car != null and not car.is_destroyed and passenger_seat > 0 and passenger_seat < car.seats.size()
	if accepted_now:
		# يغيّر المضيف المقعدين كمعاملة واحدة، ثم يرسل النتيجة الموثوقة لكل الأجهزة.
		_peer_vehicle_seats[requester_peer] = Vector2i(vehicle_id, 0)
		_peer_vehicle_seats[driver_peer] = Vector2i(vehicle_id, passenger_seat)
		# بث ذري واحد لتبديل المقعدين معاً لمنع انتقال السائق السابق لحظياً إلى مقعد ثالث.
		seat_swap_received.emit(vehicle_id, requester_peer, driver_peer, passenger_seat)
		rpc("_rpc_seat_swap", vehicle_id, requester_peer, driver_peer, passenger_seat)
		_log_network_event("اعتمد المضيف نقل القيادة: السائق الجديد=%d والمقعد السابق للسائق=%d في المركبة=%d" % [requester_peer, driver_peer, vehicle_id])
	if requester_peer == 1:
		swap_answered.emit(requester_peer, accepted_now)
	elif connected_peers.has(requester_peer):
		rpc_id(requester_peer, "_rpc_swap_answer", requester_peer, accepted_now)

@rpc("authority", "reliable")
func _rpc_swap_request(requester_peer: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	swap_requested.emit(requester_peer)

@rpc("authority", "reliable")
func _rpc_swap_answer(requester_peer: int, accepted: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	swap_answered.emit(requester_peer, accepted)

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		var lobby_open := session_state == SessionState.HOSTING and in_lobby
		var active_match_open := session_state == SessionState.MATCH and _match_phase == MatchPreparationPhase.RUNNING and GameState.match_active
		if not lobby_open and not active_match_open:
			var closed_message := "الغرفة لا تقبل الانضمام الآن؛ المضيف يجهز المباراة أو أن الجلسة انتهت."
			_log_network_event("رفض اتصال peer_id=%d؛ الحالة=%s phase=%s" % [id, str(session_state), str(_match_phase)])
			_set_connection_status("لا يمكن الانضمام الآن؛ المباراة ليست في حالة تسمح بالدخول.", false)
			_notify_then_disconnect_peer(id, closed_message)
			return
		if connected_peers.size() + _pending_handshakes.size() >= MAX_PLAYERS:
			var full_message := "الغرفة ممتلئة ولا يمكنها استقبال لاعب إضافي."
			_log_network_event("رفض اتصال peer_id=%d بسبب بلوغ الحد الأعلى للاعبين" % id)
			_set_connection_status("الغرفة ممتلئة؛ لم يتم قبول اتصال اللاعب peer_id=%d." % id, false)
			_notify_then_disconnect_peer(id, full_message)
			return
		_pending_handshakes[id] = Time.get_ticks_msec()
		_configure_peer_timeout(id)
		_log_network_event("اتصال ENet أولي من peer_id=%d؛ ينتظر مصافحة إصدار العميل" % id)
		_set_connection_status("اتصل جهاز جديد مبدئياً (peer_id=%d). جارٍ التحقق من الإصدار قبل إضافته للغرفة." % id, true)
	else:
		if id == 1:
			connected_peers[1] = true
			_log_network_event("تم إنشاء قناة ENet مع المضيف peer_id=1؛ بانتظار نتيجة المصافحة")

func _on_peer_disconnected(id: int) -> void:
	var was_pending := _pending_handshakes.has(id)
	_pending_handshakes.erase(id)
	_pending_late_joins.erase(id)
	_rejecting_peers.erase(id)
	var was_known := connected_peers.has(id) or lobby_players.has(id) or _peer_latest_states.has(id)
	connected_peers.erase(id)
	lobby_players.erase(id)
	_peer_latest_states.erase(id)
	_peer_latest_snapshots.erase(id)
	_peer_vehicle_seats.erase(id)
	for requester_value in _pending_vehicle_swaps.keys():
		var pending_swap: Dictionary = _pending_vehicle_swaps[requester_value]
		var requester_id := int(requester_value)
		var driver_id := int(pending_swap.get("driver", -1))
		if requester_id == id or driver_id == id:
			_pending_vehicle_swaps.erase(requester_value)
			# لا نترك الراكب منتظراً موافقة سائق غادر الغرفة.
			if requester_id != id:
				if requester_id == 1:
					swap_answered.emit(requester_id, false)
				elif connected_peers.has(requester_id):
					rpc_id(requester_id, "_rpc_swap_answer", requester_id, false)
	_entity_damage_last_msec.erase(id)
	_grenade_last_throw_msec.erase(id)
	_smoke_last_throw_msec.erase(id)
	_vehicle_repair_last_msec.erase(id)
	_last_player_damage_credit.erase(id)
	_player_noise_last_msec.erase(id)
	_emit_lobby_list()
	if was_known:
		_log_network_event("انقطع اللاعب peer_id=%d من الجلسة" % id)
		if session_state == SessionState.MATCH:
			GameState.show_toast("غادر لاعب المباراة")
		peer_left.emit(id)
		if multiplayer.is_server():
			rpc("_rpc_lobby_player_left", id)
			if is_match_preparing() and _match_expected_peers.has(id):
				_abort_match_preparation("انقطع أحد اللاعبين أثناء تجهيز المباراة (peer_id=%d). أُلغيت البداية على جميع الأجهزة." % id)
			elif session_state == SessionState.HOSTING:
				_set_connection_status("غادر اللاعب %d غرفة الانتظار." % id, true)
	else:
		_log_network_event("انقطع اتصال غير معتمد peer_id=%d" % id)
		if was_pending and multiplayer.is_server() and session_state == SessionState.HOSTING:
			_set_connection_status("غادر جهاز أثناء التحقق قبل اكتمال الانضمام (peer_id=%d)." % id, false)

func _on_connected_to_server() -> void:
	if session_state != SessionState.CONNECTING:
		_log_network_event("وصل حدث connected_to_server خارج حالة CONNECTING؛ تم تجاهله")
		return
	_configure_peer_timeout(1)
	_enet_connection_established = true
	_connection_started_msec = Time.get_ticks_msec()
	_log_network_event("نجح اتصال ENet فعلياً بالمضيف؛ peer_id=%d؛ بانتظار مصافحة المضيف" % get_my_peer_id())
	_set_connection_status("تم إنشاء اتصال ENet. يجري الآن التحقق من توافق الإصدار وتسجيل اللاعب في غرفة الانتظار...", true)
	rpc_id(1, "_rpc_submit_client_hello", GAME_VERSION, NETWORK_PROTOCOL_VERSION, GameState.player_name, GameState.player_team)


func _configure_peer_timeout(peer_id: int) -> void:
	if _peer == null or peer_id <= 0:
		return
	var enet_peer := _peer.get_peer(peer_id)
	if enet_peer != null:
		enet_peer.set_timeout(ENET_TIMEOUT_FACTOR, ENET_TIMEOUT_MIN_MS, ENET_TIMEOUT_MAX_MS)
		enet_peer.ping_interval(1000)
		_log_network_event("ضبط مهلة ENet للند peer_id=%d إلى حد أقصى 90 ثانية لدعم توقف Android المؤقت" % peer_id)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_application_paused = true
		_application_paused_at_msec = Time.get_ticks_msec()
		_log_network_event("توقف التطبيق مؤقتاً في الخلفية؛ الحالة=%s" % str(session_state))
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		var paused_for := 0
		if _application_paused_at_msec > 0:
			paused_for = maxi(0, Time.get_ticks_msec() - _application_paused_at_msec)
		_application_paused = false
		_application_paused_at_msec = 0
		_log_network_event("عاد التطبيق من الخلفية بعد %d ms؛ فحص قناة ENet" % paused_for)
		if _peer != null:
			if multiplayer.is_server():
				for peer_value in connected_peers.keys():
					var peer_id := int(peer_value)
					if peer_id > 1:
						_configure_peer_timeout(peer_id)
			elif session_state == SessionState.LOBBY or session_state == SessionState.MATCH or session_state == SessionState.MATCH_PREPARING:
				_configure_peer_timeout(1)
				var active_peer := multiplayer.multiplayer_peer
				if active_peer != null and active_peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
					_log_network_event("وجد التطبيق قناة مضيف منقطعة عند العودة من الخلفية")
					call_deferred("_on_server_disconnected")

func _on_connection_failed() -> void:
	if session_state != SessionState.CONNECTING:
		_log_network_event("وصل connection_failed بعد انتهاء طلب الاتصال؛ تم تجاهله")
		return
	_fail_client_connection("فشل اتصال ENet بالمضيف. تأكد أن الهاتفين على شبكة Wi-Fi نفسها، وأن عنوان المضيف صحيح، وأن UDP:%d غير محجوب." % GAME_PORT)

func _on_server_disconnected() -> void:
	if session_state == SessionState.IDLE:
		return
	var was_pending := session_state == SessionState.CONNECTING
	var was_lobby := session_state == SessionState.LOBBY
	var was_preparing := session_state == SessionState.MATCH_PREPARING
	var was_active := was_lobby or was_preparing or session_state == SessionState.MATCH
	var previous_ip := connection_target_ip
	var reason := "انقطع اتصال المضيف قبل اكتمال التحقق من إصدار اللعبة." if was_pending else "انقطع اتصال المضيف. أُوقفت الجلسة الجماعية؛ لن تتحول إلى مباراة فردية تلقائياً."
	_log_network_event("server_disconnected؛ الحالة السابقة=%s" % ("CONNECTING" if was_pending else "جلسة نشطة"))
	offline_confirmation_required = true
	leave_room(false)
	_set_connection_status(reason, false)
	if was_preparing and is_instance_valid(Loader):
		Loader.show_failure(reason + " لم تبدأ المباراة على هذا الجهاز.")
	elif was_active and get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/main_menu.tscn":
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	if was_lobby and previous_ip.is_valid_ip_address():
		# محاولتان فقط لاستعادة غرفة الانتظار إذا كان انقطاع Wi-Fi مؤقتاً.
		# لا نحاول استئناف جولة نشطة دون Snapshot كامل لحالة المباراة.
		_auto_reconnect_active = true
		_auto_reconnect_ip = previous_ip
		_auto_reconnect_attempts = 2
		_auto_reconnect_timer = 1.5
		_set_connection_status(reason + " ستتم محاولتان محدودتان لإعادة الاتصال بالغرفة.", false)
	else:
		_auto_reconnect_active = false
		call_deferred("start_scanning")

func _fail_client_connection(message: String) -> void:
	if session_state != SessionState.CONNECTING:
		return
	_log_network_event("فشل الاتصال: " + message)
	offline_confirmation_required = true
	var retry_was_active := _auto_reconnect_active
	leave_room(false if retry_was_active else true)
	_set_connection_status(message, false)
	if retry_was_active and _auto_reconnect_attempts > 0:
		_auto_reconnect_timer = 2.5
	else:
		_auto_reconnect_active = false
		call_deferred("start_scanning")

@rpc("any_peer", "reliable")
func _rpc_submit_client_hello(client_version: String, protocol_version: int, client_name: String, client_team: String) -> void:
	if not multiplayer.is_server():
		return
	var lobby_open := session_state == SessionState.HOSTING and in_lobby
	var active_match_open := session_state == SessionState.MATCH and _match_phase == MatchPreparationPhase.RUNNING and GameState.match_active
	if not lobby_open and not active_match_open:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or not _pending_handshakes.has(sender_id):
		_log_network_event("تجاهل مصافحة غير متوقعة من peer_id=%d" % sender_id)
		return
	if client_version != GAME_VERSION or protocol_version != NETWORK_PROTOCOL_VERSION:
		var message := "اختلاف إصدار اللعبة أو بروتوكول الشبكة. المضيف %s/%d، جهازك %s/%d. ثبّت النسخة نفسها على الهاتفين." % [GAME_VERSION, NETWORK_PROTOCOL_VERSION, client_version, protocol_version]
		_pending_handshakes.erase(sender_id)
		_log_network_event("رفض peer_id=%d بسبب اختلاف النسخة؛ %s" % [sender_id, message])
		_set_connection_status("رُفض عميل peer_id=%d بسبب اختلاف إصدار اللعبة أو بروتوكول LAN." % sender_id, false)
		_notify_then_disconnect_peer(sender_id, message)
		return
	var safe_name := client_name.strip_edges().replace("|", " ").replace("\n", " ").replace("\r", " ").substr(0, 24)
	if safe_name.is_empty():
		safe_name = "لاعب %d" % sender_id
	var safe_team := client_team if GameState.get_active_teams().has(client_team) else GameState.ALL_TEAMS[0]
	_pending_handshakes.erase(sender_id)
	connected_peers[sender_id] = true
	lobby_players[sender_id] = {"id": sender_id, "name": safe_name, "team": safe_team}
	_emit_lobby_list()
	peer_joined.emit(sender_id)
	if active_match_open:
		var assigned_team := _choose_late_join_team(safe_team)
		# احتفظ بالفريق المعتمد في سجل المضيف قبل استقبال Snapshot الأول.
		# وإلا قد يعيد التحقق تثبيت الفريق الذي أرسله العميل قبل موازنة الفرق.
		lobby_players[sender_id]["team"] = assigned_team
		_pending_late_joins[sender_id] = {"token": _active_match_token, "stage": "world", "at": Time.get_ticks_msec()}
		_log_network_event("قبول مصافحة لاعب متأخر peer_id=%d name=%s team=%s؛ بدء تسليم Snapshot المباراة" % [sender_id, safe_name, assigned_team])
		rpc_id(sender_id, "_rpc_late_join_offer", sender_id, _active_match_token, _active_match_config.duplicate(true), assigned_team, GameState.player_name)
		return
	_log_network_event("اكتملت المصافحة وقُبل العميل peer_id=%d name=%s؛ المتصلون=%d" % [sender_id, safe_name, connected_peers.size()])
	_set_connection_status("انضم %s إلى غرفة الانتظار بنجاح (peer_id=%d)." % [safe_name, sender_id], true)
	# تأكيد القبول يسبق لقطة أعضاء الغرفة على القناة الموثوقة نفسها.
	rpc_id(sender_id, "_rpc_client_accepted", sender_id, GameState.player_name)
	_send_lobby_snapshot(sender_id)
	for peer_value in connected_peers.keys():
		var existing_id := int(peer_value)
		if existing_id == sender_id or not connected_peers.has(existing_id):
			continue
		if lobby_players.has(sender_id):
			rpc_id(existing_id, "_rpc_lobby_player", sender_id, safe_name, safe_team)

func _choose_late_join_team(preferred: String) -> String:
	var active_teams := GameState.get_active_teams()
	if active_teams.is_empty():
		return GameState.ALL_TEAMS[0]
	if GameState.game_mode == GameState.GameMode.ZOMBIE or GameState.game_mode == GameState.GameMode.FREE_ROAM:
		return active_teams[0]
	var counts: Dictionary = {}
	for team_name in active_teams:
		counts[team_name] = 0
	for player_info in lobby_players.values():
		var t := str(player_info.get("team", ""))
		if counts.has(t):
			counts[t] = int(counts[t]) + 1
	var best := active_teams[0]
	for team_name in active_teams:
		if int(counts.get(team_name, 0)) < int(counts.get(best, 0)):
			best = team_name
	if active_teams.has(preferred) and int(counts.get(preferred, 0)) <= int(counts.get(best, 0)) + 1:
		return preferred
	return best

func is_late_joining_client() -> bool:
	return _late_joining_client

func notify_local_late_join_world_ready(initial_snapshot: Dictionary) -> void:
	if not _late_joining_client or _late_join_client_token.is_empty() or _peer == null or session_state != SessionState.MATCH_PREPARING:
		return
	rpc_id(1, "_rpc_client_late_join_world_ready", _late_join_client_token, initial_snapshot)
	_log_network_event("اكتمل إنشاء عالم اللاعب المتأخر؛ إرسال تعريف اللاعب لبدء نقل الحالة الكاملة")

@rpc("authority", "reliable")
func _rpc_late_join_offer(client_peer_id: int, token: String, config: Dictionary, assigned_team: String, host_name: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or session_state != SessionState.CONNECTING or client_peer_id != get_my_peer_id():
		return
	if token.is_empty() or config.is_empty() or not GameState.ALL_TEAMS.has(assigned_team):
		_fail_client_connection("وصلت بيانات انضمام متأخر غير صالحة من المضيف.")
		return
	var config_error := _validate_and_apply_match_config(config)
	if not config_error.is_empty():
		rpc_id(1, "_rpc_client_late_join_failed", token, config_error)
		_fail_client_connection(config_error)
		return
	GameState.player_team = assigned_team
	_active_match_token = token
	_active_match_config = config.duplicate(true)
	_late_join_client_token = token
	_late_joining_client = true
	_match_phase = MatchPreparationPhase.LOADING_WORLD
	_match_phase_started_msec = Time.get_ticks_msec()
	session_state = SessionState.MATCH_PREPARING
	in_lobby = false
	GameState.is_multiplayer = true
	GameState.match_active = false
	connected_peers[1] = true
	_connection_started_msec = 0
	_set_connection_status("انضممت إلى مباراة جارية. جارٍ تحميل الخريطة ثم استلام حالة الجولة الحالية…", true)
	_log_network_event("قبول عرض الانضمام المتأخر token=%s؛ الفريق=%s؛ المضيف=%s" % [token, assigned_team, host_name])
	Loader.call_deferred("go", "res://scenes/game_world.tscn")

@rpc("any_peer", "reliable")
func _rpc_client_late_join_world_ready(token: String, initial_snapshot: Dictionary) -> void:
	if not multiplayer.is_server() or session_state != SessionState.MATCH or _match_phase != MatchPreparationPhase.RUNNING or not GameState.match_active or token != _active_match_token:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not _pending_late_joins.has(sender):
		return
	var pending_info: Dictionary = _pending_late_joins[sender]
	if str(pending_info.get("token", "")) != token or str(pending_info.get("stage", "")) != "world":
		return
	_accept_player_snapshot(sender, initial_snapshot)
	if not _peer_latest_snapshots.has(sender):
		rpc_id(sender, "_rpc_late_join_failed", "تعذر التحقق من موقع اللاعب أو بياناته الأولية.")
		_pending_late_joins.erase(sender)
		if _peer != null:
			_peer.disconnect_peer(sender, true)
		return
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("build_late_join_snapshot"):
		rpc_id(sender, "_rpc_late_join_failed", "تعذر تجهيز Snapshot العالم الحالي على المضيف.")
		_pending_late_joins.erase(sender)
		if _peer != null:
			_peer.disconnect_peer(sender, true)
		return
	var payload: Dictionary = scene.call("build_late_join_snapshot")
	if payload.is_empty():
		rpc_id(sender, "_rpc_late_join_failed", "حالة المباراة الحالية غير جاهزة للإرسال.")
		_pending_late_joins.erase(sender)
		if _peer != null:
			_peer.disconnect_peer(sender, true)
		return
	_pending_late_joins[sender]["stage"] = "apply"
	_pending_late_joins[sender]["at"] = Time.get_ticks_msec()
	rpc_id(sender, "_rpc_late_join_world_snapshot", token, payload)
	_log_network_event("أرسل المضيف Snapshot كامل الانضمام المتأخر إلى peer_id=%d" % sender)

@rpc("authority", "reliable")
func _rpc_late_join_world_snapshot(token: String, payload: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _late_joining_client or token != _late_join_client_token or session_state != SessionState.MATCH_PREPARING:
		return
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("apply_late_join_snapshot"):
		rpc_id(1, "_rpc_client_late_join_failed", token, "مشهد المباراة لا يدعم استعادة الحالة الحالية.")
		return
	var applied := bool(scene.call("apply_late_join_snapshot", payload))
	if not applied:
		rpc_id(1, "_rpc_client_late_join_failed", token, "تعذر تطبيق حالة العالم الحالية.")
		return
	rpc_id(1, "_rpc_client_late_join_snapshot_applied", token)
	_log_network_event("تم تطبيق حالة المباراة المستلمة بنجاح؛ ننتظر اعتماد المضيف النهائي")

@rpc("any_peer", "reliable")
func _rpc_client_late_join_snapshot_applied(token: String) -> void:
	if not multiplayer.is_server() or token != _active_match_token:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not _pending_late_joins.has(sender) or str(_pending_late_joins[sender].get("stage", "")) != "apply":
		return
	var new_player_snapshot := get_peer_snapshot(sender)
	if new_player_snapshot.is_empty():
		return
	# يعلن المضيف اللاعب الجديد إلى كل العملاء الموجودين بعد أن استلم اللاعب الجديد صورة العالم.
	rpc("_rpc_player_snapshot", sender, new_player_snapshot)
	rpc_id(sender, "_rpc_late_join_commit", token)
	_pending_late_joins.erase(sender)
	_log_network_event("اكتمل الانضمام المتأخر peer_id=%d؛ أُعلن اللاعب لبقية الأجهزة" % sender)
	_set_connection_status("انضم لاعب جديد إلى المباراة الجارية.", true)

@rpc("authority", "reliable")
func _rpc_late_join_commit(token: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _late_joining_client or token != _late_join_client_token:
		return
	_late_joining_client = false
	_late_join_client_token = ""
	_match_phase = MatchPreparationPhase.RUNNING
	_match_phase_started_msec = 0
	session_state = SessionState.MATCH
	in_lobby = false
	GameState.is_multiplayer = true
	GameState.match_active = true
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("complete_late_join"):
		scene.call("complete_late_join")
	_set_connection_status("اكتمل الانضمام إلى المباراة الجارية. أصبحت متصلاً مع بقية اللاعبين.", true)
	_log_network_event("اعتماد نهائي للانضمام المتأخر token=%s" % token)

@rpc("authority", "reliable")
func _rpc_late_join_failed(message: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _late_joining_client:
		return
	_late_joining_client = false
	_late_join_client_token = ""
	GameState.match_active = false
	_set_connection_status(message, false)
	_log_network_event("فشل الانضمام المتأخر: %s" % message)
	leave_room(false)
	Loader.show_failure(message + "\nلم تتأثر المباراة لدى بقية اللاعبين.")

@rpc("any_peer", "reliable")
func _rpc_client_late_join_failed(token: String, reason: String) -> void:
	if not multiplayer.is_server() or token != _active_match_token:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not _pending_late_joins.has(sender):
		return
	_log_network_event("رفض الانضمام المتأخر peer_id=%d؛ السبب=%s" % [sender, reason.substr(0, 160)])
	_pending_late_joins.erase(sender)
	if connected_peers.has(sender):
		rpc_id(sender, "_rpc_late_join_failed", reason.substr(0, 220))
		if _peer != null:
			_peer.disconnect_peer(sender, true)

func _notify_then_disconnect_peer(peer_id: int, message: String) -> void:
	if _peer == null or not multiplayer.is_server() or peer_id <= 1:
		return
	_rejecting_peers[peer_id] = true
	rpc_id(peer_id, "_rpc_client_rejected", message)
	# اترك وقتاً قصيراً للحزمة الموثوقة كي تصل قبل إغلاق قناة ENet.
	get_tree().create_timer(0.6).timeout.connect(func():
		if _peer != null and _rejecting_peers.has(peer_id):
			_rejecting_peers.erase(peer_id)
			_peer.disconnect_peer(peer_id, true)
	)

@rpc("authority", "reliable")
func _rpc_client_accepted(client_peer_id: int, host_name: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or session_state != SessionState.CONNECTING:
		return
	if client_peer_id != get_my_peer_id():
		return
	session_state = SessionState.LOBBY
	in_lobby = true
	GameState.is_multiplayer = true
	connected_peers[1] = true
	_connection_started_msec = 0
	offline_confirmation_required = false
	_log_network_event("أكد المضيف قبول اللاعب؛ host_peer_id=1 local_peer_id=%d host=%s" % [client_peer_id, host_name])
	_auto_reconnect_active = false
	_auto_reconnect_ip = ""
	_auto_reconnect_attempts = 0
	_auto_reconnect_timer = 0.0
	_set_connection_status("تم الاتصال بالمضيف والانضمام إلى غرفة الانتظار بنجاح. اختر فرقتك وانتظر المضيف.", true)

@rpc("authority", "reliable")
func _rpc_client_rejected(message: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or session_state != SessionState.CONNECTING:
		return
	_fail_client_connection(message)


# -----------------------------------------------------------------------------
# LAN PART 4 — rich player state, authoritative world state and shared events.
# -----------------------------------------------------------------------------
func broadcast_player_snapshot(snapshot: Dictionary) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	var local_peer := get_my_peer_id()
	var payload: Dictionary = snapshot.duplicate(true)
	payload["name"] = GameState.player_name.substr(0, 32)
	payload["team"] = GameState.player_team
	payload["character_id"] = clampi(int(payload.get("character_id", CharacterData.selected())), 0, CharacterData.CHARACTERS.size() - 1)
	if multiplayer.is_server():
		_accept_player_snapshot(local_peer, payload)
		rpc("_rpc_player_snapshot", local_peer, payload)
	else:
		rpc_id(1, "_rpc_submit_player_snapshot", local_peer, payload)

func _sanitize_player_snapshot(peer_id: int, raw: Dictionary) -> Dictionary:
	var profile := _trusted_peer_profile(peer_id, str(raw.get("name", "لاعب")), str(raw.get("team", "blue")))
	var pos_value: Variant = raw.get("pos", Vector3.ZERO)
	var vel_value: Variant = raw.get("velocity", Vector3.ZERO)
	if typeof(pos_value) != TYPE_VECTOR3 or typeof(vel_value) != TYPE_VECTOR3:
		return {}
	var pos: Vector3 = pos_value
	var velocity: Vector3 = vel_value
	if not _is_valid_network_position(pos) or not _is_valid_network_velocity(velocity):
		return {}
	var yaw_value := float(raw.get("yaw", 0.0))
	var pitch_value := float(raw.get("pitch", 0.0))
	if not is_finite(yaw_value) or not is_finite(pitch_value):
		return {}
	# الفريق والاسم يخرجان من ملف الغرفة الموثوق على المضيف، وليس من
	# حقول يكرر العميل إرسالها مع كل تحديث حركة.
	var safe_team := str(profile["team"])
	if not GameState.get_active_teams().has(safe_team):
		safe_team = GameState.ALL_TEAMS[0]
	var safe_hp := clampi(int(raw.get("hp", 100)), 0, 250)
	# المضيف وحده يعتمد مقعد العميل. لا نثق في seated/vehicle_id/seat داخل
	# لقطة الحركة؛ وإلا يستطيع العميل إخفاء تصادمه أو ادعاء قيادة مركبة أخرى.
	var safe_seated := bool(raw.get("seated", false))
	var safe_vehicle_id := clampi(int(raw.get("vehicle_id", -1)), -1, 4096)
	var safe_seat := clampi(int(raw.get("seat", -1)), -1, 8)
	if multiplayer.is_server():
		var accepted_seat: Vector2i = _peer_vehicle_seats.get(peer_id, Vector2i(-1, -1))
		safe_vehicle_id = accepted_seat.x
		safe_seat = accepted_seat.y
		safe_seated = accepted_seat.x >= 0 and accepted_seat.y >= 0
	var safe_character_id := clampi(int(raw.get("character_id", -1)), -1, CharacterData.CHARACTERS.size() - 1)
	return {
		"pos": pos,
		"velocity": Vector3(clampf(velocity.x, -45.0, 45.0), clampf(velocity.y, -45.0, 45.0), clampf(velocity.z, -45.0, 45.0)),
		"yaw": wrapf(yaw_value, -PI * 4.0, PI * 4.0),
		"pitch": clampf(pitch_value, deg_to_rad(-80.0), deg_to_rad(80.0)),
		"hp": safe_hp,
		"armor": clampi(int(raw.get("armor", 0)), 0, 250),
		"team": safe_team,
		"name": str(profile["name"]).substr(0, 32),
		"crouching": bool(raw.get("crouching", false)),
		"sprinting": bool(raw.get("sprinting", false)),
		"grounded": bool(raw.get("grounded", true)),
		"firing": bool(raw.get("firing", false)),
		"reloading": bool(raw.get("reloading", false)),
		"weapon": clampi(int(raw.get("weapon", 0)), 0, WeaponData.WEAPONS.size() - 1),
		"character_id": safe_character_id,
		"dead": safe_hp <= 0 or bool(raw.get("dead", false)),
		"seated": safe_seated,
		"vehicle_id": safe_vehicle_id,
		"seat": safe_seat
	}

func _accept_player_snapshot(peer_id: int, raw: Dictionary) -> void:
	if peer_id <= 0 or peer_id == get_my_peer_id():
		return
	if multiplayer.is_server() and not connected_peers.has(peer_id):
		return
	var clean := _sanitize_player_snapshot(peer_id, raw)
	if clean.is_empty():
		return
	_peer_latest_snapshots[peer_id] = clean
	_record_peer_state(peer_id, clean["pos"], float(clean["yaw"]), int(clean["hp"]), str(clean["team"]), str(clean["name"]))
	peer_snapshot_received.emit(peer_id, clean.duplicate(true))

@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_player_snapshot(peer_id: int, snapshot: Dictionary) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or sender != peer_id:
		return
	_accept_player_snapshot(sender, snapshot)
	var clean: Dictionary = _peer_latest_snapshots.get(sender, {})
	if not clean.is_empty():
		rpc("_rpc_player_snapshot", sender, clean)

@rpc("authority", "unreliable_ordered")
func _rpc_player_snapshot(peer_id: int, snapshot: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or peer_id <= 0:
		return
	_accept_player_snapshot(peer_id, snapshot)

func get_peer_snapshot(peer_id: int) -> Dictionary:
	return _peer_latest_snapshots.get(peer_id, {}).duplicate(true)

func broadcast_authoritative_world_state(bots: Array, vehicles: Array, civilians: Array, match_state: Dictionary) -> void:
	if not GameState.is_multiplayer or _peer == null or not multiplayer.is_server():
		return
	# Keep packets bounded for low-memory Android devices and avoid unbounded RPC payloads.
	var safe_bots: Array = bots.slice(0, mini(bots.size(), 32))
	var safe_vehicles: Array = vehicles.slice(0, mini(vehicles.size(), 24))
	var safe_civilians: Array = civilians.slice(0, mini(civilians.size(), 16))
	rpc("_rpc_authoritative_world_state", safe_bots, safe_vehicles, safe_civilians, match_state)

@rpc("authority", "unreliable_ordered")
func _rpc_authoritative_world_state(bots: Array, vehicles: Array, civilians: Array, match_state: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not GameState.is_multiplayer:
		return
	authoritative_world_state_received.emit(bots, vehicles, civilians, match_state)

func request_bot_damage(bot_id: int, amount: int) -> void:
	if not GameState.is_multiplayer or not GameState.match_active or _peer == null or bot_id < 0 or amount <= 0:
		return
	if multiplayer.is_server():
		_queue_authority_hit({"kind": "bot_damage", "peer_id": 1, "bot_id": bot_id, "amount": clampi(amount, 1, 180)})
	else:
		rpc_id(1, "_rpc_submit_bot_damage", bot_id, clampi(amount, 1, 180))

func _damage_request_rate_allowed(peer_id: int) -> bool:
	var now := Time.get_ticks_msec()
	var last := int(_entity_damage_last_msec.get(peer_id, 0))
	if now - last < 35:
		return false
	_entity_damage_last_msec[peer_id] = now
	return true

func _max_expected_player_hit_damage(peer_id: int) -> int:
	var weapon_index := 0
	if peer_id == 1:
		var host_player := get_tree().get_first_node_in_group("players") as PlayerController
		if host_player == null:
			return 0
		if host_player.current_vehicle != null and host_player.current_seat == 0:
			return 220
		weapon_index = clampi(host_player.weapon_idx, 0, WeaponData.WEAPONS.size() - 1)
	else:
		if not _peer_latest_snapshots.has(peer_id):
			return 0
		var snapshot: Dictionary = _peer_latest_snapshots[peer_id]
		# الاصطدام بالمركبة قد يسبب ضرراً أكبر من طلقة سلاح؛ لا يُمنح هذا الهامش
		# إلا إذا طابق مقعد السائق الذي اعتمده المضيف مع معرّف المركبة المرسل.
		var accepted_seat: Vector2i = _peer_vehicle_seats.get(peer_id, Vector2i(-1, -1))
		if bool(snapshot.get("seated", false)) and int(snapshot.get("vehicle_id", -1)) == accepted_seat.x and accepted_seat.y == 0:
			return 220
		weapon_index = clampi(int(snapshot.get("weapon", 0)), 0, WeaponData.WEAPONS.size() - 1)
	var weapon: Dictionary = WeaponData.WEAPONS[weapon_index]
	# الضرر الأساسي يسمح بأقصى 5 ترقيات (+40%) وضربة رأس ×2، مع هامش
	# تقريبي صغير لاختلاف التقريب بين الهواتف؛ لا يقبل قيمة يختارها العميل بلا حد.
	return clampi(int(ceil(float(weapon.get("damage", 1)) * 2.85)), 1, 300)

func _peer_weapon_range(peer_id: int) -> float:
	var weapon_index := 0
	if peer_id == 1:
		var host_player := get_tree().get_first_node_in_group("players") as PlayerController
		if host_player == null:
			return 0.0
		weapon_index = clampi(host_player.weapon_idx, 0, WeaponData.WEAPONS.size() - 1)
	else:
		if not _peer_latest_snapshots.has(peer_id):
			return 0.0
		var snapshot: Dictionary = _peer_latest_snapshots[peer_id]
		weapon_index = clampi(int(snapshot.get("weapon", 0)), 0, WeaponData.WEAPONS.size() - 1)
	return maxf(1.0, float(WeaponData.WEAPONS[weapon_index].get("range", 1.0)))

func _is_peer_weapon_in_range(peer_id: int, target_position: Vector3, extra_margin: float = 12.0) -> bool:
	var attacker_position := _network_peer_position(peer_id)
	var weapon_range := _peer_weapon_range(peer_id)
	return attacker_position != Vector3.INF and _is_valid_network_position(target_position) and weapon_range > 0.0 and attacker_position.distance_to(target_position) <= weapon_range + extra_margin

func _peer_is_near_entity(peer_id: int, target: Vector3, max_distance: float) -> bool:
	if peer_id == 1:
		return true
	if not _peer_latest_snapshots.has(peer_id):
		return false
	var snap: Dictionary = _peer_latest_snapshots[peer_id]
	var pos: Vector3 = snap.get("pos", Vector3.INF)
	return pos != Vector3.INF and pos.distance_to(target) <= max_distance

func _find_net_entity(group_name: String, key: String, id: int) -> Node:
	for node in get_tree().get_nodes_in_group(group_name):
		if is_instance_valid(node) and int(node.get_meta(key, -1)) == id:
			return node
	return null

func _apply_bot_damage_from_peer(peer_id: int, bot_id: int, amount: int) -> void:
	var bot := _find_net_entity("bots", "net_id", bot_id) as BotAI
	if bot == null or bot.is_dead or not GameState.match_active:
		return
	var max_damage := _max_expected_player_hit_damage(peer_id)
	if max_damage <= 0 or amount <= 0 or amount > max_damage or not _is_peer_weapon_in_range(peer_id, bot.global_position):
		return
	var attacker_team := _network_peer_team(peer_id)
	if GameState.ALL_TEAMS.has(attacker_team) and attacker_team == bot.team:
		return
	if not _has_clear_network_shot(peer_id, bot.global_position):
		return
	var attacker: Node = null
	if peer_id != 1:
		for node in get_tree().get_nodes_in_group("remote_players"):
			if int(node.get("peer_id")) == peer_id:
				attacker = node
				break
	else:
		attacker = get_tree().get_first_node_in_group("players") as PlayerController
	bot.take_damage_check(clampi(amount, 1, 180), attacker)

@rpc("any_peer", "reliable")
func _rpc_submit_bot_damage(bot_id: int, amount: int) -> void:
	if not multiplayer.is_server() or not GameState.match_active or multiplayer.get_remote_sender_id() <= 1:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not connected_peers.has(sender) or not _damage_request_rate_allowed(sender):
		return
	var max_damage := _max_expected_player_hit_damage(sender)
	if max_damage <= 0 or amount <= 0 or amount > max_damage:
		return
	_queue_authority_hit({"kind": "bot_damage", "peer_id": sender, "bot_id": bot_id, "amount": amount})

func request_vehicle_damage(vehicle_id: int, amount: int) -> void:
	if not GameState.is_multiplayer or not GameState.match_active or _peer == null or vehicle_id < 0 or amount <= 0:
		return
	if multiplayer.is_server():
		var local_vehicle := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
		if local_vehicle:
			local_vehicle.apply_authoritative_damage(clampi(amount, 1, 180), null)
	else:
		rpc_id(1, "_rpc_submit_vehicle_damage", vehicle_id, clampi(amount, 1, 180))

@rpc("any_peer", "reliable")
func _rpc_submit_vehicle_damage(vehicle_id: int, amount: int) -> void:
	if not multiplayer.is_server() or not GameState.match_active or amount <= 0 or amount > 180:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not connected_peers.has(sender) or not _damage_request_rate_allowed(sender):
		return
	var vehicle := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
	if vehicle == null or vehicle.is_destroyed or not _peer_is_near_entity(sender, vehicle.global_position, 272.0):
		return
	vehicle.apply_authoritative_damage(clampi(amount, 1, 180), null)

func request_vehicle_repair(vehicle_id: int, hp_amount: int, fuel_amount: float) -> void:
	if not GameState.is_multiplayer or _peer == null or vehicle_id < 0:
		return
	var safe_hp := clampi(hp_amount, 1, 180)
	var safe_fuel := clampf(fuel_amount, 0.0, 100.0)
	if multiplayer.is_server():
		var vehicle := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
		if vehicle != null and not vehicle.is_destroyed:
			vehicle.repair_and_refuel(safe_hp, safe_fuel)
	else:
		rpc_id(1, "_rpc_submit_vehicle_repair", vehicle_id, safe_hp, safe_fuel)

@rpc("any_peer", "reliable")
func _rpc_submit_vehicle_repair(vehicle_id: int, hp_amount: int, fuel_amount: float) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not connected_peers.has(sender):
		return
	var vehicle := _find_net_entity("vehicles", "net_id", vehicle_id) as VehicleController
	if vehicle == null or vehicle.is_destroyed or not _peer_is_near_entity(sender, vehicle.global_position, 7.0):
		return
	var now := Time.get_ticks_msec()
	if now - int(_vehicle_repair_last_msec.get(sender, 0)) < 1200:
		return
	_vehicle_repair_last_msec[sender] = now
	vehicle.repair_and_refuel(clampi(hp_amount, 1, 180), clampf(fuel_amount, 0.0, 100.0))

func request_pickup(item_id: int) -> void:
	if not GameState.is_multiplayer or _peer == null or item_id < 0:
		return
	if multiplayer.is_server():
		return
	rpc_id(1, "_rpc_submit_pickup_request", item_id)

func broadcast_pickup_state(item_id: int, active: bool, kind: String, recipient_peer_id: int = -1, respawn_remaining: float = 0.0) -> void:
	if not GameState.is_multiplayer or _peer == null or not multiplayer.is_server():
		return
	rpc("_rpc_pickup_state", item_id, active, kind, recipient_peer_id, maxf(0.0, respawn_remaining))

@rpc("any_peer", "reliable")
func _rpc_submit_pickup_request(item_id: int) -> void:
	if not multiplayer.is_server() or not GameState.match_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not connected_peers.has(sender):
		return
	var item := _find_net_entity("pickups", "net_id", item_id) as PickupItem
	if item == null or not item.is_network_active():
		return
	if not _peer_is_near_entity(sender, item.global_position, 3.6):
		return
	item.authorize_network_pickup(sender)

@rpc("authority", "reliable")
func _rpc_pickup_state(item_id: int, active: bool, kind: String, recipient_peer_id: int, respawn_remaining: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or item_id < 0:
		return
	pickup_state_received.emit(item_id, active, kind, recipient_peer_id, clampf(respawn_remaining, 0.0, 120.0))

func request_bomb_interaction(team: String) -> void:
	if not GameState.is_multiplayer or _peer == null:
		return
	if multiplayer.is_server():
		if get_tree().current_scene and get_tree().current_scene.has_method("trigger_bomb_interact"):
			get_tree().current_scene.call("trigger_bomb_interact", team)
	else:
		rpc_id(1, "_rpc_submit_bomb_interaction", team)

@rpc("any_peer", "reliable")
func _rpc_submit_bomb_interaction(team: String) -> void:
	if not multiplayer.is_server() or not GameState.match_active or GameState.game_mode != GameState.GameMode.BOMB:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not connected_peers.has(sender) or not _peer_latest_snapshots.has(sender):
		return
	var snap: Dictionary = _peer_latest_snapshots[sender]
	var pos: Vector3 = snap.get("pos", Vector3.INF)
	if pos.distance_to(Vector3(0, 0.0, -24.0)) > 5.0:
		return
	var safe_team := str(snap.get("team", "blue"))
	if not GameState.get_active_teams().has(safe_team):
		return
	if get_tree().current_scene and get_tree().current_scene.has_method("trigger_bomb_interact"):
		get_tree().current_scene.call("trigger_bomb_interact", safe_team)

func request_network_grenade(origin: Vector3, initial_velocity: Vector3) -> void:
	if not GameState.is_multiplayer or not GameState.match_active or _peer == null:
		return
	if not _is_valid_network_position(origin) or not _is_valid_network_velocity(initial_velocity):
		return
	if multiplayer.is_server():
		var now := Time.get_ticks_msec()
		if now - int(_grenade_last_throw_msec.get(1, 0)) < 650:
			return
		_grenade_last_throw_msec[1] = now
		_authorize_grenade_throw(1, origin, initial_velocity)
	else:
		rpc_id(1, "_rpc_submit_grenade_throw", origin, initial_velocity)

@rpc("any_peer", "reliable")
func _rpc_submit_grenade_throw(origin: Vector3, initial_velocity: Vector3) -> void:
	if not multiplayer.is_server() or not GameState.match_active or not _is_valid_network_position(origin) or not _is_valid_network_velocity(initial_velocity):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not connected_peers.has(sender) or not _peer_is_near_entity(sender, origin, 5.5):
		return
	var now := Time.get_ticks_msec()
	if now - int(_grenade_last_throw_msec.get(sender, 0)) < 650:
		return
	_grenade_last_throw_msec[sender] = now
	_authorize_grenade_throw(sender, origin, initial_velocity)

func _authorize_grenade_throw(owner_peer: int, origin: Vector3, initial_velocity: Vector3) -> void:
	if not GameState.match_active or not _is_valid_network_position(origin) or not _is_valid_network_velocity(initial_velocity):
		return
	if owner_peer > 1 and not connected_peers.has(owner_peer):
		return
	var safe_velocity := Vector3(clampf(initial_velocity.x, -24.0, 24.0), clampf(initial_velocity.y, -6.0, 12.0), clampf(initial_velocity.z, -24.0, 24.0))
	var grenade_id := _next_grenade_network_id
	_next_grenade_network_id += 1
	grenade_spawn_received.emit(grenade_id, owner_peer, origin, safe_velocity)
	rpc("_rpc_grenade_spawn", grenade_id, owner_peer, origin, safe_velocity)

@rpc("authority", "reliable")
func _rpc_grenade_spawn(grenade_id: int, owner_peer: int, origin: Vector3, initial_velocity: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or grenade_id <= 0:
		return
	grenade_spawn_received.emit(grenade_id, owner_peer, origin, initial_velocity)

func request_network_smoke(origin: Vector3) -> void:
	if not GameState.is_multiplayer or not GameState.match_active or _peer == null or not _is_valid_network_position(origin):
		return
	if multiplayer.is_server():
		var now := Time.get_ticks_msec()
		if now - int(_smoke_last_throw_msec.get(1, 0)) < 1800:
			return
		_smoke_last_throw_msec[1] = now
		_authorize_smoke_throw(1, origin)
	else:
		rpc_id(1, "_rpc_submit_smoke_throw", origin)

@rpc("any_peer", "reliable")
func _rpc_submit_smoke_throw(origin: Vector3) -> void:
	if not multiplayer.is_server() or not GameState.match_active or not _is_valid_network_position(origin):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not connected_peers.has(sender) or not _peer_is_near_entity(sender, origin, 8.0):
		return
	var now := Time.get_ticks_msec()
	if now - int(_smoke_last_throw_msec.get(sender, 0)) < 1800:
		return
	_smoke_last_throw_msec[sender] = now
	_authorize_smoke_throw(sender, origin)

func _authorize_smoke_throw(owner_peer_id: int, origin: Vector3) -> void:
	if not GameState.match_active or not _is_valid_network_position(origin):
		return
	if owner_peer_id > 1 and not connected_peers.has(owner_peer_id):
		return
	smoke_spawn_received.emit(owner_peer_id, origin)
	rpc("_rpc_smoke_spawn", owner_peer_id, origin)

@rpc("authority", "reliable")
func _rpc_smoke_spawn(owner_peer_id: int, origin: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or owner_peer_id <= 0:
		return
	smoke_spawn_received.emit(owner_peer_id, origin)

func broadcast_grenade_state(grenade_id: int, position: Vector3, velocity: Vector3) -> void:
	if not multiplayer.is_server() or _peer == null or grenade_id <= 0:
		return
	rpc("_rpc_grenade_state", grenade_id, position, velocity)

@rpc("authority", "unreliable_ordered")
func _rpc_grenade_state(grenade_id: int, position: Vector3, velocity: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or grenade_id <= 0:
		return
	for node in get_tree().get_nodes_in_group("lan_grenades"):
		if int(node.get("grenade_id")) == grenade_id and node.has_method("apply_network_state"):
			node.call("apply_network_state", position, velocity)
			return

func broadcast_grenade_explosion(grenade_id: int, position: Vector3) -> void:
	if not multiplayer.is_server() or _peer == null or grenade_id <= 0:
		return
	grenade_explosion_received.emit(grenade_id, position)
	rpc("_rpc_grenade_explosion", grenade_id, position)

@rpc("authority", "reliable")
func _rpc_grenade_explosion(grenade_id: int, position: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or grenade_id <= 0:
		return
	grenade_explosion_received.emit(grenade_id, position)

