extends Node

signal room_list_updated(rooms: Array)
signal connection_status(message: String, ok: bool)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)

const GAME_PORT := 45455
const DISCOVERY_PORT := 45454
const MAX_PLAYERS := 8
const MAGIC := "IRONSQUAD_LAN_V1"

var _peer: ENetMultiplayerPeer = null
var _udp_server: PacketPeerUDP = null
var _udp_client: PacketPeerUDP = null
var _broadcast_timer: float = 0.0
var is_hosting: bool = false
var is_scanning: bool = false
var discovered_rooms: Dictionary = {} # ip -> {name, mode, ip, time}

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
			var payload := "%s|%s|%d" % [MAGIC, GameState.player_name, GameState.game_mode]
			_udp_server.set_dest_address("255.255.255.255", DISCOVERY_PORT)
			_udp_server.put_packet(payload.to_utf8_buffer())
	if is_scanning and _udp_client != null:
		while _udp_client.get_available_packet_count() > 0:
			var pkt := _udp_client.get_packet()
			var sender_ip := _udp_client.get_packet_ip()
			var msg := pkt.get_string_from_utf8()
			var parts := msg.split("|")
			if parts.size() >= 3 and parts[0] == MAGIC:
				discovered_rooms[sender_ip] = {
					"ip": sender_ip,
					"name": parts[1],
					"mode": int(parts[2]),
					"time": Time.get_ticks_msec()
				}
				_emit_clean_rooms()

func _emit_clean_rooms() -> void:
	var now := Time.get_ticks_msec()
	var list: Array = []
	for ip in discovered_rooms.keys():
		var info: Dictionary = discovered_rooms[ip]
		if now - int(info["time"]) < 6000:
			list.append(info)
	room_list_updated.emit(list)

func host_room() -> bool:
	leave_room()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(GAME_PORT, MAX_PLAYERS)
	if err != OK:
		connection_status.emit("تعذر إنشاء الغرفة المحلية", false)
		return false
	multiplayer.multiplayer_peer = _peer
	is_hosting = true
	GameState.is_multiplayer = true
	_udp_server = PacketPeerUDP.new()
	_udp_server.set_broadcast_enabled(true)
	connection_status.emit("تم إنشاء الغرفة على الشبكة المحلية (المنفذ %d)" % GAME_PORT, true)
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
	GameState.is_multiplayer = true
	connection_status.emit("جاري الاتصال بالغرفة %s..." % ip, true)
	return true

func leave_room() -> void:
	is_hosting = false
	GameState.is_multiplayer = false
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

func _on_peer_connected(id: int) -> void:
	peer_joined.emit(id)

func _on_peer_disconnected(id: int) -> void:
	peer_left.emit(id)

func _on_connected_to_server() -> void:
	connection_status.emit("تم الاتصال بنجاح!", true)
	get_tree().change_scene_to_file("res://scenes/game_world.tscn")

func _on_connection_failed() -> void:
	connection_status.emit("فشل الاتصال — تأكد أنكم على نفس الواي فاي أو نقطة الاتصال", false)
	leave_room()

func _on_server_disconnected() -> void:
	leave_room()
	if get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/main_menu.tscn":
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
