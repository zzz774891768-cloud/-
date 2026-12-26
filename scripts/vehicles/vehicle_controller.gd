class_name VehicleController
extends CharacterBody3D

@export var vehicle_id: String = "pickup"
@export var display_name_ar: String = "بيك أب شاص"
@export var model_path: String = "res://assets/models/vehicles/pickup_truck.glb"
@export var model_scale: float = 1.15
@export var max_speed: float = 20.0
@export var accel: float = 14.0
@export var turn_speed: float = 2.1
@export var seat_offsets: Array[Vector3] = [
	Vector3(-0.48, 1.05, 0.2),
	Vector3(0.48, 1.05, 0.2),
	Vector3(-0.48, 1.15, -1.15),
	Vector3(0.48, 1.15, -1.15)
]
@export var max_hp: int = 240

var hp: int = 240
var current_speed: float = 0.0
var gravity: float = 22.0
var seats: Array = [] # Each entry: null or Node (player/bot)
var spawn_transform: Transform3D
var engine_player: AudioStreamPlayer3D = null
var damaged_smoke: MeshInstance3D = null
var is_destroyed: bool = false
var _respawn_timer: float = 0.0
var _mesh_root: Node3D = null

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	hp = max_hp
	spawn_transform = global_transform
	seats.resize(seat_offsets.size())
	for i in range(seats.size()):
		seats[i] = null
	_build_visual_and_collision()
	_setup_audio()

func _build_visual_and_collision() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if vehicle_id == "motorcycle":
		box.size = Vector3(0.95, 1.25, 2.2)
		col.position = Vector3(0, 0.65, 0)
	elif vehicle_id == "buggy":
		box.size = Vector3(1.8, 1.3, 3.0)
		col.position = Vector3(0, 0.7, 0)
	else:
		box.size = Vector3(2.15, 1.65, 4.4)
		col.position = Vector3(0, 0.85, 0)
	col.shape = box
	add_child(col)

	_mesh_root = Node3D.new()
	add_child(_mesh_root)
	if ResourceLoader.exists(model_path):
		var scene: PackedScene = load(model_path)
		if scene:
			var inst := scene.instantiate()
			inst.scale = Vector3.ONE * model_scale
			_mesh_root.add_child(inst)
	else:
		var fallback := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = box.size
		fallback.mesh = fm
		fallback.position = col.position
		_mesh_root.add_child(fallback)

	# Simple damage smoke sphere indicator
	damaged_smoke = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.45
	sm.height = 0.9
	damaged_smoke.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.25, 0.25, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	damaged_smoke.material_override = mat
	damaged_smoke.position = Vector3(0, 1.7, 1.3)
	damaged_smoke.visible = false
	add_child(damaged_smoke)

func _setup_audio() -> void:
	var stream := AudioManager.get_stream("engine_loop")
	if stream == null:
		return
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	engine_player = AudioStreamPlayer3D.new()
	engine_player.stream = stream
	engine_player.volume_db = -10.0
	engine_player.max_distance = 45.0
	add_child(engine_player)

func _physics_process(delta: float) -> void:
	if is_destroyed:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn_vehicle()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.2

	var driver = seats[0] if seats.size() > 0 else null
	var throttle := 0.0
	var steer := 0.0
	if driver != null and driver.has_method("get_vehicle_input"):
		var inp: Vector2 = driver.get_vehicle_input()
		throttle = inp.y
		steer = inp.x
		if engine_player and GameState.sfx_enabled and not engine_player.playing:
			engine_player.play()
		if engine_player:
			var ratio: float = clamp(abs(current_speed) / max_speed, 0.0, 1.0)
			engine_player.pitch_scale = lerpf(0.75, 1.85, ratio)
	else:
		if engine_player and engine_player.playing:
			engine_player.stop()

	if abs(throttle) > 0.05:
		current_speed = move_toward(current_speed, throttle * max_speed, accel * delta)
	else:
		current_speed = move_toward(current_speed, 0.0, 10.5 * delta)

	if abs(current_speed) > 0.45 and abs(steer) > 0.05:
		var dir_sign: float = 1.0 if current_speed >= 0.0 else -1.0
		rotate_y(-steer * turn_speed * dir_sign * delta)

	var fwd := transform.basis.z.normalized()
	velocity.x = fwd.x * current_speed
	velocity.z = fwd.z * current_speed
	move_and_slide()

	# Slight smoke pulse when damaged
	if damaged_smoke and damaged_smoke.visible:
		var t: float = float(Time.get_ticks_msec()) * 0.008
		damaged_smoke.position.y = 1.65 + sin(t) * 0.18

	# Sync occupants to seat positions
	for i in range(seats.size()):
		var occ = seats[i]
		if occ != null and is_instance_valid(occ):
			occ.global_position = to_global(seat_offsets[i])

func get_first_free_seat() -> int:
	for i in range(seats.size()):
		if seats[i] == null:
			return i
	return -1

func try_enter(actor: Node) -> int:
	if is_destroyed:
		return -1
	var idx := get_first_free_seat()
	if idx == -1:
		return -1
	seats[idx] = actor
	return idx

func exit_seat(actor: Node) -> Vector3:
	var seat_idx := seats.find(actor)
	if seat_idx != -1:
		seats[seat_idx] = null
	var side := -2.3 if (seat_idx % 2 == 0) else 2.3
	return to_global(Vector3(side, 0.35, 0.0))

func switch_seat(actor: Node) -> int:
	var cur := seats.find(actor)
	if cur == -1:
		return -1
	for offset in range(1, seats.size()):
		var nxt := (cur + offset) % seats.size()
		if seats[nxt] == null:
			seats[cur] = null
			seats[nxt] = actor
			return nxt
	return cur

func honk() -> void:
	AudioManager.play_3d("horn", global_position, 2.0)

func take_damage(amount: int, attacker: Node = null) -> void:
	if is_destroyed:
		return
	hp -= amount
	if hp <= int(max_hp * 0.45) and damaged_smoke:
		damaged_smoke.visible = true
	if hp <= 0:
		_explode(attacker)

func _explode(attacker: Node = null) -> void:
	is_destroyed = true
	_respawn_timer = 18.0
	AudioManager.play_3d("explosion", global_position, 6.0)
	if engine_player:
		engine_player.stop()
	if _mesh_root:
		_mesh_root.visible = false
	if damaged_smoke:
		damaged_smoke.visible = false
	# Eject and heavily damage occupants
	for i in range(seats.size()):
		var occ = seats[i]
		seats[i] = null
		if occ != null and is_instance_valid(occ):
			if occ.has_method("force_eject_from_vehicle"):
				occ.force_eject_from_vehicle(to_global(Vector3(2.8, 0.8, 0.0)))
			if occ.has_method("take_damage"):
				occ.take_damage(75, attacker)

func _respawn_vehicle() -> void:
	global_transform = spawn_transform
	hp = max_hp
	current_speed = 0.0
	is_destroyed = false
	if _mesh_root:
		_mesh_root.visible = true
	if damaged_smoke:
		damaged_smoke.visible = false
