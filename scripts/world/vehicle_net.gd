class_name VehicleNet
extends Node
## مزامنة المركبات في اللعب المحلي: من يجلس أين، وحركة السيارة من جهاز السائق، وتبديل السائق بموافقته.

var player: PlayerController
var remotes: Dictionary = {} # peer_id -> RemotePlayer (نفس قاموس المشهد)
var _seats: Dictionary = {} # peer_id -> Vector2i(رقم المركبة، المقعد)
var _sent: Vector2i = Vector2i(-1, -1)
var _seat_timer: float = 0.0
var _drive_timer: float = 0.0
var _prompt: CanvasLayer = null

func _ready() -> void:
	add_to_group("vehicle_net")
	NetworkManager.seat_received.connect(_on_seat)
	NetworkManager.seat_swap_received.connect(_on_seat_swap)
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
	var mine: Vector2i = _my_seat()
	_seat_timer -= delta
	var seat_changed := mine != _sent
	if seat_changed or _seat_timer <= 0.0:
		# نبض المقعد يرسل فقط لمن يجلس داخل مركبة؛ أما الركوب والنزول
		# فيرسلان فوراً عند التغيير، ولا نبث حالة (-1,-1) دورياً لكل اللاعبين.
		_seat_timer = 2.0
		if seat_changed or mine.x >= 0:
			_sent = mine
			NetworkManager.send_seat(mine.x, mine.y)
		for peer in _seats.keys():
			_apply_remote(peer)
	_drive_timer -= delta
	if mine.y == 0 and _drive_timer <= 0.0:
		_drive_timer = 0.08
		var car: VehicleController = player.current_vehicle
		if car != null and is_instance_valid(car):
			NetworkManager.send_drive(mine.x, car.global_position, car.rotation.y, car.current_speed)

func _on_seat(peer: int, vehicle_id: int, seat: int) -> void:
	# المضيف هو المرجع النهائي. نطبق تأكيده حتى على اللاعب المحلي، وبذلك
	# يعود العميل إلى مقعده السابق إذا رفض المضيف طلبه بسبب ازدحام أو سباق.
	if peer == NetworkManager.get_my_peer_id():
		if player == null or not is_instance_valid(player):
			return
		if vehicle_id < 0 or seat < 0:
			if player.current_vehicle != null and is_instance_valid(player.current_vehicle):
				var local_car: VehicleController = player.current_vehicle
				var exit_position := local_car.exit_seat(player)
				player.force_eject_from_vehicle(exit_position)
				player.current_vehicle = null
				player.current_seat = -1
				player.vehicle_reverse_mode = false
			_sent = Vector2i(-1, -1)
		else:
			var confirmed_car := _vehicle(vehicle_id)
			if confirmed_car == null or seat >= confirmed_car.seats.size():
				if player.current_vehicle != null:
					var old_car: VehicleController = player.current_vehicle
					var exit_position := old_car.exit_seat(player)
					player.force_eject_from_vehicle(exit_position)
					player.current_vehicle = null
					player.current_seat = -1
				return
			for node in get_tree().get_nodes_in_group("vehicles"):
				var other_car := node as VehicleController
				if other_car == null:
					continue
				for seat_index in range(other_car.seats.size()):
					if other_car.seats[seat_index] == player and (other_car != confirmed_car or seat_index != seat):
						other_car.seats[seat_index] = null
			confirmed_car.seats[seat] = player
			player.current_vehicle = confirmed_car
			player.current_seat = seat
			player.vehicle_reverse_mode = false if seat != 0 else player.vehicle_reverse_mode
			_sent = Vector2i(vehicle_id, seat)
			# بعد اعتماد مقعد اللاعب المحلي، أعد تطبيق المقاعد البعيدة التي
			# ربما انتظرت تحرير مقعد كان مشغولاً لحظة وصول التأكيد.
			for remote_peer in _seats.keys():
				_apply_remote(int(remote_peer))
		return
	_seats[peer] = Vector2i(vehicle_id, seat)
	_apply_remote(peer)

func _on_seat_swap(vehicle_id: int, new_driver: int, old_driver: int, old_driver_seat: int) -> void:
	var car := _vehicle(vehicle_id)
	if car == null or old_driver_seat <= 0 or old_driver_seat >= car.seats.size():
		return
	var my_id := NetworkManager.get_my_peer_id()
	# تحديث جدول المقاعد البعيدة أولاً
	if new_driver != my_id:
		_seats[new_driver] = Vector2i(vehicle_id, 0)
	else:
		_seats.erase(new_driver)
	if old_driver != my_id:
		_seats[old_driver] = Vector2i(vehicle_id, old_driver_seat)
	else:
		_seats.erase(old_driver)
	# تفريغ المقعدين داخل كل المركبات قبل تعيينهما ذرياً (يمنع القفز إلى مقعد ثالث)
	for node in get_tree().get_nodes_in_group("vehicles"):
		var c := node as VehicleController
		if c == null:
			continue
		for i in range(c.seats.size()):
			var occ = c.seats[i]
			if occ == null or not is_instance_valid(occ):
				c.seats[i] = null
			elif occ == player and (my_id == new_driver or my_id == old_driver):
				c.seats[i] = null
			elif occ is RemotePlayer and ((occ as RemotePlayer).peer_id == new_driver or (occ as RemotePlayer).peer_id == old_driver):
				c.seats[i] = null
	var new_driver_node: Node = player if new_driver == my_id else remotes.get(new_driver)
	var old_driver_node: Node = player if old_driver == my_id else remotes.get(old_driver)
	if new_driver_node != null and is_instance_valid(new_driver_node):
		car.seats[0] = new_driver_node
		if new_driver_node is RemotePlayer:
			(new_driver_node as RemotePlayer).set_seated(true)
		elif new_driver_node == player:
			player.current_vehicle = car
			player.current_seat = 0
			_sent = Vector2i(vehicle_id, 0)
	if old_driver_node != null and is_instance_valid(old_driver_node):
		car.seats[old_driver_seat] = old_driver_node
		if old_driver_node is RemotePlayer:
			(old_driver_node as RemotePlayer).set_seated(true)
		elif old_driver_node == player:
			player.current_vehicle = car
			player.current_seat = old_driver_seat
			player.vehicle_reverse_mode = false
			_sent = Vector2i(vehicle_id, old_driver_seat)
	car.net_position = Vector3.INF
	car.net_speed = 0.0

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
		if NetworkManager.get_my_peer_id() < peer:
			return
		player.move_to_free_seat()
		if car.seats[info.y] == player:
			return
	_clear_from_all(rp)
	car.seats[info.y] = rp
	rp.set_seated(true)

func apply_late_join_seats(seat_states: Array) -> bool:
	# استعد المقاعد على مرحلتين: الركاب البعيدون أولاً ثم اللاعب المحلي،
	# حتى لا يطرد ترتيب عناصر Dictionary لاعباً صحيحاً من مقعد مؤكد.
	_seats.clear()
	for raw in seat_states:
		if not (raw is Dictionary):
			continue
		var peer_id := int(raw.get("peer_id", -1))
		var vehicle_id := int(raw.get("vehicle_id", -1))
		var seat := int(raw.get("seat", -1))
		if peer_id <= 1 or peer_id == NetworkManager.get_my_peer_id():
			continue
		_seats[peer_id] = Vector2i(vehicle_id, seat)
	for peer_value in _seats.keys():
		_apply_remote(int(peer_value))
	var local_seat := Vector2i(-1, -1)
	for raw in seat_states:
		if not (raw is Dictionary):
			continue
		if int(raw.get("peer_id", -1)) == NetworkManager.get_my_peer_id():
			local_seat = Vector2i(int(raw.get("vehicle_id", -1)), int(raw.get("seat", -1)))
			break
	if player == null:
		return false
	if local_seat.x >= 0 and local_seat.y >= 0:
		var local_car := _vehicle(local_seat.x)
		if local_car == null or local_seat.y >= local_car.seats.size():
			return false
		for remote_peer in _seats.keys():
			var seat_info: Vector2i = _seats[remote_peer]
			if seat_info == local_seat:
				return false
		if not player.force_enter_vehicle(local_car, local_seat.y):
			return false
		local_car.seats[local_seat.y] = player
	else:
		player.current_vehicle = null
		player.current_seat = -1
	return true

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
	if player == null or player.current_vehicle == null or player.current_seat != 0 or _prompt != null or not remotes.has(peer):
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
	var requester_seat := car.seats.find(remotes.get(peer)) if car != null and remotes.has(peer) else -1
	var ok: bool = accepted and car != null and player.current_seat == 0 and requester_seat > 0
	# لا نبدّل المقاعد محلياً. يرسل القرار إلى المضيف، وهو يبدّل المقعدين
	# ويرسل تأكيداً واحداً متناسقاً لكل الأجهزة.
	NetworkManager.send_swap_answer(peer, ok)
	if ok:
		GameState.show_toast("تم إرسال موافقتك، يجري نقل القيادة")

func _on_swap_answered(peer: int, accepted: bool) -> void:
	if not accepted:
		GameState.show_toast("رُفض طلب القيادة أو تعذّر تنفيذه")
		return
	if peer == NetworkManager.get_my_peer_id():
		GameState.show_toast("أصبحت السائق بعد موافقة السائق السابق")
	else:
		GameState.show_toast("تمت الموافقة على نقل القيادة")
