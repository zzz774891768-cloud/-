class_name PlayerInput
extends Node
## تحكم اللوحة والفأرة ويد التحكم. اللمس يبقى في hud.gd.

const PAD_LOOK_SPEED := 560.0
const MOUSE_SCALE := 0.55

var player: PlayerController
var _moving := false
var _firing := false
var _aim_pad := false
var controls_enabled: bool = true

func _ready() -> void:
	player = get_parent() as PlayerController
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_viewport().gui_focus_changed.connect(_on_focus_changed)

func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not enabled:
		_moving = false
		_firing = false
		_aim_pad = false
		if player != null and is_instance_valid(player):
			player.move_input = Vector2.ZERO
			player.vehicle_throttle = 0.0
			player.vehicle_steer = 0.0
			player.set_firing(false)
			if player.is_ads:
				player.toggle_ads()
	set_process(enabled)
	set_physics_process(enabled)
	set_process_unhandled_input(enabled)

# حتى لا تضغط مسافةُ القفز زراً بقي محدداً في الواجهة
func _on_focus_changed(c: Control) -> void:
	if c is BaseButton:
		c.release_focus.call_deferred()

func _physics_process(_delta: float) -> void:
	if player.is_dead or get_tree().paused:
		return
	var v := Input.get_vector("is_left", "is_right", "is_forward", "is_back")
	if v != Vector2.ZERO:
		_moving = true
		player.move_input = v
		player.vehicle_throttle = -v.y
		player.vehicle_steer = v.x
	elif _moving:
		_moving = false
		player.move_input = Vector2.ZERO
		player.vehicle_throttle = 0.0
		player.vehicle_steer = 0.0

	var fire := Input.is_action_pressed("is_fire_pad")
	if fire != _firing:
		_firing = fire
		player.set_firing(fire)
	var aim := Input.is_action_pressed("is_aim_pad")
	if aim != _aim_pad:
		_aim_pad = aim
		_set_aim(aim)

func _process(delta: float) -> void:
	if get_tree().paused:
		_release_mouse()
		return
	var pad := Input.get_connected_joypads()
	if not pad.is_empty():
		var s := Vector2(Input.get_joy_axis(pad[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad[0], JOY_AXIS_RIGHT_Y))
		if s.length() > 0.18:
			var d := s * s.length() * PAD_LOOK_SPEED * delta
			player.look_delta(d.x, d.y)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _menu_open():
		_release_mouse()

func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		if event.is_action_pressed("is_pause") and get_tree().get_first_node_in_group("map_open") == null:
			_call_hud("_on_pause_pressed")
		return
	if event is InputEventMouse:
		_handle_mouse(event)
		return
	if event.is_echo() or not event.is_pressed():
		return
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE:
		_release_mouse()
		return
	if player.is_dead:
		return
	if event.is_action("is_jump"): player.jump()
	elif event.is_action("is_crouch"): player.toggle_crouch()
	elif event.is_action("is_sprint"): player.toggle_sprint()
	elif event.is_action("is_reload"): player.start_reload()
	elif event.is_action("is_interact"): player.interact()
	elif event.is_action("is_next_weapon"): player.next_weapon()
	elif event.is_action("is_grenade"): player.throw_grenade()
	elif event.is_action("is_smoke"): player.throw_smoke_grenade()
	elif event.is_action("is_bandage"): player.use_bandage()
	elif event.is_action("is_medkit"): player.use_medkit()
	elif event.is_action("is_water"): player.use_water_bottle()
	elif event.is_action("is_ration"): player.use_ration()
	elif event.is_action("is_lean_left"): player.toggle_lean_left()
	elif event.is_action("is_lean_right"): player.toggle_lean_right()
	elif event.is_action("is_seat"): player.switch_vehicle_seat()
	elif event.is_action("is_horn"): player.honk_vehicle()
	elif event.is_action("is_reverse"): player.toggle_vehicle_reverse()
	elif event.is_action("is_develop"):
		var dev := get_tree().get_first_node_in_group("development_panel")
		if dev:
			_release_mouse()
			dev.toggle()
	elif event.is_action("is_map"):
		var map := get_tree().get_first_node_in_group("map_screen") as MapScreen
		if map:
			_release_mouse()
			map.open()
	elif event.is_action("is_shop"): _call_hud("_on_shop_toggle")
	elif event.is_action("is_pause"):
		_release_mouse()
		_call_hud("_on_pause_pressed")
	else:
		for i in range(5):
			if event.is_action("is_weapon_%d" % (i + 1)):
				player.equip_weapon(i)

func _handle_mouse(event: InputEvent) -> void:
	# أحداث الفأرة المحاكاة من اللمس تُتجاهل حتى لا يطلق الهاتف النار مع كل لمسة
	if event.device == InputEvent.DEVICE_ID_EMULATION or OS.has_feature("mobile"):
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion:
		if captured:
			player.look_delta(event.relative.x * MOUSE_SCALE, event.relative.y * MOUSE_SCALE)
	elif event is InputEventMouseButton:
		if not captured:
			if event.pressed and not _menu_open():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT: player.set_firing(event.pressed)
			MOUSE_BUTTON_RIGHT: _set_aim(event.pressed)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed: player.next_weapon()

func _set_aim(on: bool) -> void:
	if player.is_ads != on:
		player.toggle_ads()

func _release_mouse() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		player.set_firing(false)

func _hud() -> Node:
	for n in player.get_parent().get_children():
		if n.has_method("bind_player"):
			return n
	return null

func _call_hud(method: String) -> void:
	var h := _hud()
	if h and h.has_method(method):
		h.call(method)

func _menu_open() -> bool:
	var dev := get_tree().get_first_node_in_group("development_panel")
	if dev and dev.is_open():
		return true
	var h := _hud()
	if h == null:
		return false
	for prop in ["_pause_panel", "_end_panel", "_weapon_wheel", "_shop_panel"]:
		var p = h.get(prop)
		if p is CanvasItem and p.visible:
			return true
	return false

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
