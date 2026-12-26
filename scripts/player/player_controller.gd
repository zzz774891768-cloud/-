class_name PlayerController
extends CharacterBody3D

signal stats_changed(hp: int, armor: int, ammo: int, reserve: int, weapon_name: String)
signal hit_confirmed(killed: bool)
signal context_changed(prompt_text: String, can_vehicle: bool, can_door: bool, in_vehicle: bool, seat_idx: int)
signal player_died()

var display_name: String = "أنت"
var team: String = "blue"
var max_hp: int = 100
var hp: int = 100
var armor: int = 50
var is_dead: bool = false
var _respawn_timer: float = 0.0

var move_speed: float = 7.2
var sprint_speed: float = 10.0
var jump_velocity: float = 7.2
var gravity: float = 20.0
var is_crouching: bool = false
var is_ads: bool = false
var is_firing: bool = false

# Touch input states fed by HUD
var move_input: Vector2 = Vector2.ZERO
var vehicle_throttle: float = 0.0
var vehicle_steer: float = 0.0

# Nodes
var head: Node3D
var camera: Camera3D
var weapon_pivot: Node3D
var current_weapon_node: Node3D = null
var muzzle_flash: MeshInstance3D = null
var _flash_timer: float = 0.0

# Weapons state
var weapon_idx: int = 0
var mag_ammo: Array[int] = []
var reserve_ammo: Array[int] = []
var _fire_cooldown: float = 0.0
var _reloading: bool = false
var _reload_timer: float = 0.0
var _step_timer: float = 0.0

# Vehicle & Door interaction
var current_vehicle: VehicleController = null
var current_seat: int = -1
var _nearby_vehicle: VehicleController = null
var _nearby_door: DoorController = null
var spawn_pos: Vector3 = Vector3(0, 1.5, 22)

func _ready() -> void:
	add_to_group("players")
	add_to_group("combatants")
	display_name = GameState.player_name
	team = GameState.player_team
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	_setup_body()
	_init_weapons()
	global_position = spawn_pos
	_emit_stats()

func _setup_body() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.78
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)

	head = Node3D.new()
	head.position = Vector3(0, 1.58, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = 72.0
	camera.current = true
	head.add_child(camera)

	weapon_pivot = Node3D.new()
	weapon_pivot.position = Vector3(0.32, -0.26, -0.58)
	camera.add_child(weapon_pivot)

	muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	muzzle_flash.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.85, 0.3)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.72, 0.15)
	fm.emission_energy_multiplier = 4.0
	muzzle_flash.material_override = fm
	muzzle_flash.position = Vector3(0, 0.04, -0.65)
	muzzle_flash.visible = false
	weapon_pivot.add_child(muzzle_flash)

func _init_weapons() -> void:
	mag_ammo.clear()
	reserve_ammo.clear()
	for w in WeaponData.WEAPONS:
		mag_ammo.append(int(w["mag_size"]))
		reserve_ammo.append(int(w["reserve_max"]))
	equip_weapon(GameState.selected_weapon_idx)

func equip_weapon(idx: int) -> void:
	weapon_idx = clamp(idx, 0, WeaponData.WEAPONS.size() - 1)
	_reloading = false
	if current_weapon_node != null:
		current_weapon_node.queue_free()
		current_weapon_node = null
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var mpath: String = str(w["model"])
	if ResourceLoader.exists(mpath):
		var scene: PackedScene = load(mpath)
		if scene:
			var inst := scene.instantiate()
			var sc: float = float(w["scale"])
			inst.scale = Vector3.ONE * sc
			inst.rotation_degrees = Vector3(0, 180, 0)
			weapon_pivot.add_child(inst)
			current_weapon_node = inst
	_emit_stats()

func next_weapon() -> void:
	equip_weapon((weapon_idx + 1) % WeaponData.WEAPONS.size())

func look_delta(dx: float, dy: float) -> void:
	if is_dead:
		return
	var sens := GameState.look_sensitivity * (0.55 if is_ads else 1.0)
	rotate_y(-dx * sens)
	head.rotation.x = clamp(head.rotation.x - dy * sens, deg_to_rad(-75.0), deg_to_rad(75.0))

func jump() -> void:
	if current_vehicle != null or is_dead:
		return
	if is_on_floor():
		velocity.y = jump_velocity

func toggle_crouch() -> void:
	if current_vehicle != null:
		return
	is_crouching = not is_crouching

func toggle_ads() -> void:
	is_ads = not is_ads

func start_reload() -> void:
	if _reloading or is_dead:
		return
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var mag_max: int = int(w["mag_size"])
	if mag_ammo[weapon_idx] >= mag_max or reserve_ammo[weapon_idx] <= 0:
		return
	_reloading = true
	_reload_timer = float(w["reload_time"])
	AudioManager.play(str(w["sfx_reload"]), -2.0)

func _physics_process(delta: float) -> void:
	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			respawn()
		return

	# Handle muzzle flash fade
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and muzzle_flash:
			muzzle_flash.visible = false

	# Smooth ADS FOV & weapon hip/aim position
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var target_fov: float = float(w["ads_fov"]) if is_ads else 72.0
	camera.fov = lerpf(camera.fov, target_fov, 10.0 * delta)
	var target_wp := Vector3(0.0, -0.17, -0.45) if is_ads else Vector3(0.32, -0.26, -0.58)
	weapon_pivot.position = weapon_pivot.position.lerp(target_wp, 12.0 * delta)

	# Smooth crouch eye height
	var target_eye: float = 1.08 if is_crouching else 1.58
	head.position.y = lerpf(head.position.y, target_eye, 10.0 * delta)

	# Reload timer
	if _reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	# Firing cooldown
	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta
	if is_firing and _fire_cooldown <= 0.0 and not _reloading:
		_try_fire()

	# On-foot movement vs inside vehicle
	if current_vehicle != null:
		weapon_pivot.visible = (current_seat != 0) # Passengers can shoot!
		velocity = Vector3.ZERO
	else:
		weapon_pivot.visible = true
		if not is_on_floor():
			velocity.y -= gravity * delta
		var speed := move_speed * (0.58 if is_crouching else 1.0)
		var dir := (transform.basis * Vector3(move_input.x, 0.0, move_input.y))
		if dir.length() > 1.0:
			dir = dir.normalized()
		if dir.length() > 0.08:
			velocity.x = dir.x * speed
			velocity.z = dir.z * speed
			if is_on_floor():
				_step_timer -= delta
				if _step_timer <= 0.0:
					_step_timer = 0.42 if not is_crouching else 0.58
					AudioManager.play("footstep", -10.0, randf_range(0.9, 1.12))
		else:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
		move_and_slide()

	_update_context_interactions()

func _update_context_interactions() -> void:
	_nearby_vehicle = null
	_nearby_door = null
	var prompt := ""
	if current_vehicle != null:
		var seat_txt := "السائق" if current_seat == 0 else "راكب %d" % current_seat
		prompt = "%s — %s" % [current_vehicle.display_name_ar, seat_txt]
		context_changed.emit(prompt, false, false, true, current_seat)
		return

	var best_v_dist := 4.8
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v is VehicleController and not v.is_destroyed:
			var d := global_position.distance_to(v.global_position)
			if d < best_v_dist:
				best_v_dist = d
				_nearby_vehicle = v

	var best_d_dist := 3.2
	for dr in get_tree().get_nodes_in_group("doors"):
		if dr is DoorController:
			var d := global_position.distance_to(dr.global_position)
			if d < best_d_dist:
				best_d_dist = d
				_nearby_door = dr

	if _nearby_vehicle != null:
		prompt = "ركوب: %s" % _nearby_vehicle.display_name_ar
	elif _nearby_door != null:
		prompt = "إغلاق الباب" if _nearby_door.is_open else "فتح الباب"
	context_changed.emit(prompt, _nearby_vehicle != null, _nearby_door != null, false, -1)

func interact_vehicle() -> void:
	if current_vehicle != null:
		var exit_pos := current_vehicle.exit_seat(self)
		current_vehicle = null
		current_seat = -1
		global_position = exit_pos
		return
	if _nearby_vehicle != null:
		var seat := _nearby_vehicle.try_enter(self)
		if seat != -1:
			current_vehicle = _nearby_vehicle
			current_seat = seat
			vehicle_throttle = 0.0
			vehicle_steer = 0.0

func switch_vehicle_seat() -> void:
	if current_vehicle != null:
		current_seat = current_vehicle.switch_seat(self)

func honk_vehicle() -> void:
	if current_vehicle != null:
		current_vehicle.honk()

func interact_door() -> void:
	if _nearby_door != null:
		_nearby_door.toggle()

func get_vehicle_input() -> Vector2:
	return Vector2(vehicle_steer, vehicle_throttle)

func force_eject_from_vehicle(exit_pos: Vector3) -> void:
	current_vehicle = null
	current_seat = -1
	global_position = exit_pos

func _finish_reload() -> void:
	_reloading = false
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var mag_max: int = int(w["mag_size"])
	var need: int = mag_max - mag_ammo[weapon_idx]
	var take: int = min(need, reserve_ammo[weapon_idx])
	mag_ammo[weapon_idx] += take
	reserve_ammo[weapon_idx] -= take
	_emit_stats()

func _try_fire() -> void:
	# Drivers cannot fire while steering
	if current_vehicle != null and current_seat == 0:
		return
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	if mag_ammo[weapon_idx] <= 0:
		start_reload()
		return
	mag_ammo[weapon_idx] -= 1
	_fire_cooldown = float(w["fire_rate"])
	AudioManager.play(str(w["sfx_shot"]), -1.5, randf_range(0.95, 1.06))
	if muzzle_flash:
		muzzle_flash.visible = true
		_flash_timer = 0.055
	# Subtle kick
	head.rotation.x = clamp(head.rotation.x + float(w["recoil"]) * (0.55 if is_ads else 1.0), deg_to_rad(-75.0), deg_to_rad(75.0))

	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var fwd := -camera.global_transform.basis.z.normalized()
	var pellets: int = int(w["pellets"])
	var spread: float = float(w["spread"]) * (0.35 if is_ads else 1.0)
	var rng_dist: float = float(w["range"])
	var dmg: int = int(w["damage"])

	var any_hit := false
	var any_kill := false
	for p in range(pellets):
		var dir := (fwd + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * rng_dist)
		q.exclude = [self]
		if current_vehicle != null:
			q.exclude.append(current_vehicle)
		var res := space.intersect_ray(q)
		if res.size() > 0:
			var col_obj = res["collider"]
			if col_obj != null and col_obj.has_method("take_damage"):
				var was_enemy := true
				if "team" in col_obj and col_obj.team == team:
					was_enemy = false
				if was_enemy:
					var killed := false
					if col_obj.has_method("take_damage_check"):
						killed = col_obj.take_damage_check(dmg, self)
					else:
						col_obj.take_damage(dmg, self)
					any_hit = true
					if killed:
						any_kill = true
			_spawn_impact_dot(res["position"])
	if any_hit:
		AudioManager.play("hit_marker", -1.0, 1.25 if any_kill else 1.0)
		hit_confirmed.emit(any_kill)
	_emit_stats()

func _spawn_impact_dot(pos: Vector3) -> void:
	if get_tree().current_scene == null:
		return
	var dot := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.08
	m.height = 0.16
	dot.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.78, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.65, 0.1)
	dot.material_override = mat
	get_tree().current_scene.add_child(dot)
	dot.global_position = pos
	get_tree().create_timer(0.18).timeout.connect(dot.queue_free)

func take_damage(amount: int, attacker: Node = null) -> void:
	if is_dead or GameState.game_mode == GameState.GameMode.FREE_ROAM:
		return
	var rem := amount
	if armor > 0:
		var absorb: int = min(armor, int(rem * 0.6))
		armor -= absorb
		rem -= absorb
	hp -= rem
	if hp <= 0:
		hp = 0
		_die(attacker)
	_emit_stats()

func _die(attacker: Node = null) -> void:
	is_dead = true
	_respawn_timer = 3.0
	GameState.total_deaths += 1
	if current_vehicle != null:
		force_eject_from_vehicle(global_position + Vector3(0, 1.0, 0))
	var k_team := "red" if team == "blue" else "blue"
	var k_name := "العدو"
	if attacker != null and "team" in attacker:
		k_team = str(attacker.team)
	if attacker != null and "display_name" in attacker:
		k_name = str(attacker.display_name)
	GameState.add_kill(k_team, k_name, display_name)
	player_died.emit()

func respawn() -> void:
	is_dead = false
	hp = max_hp
	armor = 50
	global_position = spawn_pos + Vector3(randf_range(-2.0, 2.0), 0.2, randf_range(-2.0, 2.0))
	_init_weapons()
	_emit_stats()

func apply_pickup(kind: String) -> bool:
	if kind == "medkit":
		if hp >= max_hp:
			return false
		hp = min(max_hp, hp + 45)
		_emit_stats()
		return true
	elif kind == "armor":
		if armor >= 100:
			return false
		armor = min(100, armor + 50)
		_emit_stats()
		return true
	elif kind == "ammo":
		var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
		reserve_ammo[weapon_idx] = min(int(w["reserve_max"]), reserve_ammo[weapon_idx] + int(w["mag_size"]) * 2)
		_emit_stats()
		return true
	return false

func _emit_stats() -> void:
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	stats_changed.emit(hp, armor, mag_ammo[weapon_idx], reserve_ammo[weapon_idx], str(w["name_ar"]))
