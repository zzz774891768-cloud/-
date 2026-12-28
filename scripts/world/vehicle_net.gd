class_name VehicleNet
extends Node
## مزامنة المركبات في اللعب المحلي: من يجلس أين، وحركة السيارة من جهاز السائق، وتبديل السائق بموافقته.

var player: PlayerController
var remotes: Dictionary = {} # peer_id -> RemotePlayer (نفس قاموس المشهد)
var _seats: Dictionary = {} # peer_id -> Vector2i(رقم المركبة، المقعد)
var _sent: Vector2i = Vector2i(-1, -1)
var _seat_timer: float = 0.0
var _drive_timer: float = 0.0
var _swap_guard: float = 0.0
var _prompt: CanvasLayer = null

func _ready() -> void:
	add_to_group("vehicle_net")
	NetworkManager.seat_received.connect(_on_seat)
	NetworkManager.drive_received.connect(_on_drive)
	NetworkManager.swap_requested.connect(_on_swap_requested)
	NetworkManager.swap_answered.connect(_on_swap_answered)
	NetworkManager.peer_left.connect(_on_peer_left)
	# رقم الشبكة يحدده منشئ المركبة من قائمة التوليد المشتركة بين الأجهزة.
	# لا نعيد ترقيم المركبات وفق ترتيب المجموعة لأن ترتيبها قد يختلف بين الأجهزة.
	var seen_ids: Dictionary = {}
	for node in get_tree().get_nodes_in_group("vehicles"):
		if not node.has_meta("net_id"):
			push_error("VehicleNet: مركبة بلا net_id ثابت: %s" % node.name)
			continue
		var stable_id: int = int(node.get_meta("net_id"))
		if seen_ids.has(stable_id):
			push_error("VehicleNet: net_id مكرر للمركبات %s و %s" % [str(seen_ids[stable_id]), str(node.name)])
		else:
			seen_ids[stable_id] = node.name

func _vehicle(id: int) -> VehicleController:
	for node in get_tree().get_nodes_in_group("vehicles"):
		if int(node.get_meta("net_id", -1)) == id:
			return node as VehicleController
	return null

func _my_seat() -> Vector2i:
	var car: VehicleController = player.current_vehicle
	if car == null:
		return Vector2i(-1, -1)
	return Vector2i(int(car.get_meta("net_id", -1)), player.current_seat)

func _process(delta: float) -> void:
	_swap_guard = maxf(0.0, _swap_guard - delta)
	var mine: Vector2i = _my_seat()
	_seat_timer -= delta
	if mine != _sent or _seat_timer <= 0.0:
		_sent = mine
		_seat_timer = 0.7
		if mine.x >= 0 or mine.y < 0:
			NetworkManager.send_seat(mine.x, mine.y)
		for peer in _seats.keys():
			_apply_remote(peer)
	_drive_timer -= delta
	if mine.y == 0 and _drive_timer <= 0.0:
		_drive_timer = 0.05
		var car: VehicleController = player.current_vehicle
		NetworkManager.send_drive(mine.x, car.global_position, car.rotation.y, car.current_speed)

func _on_seat(peer: int, vehicle_id: int, seat: int) -> void:
	# تحديث مقعد اللاعب المحلي الصادر من المضيف مهم خصوصاً عند تدمير المركبة أو إخلائها.
	# لا نعيد تطبيق تأكيدات المقاعد الإيجابية لأن الإدخال المحلي سبق أن حجز المقعد على هذا الجهاز.
	if peer == NetworkManager.get_my_peer_id():
		if vehicle_id < 0 or seat < 0:
			if player != null and is_instance_valid(player) and player.current_vehicle != null:
				var local_car: VehicleController = player.current_vehicle
				var exit_position := local_car.exit_seat(player) if is_instance_valid(local_car) else player.global_position
				player.force_eject_from_vehicle(exit_position)
				player.current_vehicle = null
				player.current_seat = -1
				player.vehicle_reverse_mode = false
			_sent = Vector2i(-1, -1)
		return
	_seats[peer] = Vector2i(vehicle_id, seat)
	_apply_remote(peer)

func _clear_from_all(rp: RemotePlayer) -> void:
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as VehicleController
		if car == null:
			continue
		for seat_index in range(car.seats.size()):
			if car.seats[seat_index] == rp:
				car.seats[seat_index] = null
				if seat_index == 0:
					# عند خروج السائق، ألغِ هدف المزامنة ودع المركبة تتباطأ بلا سائق.
					car.net_position = Vector3.INF
					car.net_speed = 0.0
	if is_instance_valid(rp):
		rp.set_seated(false)

func release_peer(peer: int) -> void:
	# يُستدعى قبل حذف RemotePlayer من قاموس المشهد وعقدته.
	if remotes.has(peer) and is_instance_valid(remotes[peer]):
		_clear_from_all(remotes[peer])
	_seats.erase(peer)

func _apply_remote(peer: int) -> void:
	if not remotes.has(peer) or not is_instance_valid(remotes[peer]):
		return
	var rp: RemotePlayer = remotes[peer]
	var info: Vector2i = _seats[peer]
	var car: VehicleController = _vehicle(info.x) if info.x >= 0 else null
	if car == null or info.y < 0 or info.y >= car.seats.size():
		_clear_from_all(rp)
		rp.set_seated(false)
		return
	if car.seats[info.y] == player:
		# اختار الاثنان المقعد نفسه: يبقى صاحب الرقم الأصغر
		if _swap_guard > 0.0 or NetworkManager.get_my_peer_id() < peer:
			return
		player.move_to_free_seat()
		if car.seats[info.y] == player:
			return
	_clear_from_all(rp)
	car.seats[info.y] = rp
	rp.set_seated(true)

func _on_drive(peer: int, vehicle_id: int, pos: Vector3, yaw: float, speed: float) -> void:
	var car: VehicleController = _vehicle(vehicle_id)
	if car != null and remotes.has(peer) and car.seats.size() > 0 and car.seats[0] == remotes[peer]:
		car.net_position = pos
		car.net_yaw = yaw
		car.net_speed = speed

func _on_peer_left(peer: int) -> void:
	release_peer(peer)

# الراكب يطلب القيادة من السائق
func request_swap() -> bool:
	var car: VehicleController = player.current_vehicle
	if car == null or player.current_seat <= 0 or not (car.get_driver() is RemotePlayer):
		return false
	var driver: RemotePlayer = car.get_driver() as RemotePlayer
	NetworkManager.send_swap_request(driver.peer_id)
	GameState.show_toast("طلبت القيادة… بانتظار موافقة السائق")
	return true

func _on_swap_requested(peer: int) -> void:
	if player.current_vehicle == null or player.current_seat != 0 or _prompt != null or not remotes.has(peer):
		NetworkManager.send_swap_answer(peer, false)
		return
	var rp: RemotePlayer = remotes[peer]
	_prompt = CanvasLayer.new()
	_prompt.layer = 15
	add_child(_prompt)
	var box := HBoxContainer.new()
	box.anchor_left = 0.25
	box.anchor_right = 0.75
	box.offset_top = 130.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt.add_child(box)
	box.add_child(UITheme.make_label("%s يريد القيادة" % rp.display_name, 20, UITheme.GOLD))
	_answer_button(box, "موافق", UITheme.EMERALD, peer, true)
	_answer_button(box, "رفض", UITheme.CRIMSON, peer, false)
	get_tree().create_timer(8.0).timeout.connect(_close_prompt.bind(_prompt, peer))

func _answer_button(parent: Node, text: String, color: Color, peer: int, accepted: bool) -> void:
	var button := TapButton.new()
	button.text = text
	button.custom_minimum_size = Vector2(130, 60)
	UITheme.style_button(button, color)
	button.pressed.connect(_answer.bind(peer, accepted))
	parent.add_child(button)

# انتهت المهلة دون رد: يُعد رفضاً
func _close_prompt(which, peer: int) -> void:
	if is_instance_valid(which) and which == _prompt:
		_answer(peer, false)

func _answer(peer: int, accepted: bool) -> void:
	if _prompt != null:
		_prompt.queue_free()
		_prompt = null
	var car: VehicleController = player.current_vehicle
	var ok: bool = accepted and car != null and player.current_seat == 0 and remotes.has(peer) and car.seats.find(remotes[peer]) > 0
	if ok:
		var other: int = car.seats.find(remotes[peer])
		car.seats[0] = remotes[peer]
		car.seats[other] = player
		player.current_seat = other
		player.vehicle_reverse_mode = false
		car.net_position = car.global_position
		car.net_yaw = car.rotation.y
		car.net_speed = car.current_speed
		_seats[peer] = Vector2i(int(car.get_meta("net_id", -1)), 0)
		_swap_guard = 1.5
	NetworkManager.send_swap_answer(peer, ok)

func _on_swap_answered(peer: int, accepted: bool) -> void:
	if not accepted:
		GameState.show_toast("رفض السائق الطلب")
		return
	var car: VehicleController = player.current_vehicle
	if car == null or player.current_seat <= 0 or not remotes.has(peer):
		return
	var mine: int = player.current_seat
	car.seats[mine] = remotes[peer]
	car.seats[0] = player
	player.current_seat = 0
	_seats[peer] = Vector2i(int(car.get_meta("net_id", -1)), mine)
	_swap_guard = 1.5
	GameState.show_toast("أنت السائق الآن")
