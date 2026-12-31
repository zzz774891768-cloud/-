class_name VehicleController
extends CharacterBody3D

@export var vehicle_id: String = "pickup"
@export var display_name_ar: String = "بيك أب شاص"
@export var model_path: String = "res://assets/models/vehicles/pickup_truck.glb"
@export var model_scale: float = 1.0
@export var target_height: float = 1.85
@export var max_speed: float = 20.0
@export var accel: float = 14.0
@export var turn_speed: float = 2.1
@export var seat_offsets: Array[Vector3] = [
	Vector3(-0.44, 0.78, 0.05),
	Vector3(0.44, 0.78, 0.05),
	Vector3(-0.48, 0.86, -1.25),
	Vector3(0.48, 0.86, -1.25)
]
@export var max_hp: int = 240
@export var body_tint: Color = Color(1, 1, 1, 1)

var hp: int = 240
var max_fuel: float = 100.0
var fuel: float = 100.0
var turbo_active: bool = false
var current_speed: float = 0.0
var _headlights: Array[OmniLight3D] = []
var gravity: float = 22.0
var seats: Array = [] # Each entry: null or Node (player/bot)
var net_position: Vector3 = Vector3.INF
var net_yaw: float = 0.0
var net_speed: float = 0.0
var spawn_transform: Transform3D
var engine_player: AudioStreamPlayer3D = null
var damaged_smoke: MeshInstance3D = null
var is_destroyed: bool = false
var _respawn_timer: float = 0.0
var _mesh_root: Node3D = null
var _ram_cooldown: float = 0.0
var _smooth_steer: float = 0.0
var _brake_hold: float = 0.0
var _light_timer: float = 0.0
var _net_hp: int = 240
var _net_destroyed: bool = false
var _net_state_received: bool = false
# تعليق المركبة على المطبات والحفر وغبارها
var susp_y: float = 0.0
var _susp_vel: float = 0.0
var _susp_pitch: float = 0.0
var _front_h: float = 0.0
var _rear_h: float = 0.0
var _dust: CPUParticles3D = null
var _offroad: bool = false
var _surface_timer: float = 0.0
var _yemen_streamer: Node = null

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(42.0)
	safe_margin = 0.02
	hp = max_hp
	spawn_transform = global_transform
	seats.resize(seat_offsets.size())
	for i in range(seats.size()):
		seats[i] = null
	_build_visual_and_collision()
	_setup_audio()
	_resolve_yemen_streamer()

func _resolve_yemen_streamer() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var candidate := scene.find_child("YemenLiveGameWorld", true, false)
	if candidate == null:
		candidate = scene.find_child("YemenGeoStreamer", true, false)
	if candidate != null and candidate.has_method("is_on_mapped_road"):
		_yemen_streamer = candidate

func _build_visual_and_collision() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if vehicle_id == "motorcycle":
		box.size = Vector3(0.90, 1.25, 2.25)
		col.position = Vector3(0, 0.65, 0)
	elif vehicle_id == "buggy":
		box.size = Vector3(1.95, 1.32, 3.15)
		col.position = Vector3(0, 0.66, 0)
	else:
		box.size = Vector3(2.15, 1.65, 4.45)
		col.position = Vector3(0, 0.85, 0)
	col.shape = box
	add_child(col)

	_mesh_root = Node3D.new()
	add_child(_mesh_root)
	if vehicle_id == "motorcycle":
		_build_procedural_motorcycle(_mesh_root)
	elif ResourceLoader.exists(model_path):
		var scene: PackedScene = load(model_path)
		if scene:
			var inst := scene.instantiate() as Node3D
			if inst:
				var aabb := ModelUtils.fit_to_height(inst, target_height, true)
				# Center horizontally around origin
				inst.position.x -= (aabb.position.x + aabb.size.x * 0.5)
				inst.position.z -= (aabb.position.z + aabb.size.z * 0.5)
				if body_tint != Color(1, 1, 1, 1):
					_apply_body_tint(inst, body_tint)
				_mesh_root.add_child(inst)
	else:
		var fallback := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = box.size
		fallback.mesh = fm
		fallback.position = col.position
		_mesh_root.add_child(fallback)

	_dust = VehicleDust.trail()
	if vehicle_id == "motorcycle":
		_dust.position = Vector3(0, 0.25, -1.1)
	add_child(_dust)

	damaged_smoke = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.48
	sm.height = 0.96
	damaged_smoke.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.22, 0.22, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	damaged_smoke.material_override = mat
	damaged_smoke.position = Vector3(0, 1.65, 1.2)
	damaged_smoke.visible = false
	add_child(damaged_smoke)

	# Auto headlights for night/sunset/weather visibility
	for hx in [0.0]:
		var hl := OmniLight3D.new()
		hl.light_color = Color(1.0, 0.94, 0.78)
		hl.light_energy = 3.4
		hl.omni_range = 14.0
		hl.position = Vector3(hx, 0.95, 2.35)
		hl.visible = false
		add_child(hl)
		_headlights.append(hl)

func _setup_audio() -> void:
	var stream := AudioManager.create_looping_stream("engine_loop")
	if stream == null:
		return
	engine_player = AudioStreamPlayer3D.new()
	engine_player.stream = stream
	engine_player.volume_db = -17.0
	engine_player.max_distance = 36.0
	add_child(engine_player)

# المصباح يعمل فقط للمركبات القريبة، فالأضواء البعيدة تستهلك الأداء
func _update_headlights(delta: float) -> void:
	_light_timer -= delta
	if _light_timer > 0.0:
		return
	_light_timer = 0.4
	var cam := get_viewport().get_camera_3d()
	var on := not is_destroyed and cam != null and (GameState.time_of_day >= 1 or GameState.weather > 0) \
		and cam.global_position.distance_squared_to(global_position) < 40.0 * 40.0
	for hl in _headlights:
		hl.visible = on

# السائق على جهاز آخر: نتبع حركته ونبقي الركاب في مقاعدهم
func _follow_network(delta: float) -> void:
	var old_yaw: float = rotation.y
	if net_position != Vector3.INF:
		var share: float = minf(1.0, delta * 14.0)
		global_position = net_position if global_position.distance_to(net_position) > 12.0 else global_position.lerp(net_position, share)
		rotation.y = lerp_angle(rotation.y, net_yaw, share)
		current_speed = net_speed
	velocity = Vector3.ZERO
	_apply_surface(delta, null)
	var turned: float = wrapf(rotation.y - old_yaw, -PI, PI)
	for i in range(seats.size()):
		var occupant = seats[i]
		if occupant != null and is_instance_valid(occupant):
			occupant.global_position = to_global(seat_offsets[i]) + Vector3(0, susp_y, 0)
			if occupant == _local_occupant() and absf(turned) > 0.0001:
				(occupant as Node3D).rotate_y(turned)

func _local_occupant() -> Node:
	for occupant in seats:
		if occupant != null and is_instance_valid(occupant) and occupant is PlayerController:
			return occupant
	return null

func _physics_process(delta: float) -> void:
	# سلطة القيادة: جهاز السائق المحلي وحده يحاكي مركبته؛ المضيف والعملاء الآخرون
	# يتبعون الحالة التي يستقبلها المضيف. لا نعطّل فيزياء العميل الذي يقود محلياً.
	var driver: Node = seats[0] if seats.size() > 0 else null
	var local_driver := driver is PlayerController
	var remote_driver := driver is RemotePlayer
	if GameState.is_multiplayer and remote_driver:
		if _net_state_received or net_position != Vector3.INF:
			_follow_network(delta)
			_update_network_vehicle_visuals()
		return
	if GameState.is_multiplayer and not multiplayer.is_server() and not local_driver:
		if _net_state_received:
			_follow_network(delta)
			_update_network_vehicle_visuals()
		else:
			_update_headlights(delta)
		return
	if GameState.is_multiplayer and multiplayer.is_server() and remote_driver:
		_follow_network(delta)
		_update_network_vehicle_visuals()
		return
	if GameState.is_multiplayer and local_driver:
		_net_state_received = false
	net_position = Vector3.INF
	_update_headlights(delta)
	if is_destroyed:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn_vehicle()
		return

	if _ram_cooldown > 0.0:
		_ram_cooldown -= delta

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.2

	driver = seats[0] if seats.size() > 0 else null
	var throttle := 0.0
	var steer := 0.0
	if driver != null and is_instance_valid(driver) and driver.has_method("get_vehicle_input"):
		var inp: Vector2 = driver.get_vehicle_input()
		throttle = inp.y
		_smooth_steer = lerpf(_smooth_steer, clampf(inp.x, -1.0, 1.0), minf(1.0, delta * 9.0))
		steer = _smooth_steer
		if engine_player and GameState.sfx_enabled and not engine_player.playing:
			engine_player.play()
		if engine_player:
			var ratio: float = clampf(absf(current_speed) / maxf(1.0, max_speed), 0.0, 1.0)
			engine_player.pitch_scale = lerpf(0.78, 1.55, ratio)
			engine_player.volume_db = lerpf(-20.0, -13.0, ratio)
	else:
		_smooth_steer = lerpf(_smooth_steer, 0.0, minf(1.0, delta * 8.0))
		if engine_player and engine_player.playing:
			engine_player.stop()

	fuel = max_fuel # لا حاجة للبنزين
	var has_fuel := true
	var reverse_gear := false
	if driver != null and is_instance_valid(driver) and "vehicle_reverse_mode" in driver:
		reverse_gear = bool(driver.vehicle_reverse_mode)
	var eff_turbo := turbo_active and has_fuel and throttle > 0.1 and not reverse_gear
	# زر السرعة 3× للرحلات الطويلة بين المدن اليمنية الحقيقية
	var eff_max_spd := max_speed * (3.0 if eff_turbo else 1.0)
	var eff_accel := accel * (2.6 if eff_turbo else 1.0)
	if driver != null and has_fuel:
		var drain := (7.5 if eff_turbo else (2.4 if throttle > 0.05 else 0.12))
		fuel = maxf(max_fuel, fuel - drain * delta)

	# المكبح يوقف المركبة، وإذا استمر الضغط وهي واقفة ترجع للخلف تلقائياً
	var reversing := false
	if throttle < -0.05 and driver != null and not reverse_gear and has_fuel and current_speed <= 0.3:
		_brake_hold += delta
		reversing = _brake_hold > 0.3
	else:
		_brake_hold = 0.0
	if reversing:
		current_speed = move_toward(current_speed, -max_speed * 0.35, accel * 0.6 * delta)
	elif throttle > 0.05 and has_fuel:
		var gear_target_speed := -eff_max_spd * 0.42 if reverse_gear else eff_max_spd
		var gear_acceleration := eff_accel * (0.78 if reverse_gear else 1.0)
		# عكس الاتجاه يبدأ بقوة المكبح حتى تكون الاستجابة سريعة
		if current_speed * gear_target_speed < 0.0:
			gear_acceleration = 26.0
		current_speed = move_toward(current_speed, gear_target_speed, gear_acceleration * delta)
	elif throttle < -0.05:
		current_speed = move_toward(current_speed, 0.0, (26.0 + absf(current_speed) * 0.45) * delta)
	else:
		current_speed = move_toward(current_speed, 0.0, (4.2 if driver != null else 12.0) * delta)
	if not has_fuel:
		current_speed = move_toward(current_speed, 0.0, 5.5 * delta)

	# Tire grip changes with the active weather. Rain and sand reduce lateral grip;
	# momentum is preserved briefly to create believable controlled drifting.
	var grip := 10.5
	if GameState.weather == 1:
		grip *= 0.76
	elif GameState.weather == 3:
		grip *= 0.62
	elif GameState.weather == 2:
		grip *= 0.88

	var yaw_delta := 0.0
	if absf(current_speed) > 0.45 and absf(steer) > 0.05:
		# انعطاف جيد عند السرعة المنخفضة وأثبت عند السرعة العالية
		var speed_ratio := clampf(absf(current_speed) / maxf(max_speed, 1.0), 0.0, 1.0)
		var steer_strength := clampf(absf(current_speed) / 7.0, 0.0, 1.0) * lerpf(1.0, 0.45 if eff_turbo else 0.62, speed_ratio)
		var dir_sign: float = 1.0 if current_speed >= 0.0 else -1.0
		yaw_delta = -steer * turn_speed * steer_strength * dir_sign * delta
		rotate_y(yaw_delta)

	var fwd := transform.basis.z.normalized()
	var right := transform.basis.x.normalized()
	var lateral_speed := Vector3(velocity.x, 0.0, velocity.z).dot(right)
	lateral_speed = move_toward(lateral_speed, 0.0, grip * delta)
	velocity.x = fwd.x * current_speed + right.x * lateral_speed
	velocity.z = fwd.z * current_speed + right.z * lateral_speed
	move_and_slide()
	_apply_surface(delta, driver)

	_run_over(driver)

	# Collision response: impact with solid geometry scrubs speed; enemy contact
	# transfers speed-scaled damage to any opposing combatant, not only AI bots.
	if absf(current_speed) > 4.0 and _ram_cooldown <= 0.0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			if col == null:
				continue
			var n := col.get_normal()
			if absf(n.y) > 0.65:
				continue
			var collider := col.get_collider()
			if collider == null or collider == driver:
				continue
			# الاحتكاك الجانبي بجدار ينزلق بدل أن يُحسب اصطداماً
			var impact := absf(Vector3(n.x, 0.0, n.z).normalized().dot(transform.basis.z.normalized()))
			if impact < 0.45 and not collider.is_in_group("combatants"):
				current_speed = move_toward(current_speed, 0.0, absf(current_speed) * impact * 2.0 * delta)
				continue
			if collider.is_in_group("combatants"):
				continue # يعالجها _run_over
			if collider is StaticBody3D or collider is CSGShape3D or collider is VehicleController:
				# Realistic wall/vehicle crash bounce, shake, audio & hull damage
				var crash_spd: float = absf(current_speed)
				var bounce_raw := Vector3(n.x, 0.0, n.z)
				var bounce_dir: Vector3 = bounce_raw.normalized() if bounce_raw.length_squared() > 0.001 else -transform.basis.z.normalized()
				velocity.x = bounce_dir.x * minf(crash_spd * 0.35, 6.0)
				velocity.z = bounce_dir.z * minf(crash_spd * 0.35, 6.0)
				current_speed = -current_speed * 0.22 if crash_spd > 9.0 else current_speed * 0.45
				_ram_cooldown = 0.32
				if crash_spd > 10.0:
					take_damage(int(clampf((crash_spd - 8.0) * 1.8, 4.0, 28.0)), null)
					AudioManager.play_3d("explosion", global_position, -12.0, 1.25)
					if driver != null and is_instance_valid(driver) and driver.has_method("add_camera_shake"):
						driver.add_camera_shake(clampf(crash_spd * 0.008, 0.04, 0.14))
					GameState.vibrate(55)
				break

	if _mesh_root:
		var target_roll := clampf(-steer * absf(current_speed) / maxf(max_speed, 1.0) * 0.10, -0.10, 0.10)
		_mesh_root.rotation.z = lerpf(_mesh_root.rotation.z, target_roll, minf(1.0, delta * 5.0))
	if damaged_smoke and damaged_smoke.visible:
		var t: float = float(Time.get_ticks_msec()) * 0.008
		damaged_smoke.position.y = 1.55 + sin(t) * 0.18

	for i in range(seats.size()):
		var occ = seats[i]
		if occ != null and is_instance_valid(occ):
			occ.global_position = to_global(seat_offsets[i]) + Vector3(0, susp_y, 0)
			if absf(yaw_delta) > 0.0001 and occ is Node3D:
				(occ as Node3D).rotate_y(yaw_delta)

# المطب يرفع المقدمة ثم المؤخرة، والحفرة تُنزلهما، والرمل يثير الغبار ويثقل السير
func _apply_surface(delta: float, driver) -> void:
	if _mesh_root == null:
		return
	var speed := absf(current_speed)
	var axle := 0.8 if vehicle_id == "motorcycle" else 1.45
	var fwd := global_transform.basis.z
	if _yemen_streamer == null or not is_instance_valid(_yemen_streamer):
		_resolve_yemen_streamer()
	# لا نفترض أن سطح اليمن عند ارتفاع الصفر؛ تتغير ارتفاعات الطرق بين الساحل والجبال.
	var grounded := is_on_floor() or global_position.y < 0.6
	var front := global_position + fwd * axle
	var rear := global_position - fwd * axle
	var using_yemen_world := _yemen_streamer != null and is_instance_valid(_yemen_streamer)
	var hf: float = RoadBuilder.surface_offset(front.x, front.z) if grounded and not using_yemen_world else 0.0
	var hr: float = RoadBuilder.surface_offset(rear.x, rear.z) if grounded and not using_yemen_world else 0.0
	# لحظة اصطدام العجلة
	var hit := 0.0
	if speed > 2.0:
		if absf(hf) > 0.025 and absf(_front_h) <= 0.025:
			hit = 1.0
		elif absf(hr) > 0.025 and absf(_rear_h) <= 0.025:
			hit = 0.7
	_front_h = hf
	_rear_h = hr
	if hit > 0.0:
		_susp_vel += hit * clampf(speed * 0.09, 0.2, 1.7)
		if driver != null and is_instance_valid(driver):
			if driver.has_method("add_camera_shake"):
				driver.add_camera_shake(clampf(speed * 0.006, 0.015, 0.12) * hit)
			if speed > 9.0:
				# المطب بسرعة عالية يكبح المركبة فعلاً
				current_speed *= 0.8 if hit >= 1.0 else 0.9
				AudioManager.play_3d("footstep", global_position, 6.0, 0.45)
				if driver is PlayerController:
					GameState.vibrate(45)
	_surface_timer -= delta
	if _surface_timer <= 0.0:
		_surface_timer = 0.2
		if using_yemen_world and _yemen_streamer.has_method("is_on_mapped_road"):
			_offroad = grounded and not bool(_yemen_streamer.call("is_on_mapped_road", global_position, 3.5))
		else:
			_offroad = grounded and not RoadBuilder.on_road(global_position.x, global_position.z)
	if _offroad and speed > 3.0:
		_susp_vel += randf_range(-0.11, 0.11) * clampf(speed / 14.0, 0.0, 1.0)
		var limit := max_speed * 0.8
		if speed > limit and not turbo_active and driver != null:
			current_speed = move_toward(current_speed, signf(current_speed) * limit, 9.0 * delta)
	# نابض مخمّد
	var target := (hf + hr) * 0.5 * 1.5
	_susp_vel += ((target - susp_y) * 140.0 - _susp_vel * 11.0) * delta
	susp_y = clampf(susp_y + _susp_vel * delta, -0.2, 0.35)
	_susp_pitch = lerpf(_susp_pitch, -atan((hf - hr) * 1.6 / (axle * 2.0)), minf(1.0, delta * 14.0))
	_mesh_root.position.y = susp_y
	_mesh_root.rotation.x = _susp_pitch - clampf(_susp_vel * 0.03, -0.05, 0.05)
	if _dust != null:
		var kick := speed > (3.0 if _offroad else 9.0) and grounded and not is_destroyed
		_dust.emitting = kick
		if kick:
			_dust.color = Color(0.62, 0.48, 0.30, 0.8 if _offroad else 0.3)
			_dust.position.z = -absf(_dust.position.z) if current_speed >= 0.0 else absf(_dust.position.z)

func get_first_free_seat() -> int:
	for i in range(seats.size()):
		if seats[i] == null or not is_instance_valid(seats[i]):
			return i
	return -1

func try_enter(actor: Node) -> int:
	if is_destroyed:
		return -1
	for occupant in seats:
		if occupant != null and is_instance_valid(occupant) and "team" in occupant and "team" in actor and occupant.team != actor.team:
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
	if seat_idx == 0:
		turbo_active = false
	var safe_seat_idx := maxi(0, seat_idx)
	var preferred_side := -2.35 if (safe_seat_idx % 2 == 0) else 2.35
	var space := get_world_3d().direct_space_state
	for side in [preferred_side, -preferred_side, 0.0]:
		var local_pt: Vector3 = Vector3(float(side), 0.35, -2.9 if float(side) == 0.0 else 0.0)
		var world_pt := to_global(local_pt)
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.9, 0), world_pt + Vector3(0, 0.55, 0))
		q.exclude = [self]
		if actor is CollisionObject3D:
			q.exclude.append(actor)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return world_pt
	return to_global(Vector3(0.0, 2.2, 0.0))

func switch_seat(actor: Node) -> int:
	var cur := seats.find(actor)
	if cur == -1:
		return -1
	for offset in range(1, seats.size()):
		var nxt := (cur + offset) % seats.size()
		if seats[nxt] == null or not is_instance_valid(seats[nxt]):
			if cur == 0:
				turbo_active = false
			seats[cur] = null
			seats[nxt] = actor
			return nxt
	return cur

func honk() -> void:
	AudioManager.play_3d("horn", global_position, 2.0)

func set_turbo(active: bool) -> void:
	if active and not turbo_active and fuel > 2.0:
		AudioManager.play("nitro", -3.0)
	turbo_active = active

func repair_and_refuel(hp_add: int, fuel_add: float) -> void:
	hp = mini(max_hp, hp + hp_add)
	fuel = minf(max_fuel, fuel + fuel_add)
	if hp > int(max_hp * 0.45) and damaged_smoke:
		damaged_smoke.visible = false
	AudioManager.play_3d("repair", global_position, 0.0)

func take_damage(amount: int, attacker: Node = null) -> void:
	if is_destroyed or amount <= 0:
		return
	if GameState.is_multiplayer and not multiplayer.is_server():
		var stable_id := int(get_meta("net_id", -1))
		if stable_id >= 0:
			NetworkManager.request_vehicle_damage(stable_id, clampi(amount, 1, 180))
		return
	apply_authoritative_damage(amount, attacker)

func apply_authoritative_damage(amount: int, attacker: Node = null) -> void:
	if is_destroyed or amount <= 0:
		return
	hp = maxi(0, hp - maxi(0, amount))
	if hp <= int(max_hp * 0.45) and damaged_smoke:
		damaged_smoke.visible = true
	if hp <= 0:
		_explode(attacker)

func apply_network_state(snapshot: Dictionary, apply_transform: bool = true) -> void:
	if apply_transform:
		var p: Variant = snapshot.get("pos", global_position)
		if typeof(p) != TYPE_VECTOR3:
			return
		net_position = p
		net_yaw = float(snapshot.get("yaw", rotation.y))
		net_speed = clampf(float(snapshot.get("speed", 0.0)), -max_speed * 1.5, max_speed * 1.5)
	hp = clampi(int(snapshot.get("hp", hp)), 0, max_hp)
	var destroyed_now := bool(snapshot.get("destroyed", false))
	if destroyed_now and not is_destroyed:
		is_destroyed = true
		_respawn_timer = 18.0
		if GameState.is_multiplayer and not multiplayer.is_server():
			AudioManager.play_3d("explosion", global_position, 5.5)
			_spawn_explosion_fx(global_position + Vector3(0.0, 1.0, 0.0))
		velocity = Vector3.ZERO
		current_speed = 0.0
		_dust.emitting = false
		collision_layer = 0
		collision_mask = 0
		if _mesh_root:
			_mesh_root.visible = false
		if damaged_smoke:
			damaged_smoke.visible = false
	elif not destroyed_now and is_destroyed:
		is_destroyed = false
		_respawn_timer = 0.0
		collision_layer = 4
		collision_mask = 1 | 2 | 4
		if _mesh_root:
			_mesh_root.visible = true
	if not destroyed_now and hp <= int(max_hp * 0.45) and damaged_smoke:
		damaged_smoke.visible = true
	elif damaged_smoke and hp > int(max_hp * 0.45):
		damaged_smoke.visible = false
	_net_state_received = true

func _update_network_vehicle_visuals() -> void:
	if is_destroyed:
		return
	if engine_player and current_speed > 0.5 and GameState.sfx_enabled:
		if not engine_player.playing:
			engine_player.play()
		engine_player.pitch_scale = lerpf(0.78, 1.55, clampf(absf(current_speed) / maxf(1.0, max_speed), 0.0, 1.0))
	else:
		if engine_player and engine_player.playing:
			engine_player.stop()

func _explode(attacker: Node = null) -> void:
	is_destroyed = true
	_respawn_timer = 18.0
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	current_speed = 0.0
	net_position = global_position
	net_yaw = rotation.y
	net_speed = 0.0
	_dust.emitting = false
	AudioManager.play_3d("explosion", global_position, 6.0)
	if engine_player:
		engine_player.stop()
	if _mesh_root:
		_mesh_root.visible = false
	if damaged_smoke:
		damaged_smoke.visible = false

	_spawn_explosion_fx(global_position + Vector3(0, 1.0, 0))

	# Eject and heavily damage occupants
	for i in range(seats.size()):
		var occ = seats[i]
		seats[i] = null
		if occ != null and is_instance_valid(occ):
			if GameState.is_multiplayer and occ is RemotePlayer:
				NetworkManager.broadcast_peer_seat_state(int(occ.peer_id), -1, -1)
			if occ.has_method("force_eject_from_vehicle"):
				occ.force_eject_from_vehicle(to_global(Vector3(2.8, 0.8, 0.0)))

	# AoE splash damage to nearby combatants
	for c in get_tree().get_nodes_in_group("combatants"):
		if c is Node3D and is_instance_valid(c):
			var d := global_position.distance_to(c.global_position)
			if d < 8.5 and c.has_method("take_damage"):
				var blast_query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.85, 0), c.global_position + Vector3(0, 0.9, 0))
				blast_query.collision_mask = 1
				blast_query.exclude = [self]
				if not get_world_3d().direct_space_state.intersect_ray(blast_query).is_empty():
					continue
				var falloff := 1.0 - (d / 8.5)
				c.take_damage(int(80.0 * falloff), attacker)

func _spawn_explosion_fx(pos: Vector3) -> void:
	if get_tree().current_scene == null:
		return
	var fx := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 3.2
	sp.height = 6.4
	fx.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.55, 0.12, 0.78)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.05)
	mat.emission_energy_multiplier = 4.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fx.material_override = mat
	get_tree().current_scene.add_child(fx)
	fx.global_position = pos
	get_tree().create_timer(0.35).timeout.connect(fx.queue_free)

func _respawn_vehicle() -> void:
	global_transform = spawn_transform
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	velocity = Vector3.ZERO
	hp = max_hp
	fuel = max_fuel
	turbo_active = false
	current_speed = 0.0
	is_destroyed = false
	_net_state_received = false
	net_position = global_position
	net_yaw = rotation.y
	net_speed = 0.0
	if _mesh_root:
		_mesh_root.visible = true
	if damaged_smoke:
		damaged_smoke.visible = false

func get_free_passenger_seat() -> int:
	for i in range(1, seats.size()):
		if seats[i] == null or not is_instance_valid(seats[i]):
			return i
	return -1

func try_enter_passenger(actor: Node) -> int:
	if is_destroyed:
		return -1
	var idx := get_free_passenger_seat()
	if idx == -1:
		return -1
	seats[idx] = actor
	return idx

func get_driver() -> Node:
	if seats.size() > 0 and is_instance_valid(seats[0]):
		return seats[0]
	return null

func has_friendly_driver(t: String) -> bool:
	var drv := get_driver()
	return drv != null and ("team" in drv) and str(drv.team) == t

func get_camera_world_transform(mode: int) -> Transform3D:
	var fwd := transform.basis.z.normalized()
	var up := Vector3.UP
	if mode == 1:
		# Clean unobstructed hood/roof driver view (zero roof/wheel clipping on any vehicle height)
		var cam_h: float = maxf(target_height + 0.36, 2.15)
		var cam_z: float = 1.05 if vehicle_id != "motorcycle" else 0.35
		var eye := to_global(Vector3(0.0, cam_h, cam_z))
		var look_at_pt := eye + fwd * 14.0 + Vector3(0.0, -0.42, 0.0)
		eye.y += susp_y
		look_at_pt.y += susp_y * 0.4
		return Transform3D(Basis.looking_at((look_at_pt - eye).normalized(), up), eye)
	# Exterior chase camera with raycast clearance
	var pivot := global_position + Vector3(0.0, 2.25, 0.0)
	var desired_pos := pivot - fwd * (7.2 if vehicle_id != "motorcycle" else 5.0) + Vector3(0.0, 1.45, 0.0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pivot, desired_pos)
	q.collision_mask = 1
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	var final_pos := desired_pos
	if not hit.is_empty():
		var hp: Vector3 = hit["position"]
		var back_dir := (pivot - hp).normalized()
		final_pos = hp + back_dir * 0.45
	var target := global_position + fwd * 6.0 + Vector3(0.0, 1.15, 0.0)
	final_pos.y += susp_y * 0.55
	return Transform3D(Basis.looking_at((target - final_pos).normalized(), up), final_pos)

func _apply_body_tint(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in range(mi.get_surface_override_material_count()):
			var mat: Material = mi.get_active_material(s)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				var c := sm.albedo_color
				# Keep dark tires, glass & chrome untouched; tint painted body panels
				var lum := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
				if lum > 0.24 and sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					var dup := sm.duplicate() as StandardMaterial3D
					dup.albedo_color = tint
					dup.metallic = 0.28
					dup.roughness = 0.38
					mi.set_surface_override_material(s, dup)
	for ch in node.get_children():
		_apply_body_tint(ch, tint)

func _build_procedural_motorcycle(parent: Node3D) -> void:
	var paint_col: Color = body_tint if body_tint != Color(1, 1, 1, 1) else Color(0.84, 0.16, 0.14)
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.08, 0.08, 0.09)
	tire_mat.roughness = 0.88
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.76, 0.78, 0.82)
	rim_mat.metallic = 0.80
	rim_mat.roughness = 0.28
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.16, 0.18, 0.21)
	frame_mat.metallic = 0.60
	frame_mat.roughness = 0.42
	var paint_mat := StandardMaterial3D.new()
	paint_mat.albedo_color = paint_col
	paint_mat.metallic = 0.35
	paint_mat.roughness = 0.32
	var seat_mat := StandardMaterial3D.new()
	seat_mat.albedo_color = Color(0.12, 0.10, 0.09)
	seat_mat.roughness = 0.82
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.96, 0.80)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.92, 0.68)
	head_mat.emission_energy_multiplier = 2.0
	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.95, 0.12, 0.10)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(0.95, 0.12, 0.10)
	tail_mat.emission_energy_multiplier = 1.6

	# Front & Rear tires + alloy rims
	for wz in [-0.78, 0.78]:
		var tire := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.34; tm.bottom_radius = 0.34; tm.height = 0.16
		tire.mesh = tm
		tire.material_override = tire_mat
		tire.position = Vector3(0.0, 0.34, wz)
		tire.rotation_degrees = Vector3(0, 0, 90)
		parent.add_child(tire)
		var rim := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.21; rm.bottom_radius = 0.21; rm.height = 0.18
		rim.mesh = rm
		rim.material_override = rim_mat
		rim.position = Vector3(0.0, 0.34, wz)
		rim.rotation_degrees = Vector3(0, 0, 90)
		parent.add_child(rim)

	# Chassis, engine block, tank, seat, tail, exhaust, fork & handlebars
	for part in [
		[Vector3(0.0, 0.56, 0.0), Vector3(0.24, 0.32, 1.05), frame_mat, Vector3.ZERO],
		[Vector3(0.0, 0.79, 0.24), Vector3(0.32, 0.22, 0.62), paint_mat, Vector3(-8, 0, 0)],
		[Vector3(0.0, 0.78, -0.34), Vector3(0.24, 0.13, 0.58), seat_mat, Vector3(4, 0, 0)],
		[Vector3(0.0, 0.80, -0.78), Vector3(0.22, 0.14, 0.42), paint_mat, Vector3(14, 0, 0)],
		[Vector3(0.16, 0.42, -0.36), Vector3(0.07, 0.07, 0.82), rim_mat, Vector3(-10, 0, 0)],
		[Vector3(0.0, 0.64, 0.62), Vector3(0.12, 0.64, 0.10), rim_mat, Vector3(-24, 0, 0)],
		[Vector3(0.0, 0.96, 0.48), Vector3(0.66, 0.06, 0.06), frame_mat, Vector3.ZERO],
		[Vector3(0.0, 0.86, 0.66), Vector3(0.18, 0.14, 0.10), head_mat, Vector3.ZERO],
		[Vector3(0.0, 0.82, -0.98), Vector3(0.16, 0.07, 0.06), tail_mat, Vector3.ZERO],
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		mi.mesh = bm
		mi.material_override = part[2]
		mi.position = part[0]
		mi.rotation_degrees = part[3]
		parent.add_child(mi)

# الدهس: يُفحص بالمسافة أمام المركبة، فيطير المصاب ويتضرر حسب السرعة
func _run_over(driver) -> void:
	var speed := absf(current_speed)
	if speed < 3.5:
		return
	var dir := -global_transform.basis.z * signf(current_speed)
	dir.y = 0.0
	dir = dir.normalized()
	var now := Time.get_ticks_msec()
	for n in get_tree().get_nodes_in_group("combatants"):
		var c := n as CharacterBody3D
		if c == null or c == driver or seats.has(c) or now < int(c.get_meta("rammed_until", 0)):
			continue
		if "is_dead" in c and c.is_dead:
			continue
		var rel := c.global_position - global_position
		if absf(rel.y) > 2.0:
			continue
		rel.y = 0.0
		var ahead := rel.dot(dir)
		if ahead < 0.0 or ahead > 3.2 or (rel - dir * ahead).length() > 1.6:
			continue
		if driver != null and "team" in driver and "team" in c and c.team == driver.team:
			continue
		c.set_meta("rammed_until", now + 900)
		if c.has_method("take_damage"):
			c.take_damage(int(clampf(speed * 7.0, 20.0, 200.0)), driver if driver != null else self)
		var push := dir * clampf(speed * 0.9, 5.0, 20.0) + Vector3(0, clampf(speed * 0.3, 2.5, 7.0), 0)
		if c.has_method("hit_by_vehicle"):
			c.hit_by_vehicle(push)
		else:
			c.velocity += push
		current_speed *= 0.82
		AudioManager.play_3d("explosion", global_position, -12.0, 1.5)
		GameState.vibrate(60)
		if driver != null and driver.has_method("add_camera_shake"):
			driver.add_camera_shake(0.12)
