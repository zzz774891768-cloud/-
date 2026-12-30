class_name BotAI
extends CharacterBody3D

signal zombie_defeated(bot: BotAI)

@export var display_name: String = "مقاتل"
@export var team: String = "red" # "blue", "red", "green", "yellow", or "zombie"
@export var is_zombie: bool = false
@export var max_hp: int = 85

var hp: int = 85
var is_dead: bool = false
var net_id: int = -1
var network_variant_override: int = -1
var _network_remote: bool = false
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_target_hp: int = 85
var _net_target_dead: bool = false
var _net_dead_started: bool = false
var _respawn_timer: float = 0.0
var _fire_timer: float = 0.7
var _patrol_target: Vector3 = Vector3.ZERO
var _patrol_timer: float = 0.0
var _patrol_pause_timer: float = 0.0
var _wall_bump_cd: float = 0.0
var _groan_timer: float = 5.0
var _stuck_steer: float = 1.0
var _stuck_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 2.4
var _combat_pause_timer: float = 0.0
var _target_scan_timer: float = 0.0
var is_crouching: bool = false
var _cover_pos: Vector3 = Vector3.ZERO
var _has_cover: bool = false
var _cover_timer: float = 0.0
var _cover_scan_cd: float = 0.0
var _burst_left: int = 0
var _reload_timer: float = 0.0
var _shots_in_mag: int = 12
var _cached_target: Node3D = null
var _investigate_pos: Vector3 = Vector3.ZERO
var _investigate_timer: float = 0.0
var _last_seen_pos: Vector3 = Vector3.ZERO
var _last_seen_timer: float = 0.0
var _anim_player: AnimationPlayer = null
var _model_root: Node3D = null
var _bot_gun_node: Node3D = null
var _bot_gun_muzzle: Marker3D = null
var _bot_gun_base_pos: Vector3 = Vector3.ZERO
var _bot_gun_base_rot: Vector3 = Vector3.ZERO
var _bot_gun_base_scale: Vector3 = Vector3.ONE
var _gun_recoil: float = 0.0
var _seated_vehicle: VehicleController = null
var _seat_idx: int = -1
var _veh_scan_timer: float = 0.8
var spawn_pos: Vector3 = Vector3.ZERO
var gravity: float = 20.0
var home: Vector3 = Vector3.INF
var city: City = null
var speed_mult: float = 1.0
var _variant: int = 0 # رقم الصنف في BotClass
var head_height: float = 1.34 # ارتفاع بداية الرأس للإصابة الرأسية
var damage_mult: float = 1.0
var advance_dist: float = 22.0
var retreat_dist: float = 6.5
var fire_range: float = 42.0
var _cadence_mult: float = 1.0
var _burst := Vector2i(2, 3)
var _mag: int = 12
var _base_scale: float = 1.0
var _far := false
var _lod_timer := 0.0
var _move_vel := Vector2.ZERO
var _model_name := "soldier"
var _locomotion := ""
var _anim_hold := 0.0
var _thinking := false
var _sep := Vector2.ZERO
var _sep_timer := 0.0
var _route: Array[Vector3] = []
var _on_route: bool = false
var _hp_label: Label3D = null
var _brain: BotBrain = null
var _aim_target: Node3D = null
var _aim_ready_at: int = 0
var _last_aim_at: int = 0
var _knock_timer: float = 0.0
var _los_value := false
var _los_target: Node3D = null
var _los_next_ms := 0
var _hit_anim := 0.0
var _door_timer := 0.0
var _progress_timer := 0.0
var _progress_pos := Vector3.ZERO
var _unstick_time := 0.0
var _unstick_dir := Vector3.ZERO

func _ready() -> void:
	add_to_group("bots")
	add_to_group("combatants")
	if is_zombie:
		add_to_group("zombies")
		team = "zombie"
	_apply_class(network_variant_override)
	hp = max_hp
	spawn_pos = global_position
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.01
	_setup_collider_and_model()
	ModelUtils.set_view_range(self, 130.0)
	_dress_up()
	_brain = BotBrain.new()
	add_child(_brain)
	_pick_new_patrol()
	GameState.noise_emitted.connect(_on_noise_heard)

func set_network_remote(value: bool) -> void:
	_network_remote = value
	set_physics_process(not value)
	set_process(value)

func get_network_snapshot() -> Dictionary:
	var moving := _move_vel.length() > 0.45
	return {
		"id": net_id,
		"pos": global_position,
		"yaw": rotation.y,
		"hp": hp,
		"max_hp": max_hp,
		"team": team,
		"name": display_name,
		"dead": is_dead,
		"zombie": is_zombie,
		"class_idx": _variant,
		"moving": moving,
		"crouching": is_crouching,
		"seated_vehicle": int(_seated_vehicle.get_meta("net_id", -1)) if _seated_vehicle != null and is_instance_valid(_seated_vehicle) else -1
	}

func apply_network_snapshot(snapshot: Dictionary) -> void:
	var p: Variant = snapshot.get("pos", global_position)
	if typeof(p) != TYPE_VECTOR3:
		return
	_net_target_pos = p
	_net_target_yaw = float(snapshot.get("yaw", rotation.y))
	max_hp = clampi(int(snapshot.get("max_hp", max_hp)), 1, 500)
	_net_target_hp = clampi(int(snapshot.get("hp", hp)), 0, max_hp)
	_net_target_dead = bool(snapshot.get("dead", false))
	team = str(snapshot.get("team", team))
	display_name = str(snapshot.get("name", display_name))
	if _net_target_dead and not is_dead:
		is_dead = true
		hp = 0
		collision_layer = 0
		if _anim_player:
			_play_anim("Death")
	elif not _net_target_dead and is_dead:
		is_dead = false
		hp = maxi(1, _net_target_hp)
		collision_layer = 2
		if _model_root:
			_model_root.rotation.x = 0.0
		_play_anim("Idle_Gun")
	hp = _net_target_hp
	if bool(snapshot.get("zombie", is_zombie)) != is_zombie:
		is_zombie = bool(snapshot.get("zombie", is_zombie))
	if bool(snapshot.get("crouching", false)) != is_crouching:
		is_crouching = bool(snapshot.get("crouching", false))
	if _hp_label:
		_update_hp_label()

func _process(delta: float) -> void:
	if not _network_remote:
		return
	var share := clampf(13.0 * delta, 0.0, 1.0)
	var distance := global_position.distance_to(_net_target_pos)
	global_position = _net_target_pos if distance > 18.0 else global_position.lerp(_net_target_pos, share)
	rotation.y = lerp_angle(rotation.y, _net_target_yaw, share)
	if is_dead:
		return
	var moving := distance > 0.12
	if moving:
		_play_anim("Run" if distance > 0.75 else "Walk")
	else:
		_play_anim("Idle_Gun")

func _apply_class(forced_variant: int = -1) -> void:
	var class_count: int = BotClass.ZOMBIES.size() if is_zombie else BotClass.SOLDIERS.size()
	_variant = clampi(forced_variant, 0, class_count - 1) if forced_variant >= 0 else (BotClass.next_zombie() if is_zombie else BotClass.next_soldier())
	var c: Dictionary = BotClass.ZOMBIES[_variant] if is_zombie else BotClass.SOLDIERS[_variant]
	var base_hp: int = 100 + (GameState.zombie_wave - 1) * 18 if is_zombie else 85
	max_hp = int(base_hp * float(c["hp"]))
	speed_mult = c["speed"]
	damage_mult = c["damage"]
	if GameState.is_multiplayer and net_id >= 0:
		var appearance_rng := RandomNumberGenerator.new()
		appearance_rng.seed = int(GameState.multiplayer_world_seed) + net_id * 104729 + 0xB07
		_base_scale = float(c["scale"]) * appearance_rng.randf_range(0.96, 1.04)
	else:
		_base_scale = float(c["scale"]) * randf_range(0.96, 1.04)
	head_height = 1.34 * _base_scale
	if is_zombie and _variant == 3:
		head_height = 0.6
	if not is_zombie:
		_cadence_mult = c["cadence"]
		_burst = c["burst"]
		_mag = c["mag"]
		_shots_in_mag = _mag
		advance_dist = c["advance"]
		retreat_dist = c["retreat"]
		fire_range = c["range"]

# لافتة الاسم والصنف وشريط الصحة
func _dress_up() -> void:
	if is_zombie:
		return
	_hp_label = Label3D.new()
	_hp_label.position = Vector3(0, 2.5 * _base_scale, 0)
	_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_label.font_size = 40
	_hp_label.pixel_size = 0.005
	_hp_label.modulate = GameState.get_team_color(team)
	_hp_label.visibility_range_end = 35.0
	add_child(_hp_label)
	_update_hp_label()

func _update_hp_label() -> void:
	if _hp_label == null:
		return
	var bars := clampi(int(ceil(8.0 * hp / maxf(1.0, max_hp))), 0, 8)
	_hp_label.text = "%s · %s\n%s" % [display_name, BotClass.SOLDIERS[_variant]["name"], "▮".repeat(bars)]
	_hp_label.visible = hp > 0

# في المدينة: طريق إلى داخل مبنى ثم الطابق الأول ثم العودة
func _pick_city_patrol() -> void:
	if _route.is_empty():
		var buildings: Array = get_tree().get_nodes_in_group("enterable")
		buildings = buildings.filter(func(n): return city != null and city.is_ancestor_of(n) and not n.is_queued_for_deletion())
		if buildings.is_empty():
			_patrol_target = home + Vector3(randf_range(-10, 10), 0, randf_range(-60, 60))
			_on_route = false
			return
		var b := buildings.pick_random() as EnterableBuilding
		var path := b.patrol_path()
		# الوصول عبر الشارع الأوسط ثم الزقاق أمام الباب
		_route.append(Vector3(home.x, 0, path[0].z))
		_route.append_array(path)
		for i in range(path.size() - 2, -1, -1):
			_route.append(path[i])
		_route.append(Vector3(home.x, 0, path[0].z))
	_patrol_target = _route.pop_front()
	_patrol_timer = 12.0
	_on_route = true

func _setup_collider_and_model() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var girth := clampf(_base_scale, 0.9, 1.15)
	cap.radius = 0.44 * girth
	var tall := 1.0 if (is_zombie and _variant == 3) else 1.82 * _base_scale
	cap.height = tall
	col.shape = cap
	col.position = Vector3(0, tall * 0.5, 0)
	add_child(col)

	_model_root = Node3D.new()
	add_child(_model_root)
	var mpath := _pick_model_path()
	if ResourceLoader.exists(mpath):
		var scene: PackedScene = ModelUtils.load_scene(mpath)
		if scene:
			var inst := scene.instantiate() as Node3D
			if inst:
				var desired_h := 1.88 if is_zombie else 1.82
				ModelUtils.fit_to_height(inst, desired_h, true)
				inst.rotation_degrees = Vector3(0, 180, 0)
				_model_root.add_child(inst)
				_anim_player = _find_anim_player(inst)
				_loop_movement_anims()
				_tint_model(inst)
	_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")

	_model_root.scale = Vector3.ONE * _base_scale
	if not is_zombie:
		_attach_gun()

	# Overhead team dot indicator for fast 4-squad friend/foe readability
	var dot := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.11
	sph.height = 0.22
	sph.radial_segments = 8
	sph.rings = 4
	dot.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GameState.get_team_color(team)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	dot.material_override = mat
	dot.position = Vector3(0, 1.15 if (is_zombie and _variant == 3) else 2.22 * _base_scale, 0)
	add_child(dot)

func _pick_model_path() -> String:
	if is_zombie:
		return "res://assets/models/zombies/zombie.glb"
	# الأزرق والأصفر قوات خاصة، والأحمر والأخضر جنود، مع تنويع داخل الفرقة
	var swat := team == "blue" or team == "yellow"
	if _variant == 1 or _variant == 5:
		swat = not swat
	_model_name = "swat" if swat else "soldier"
	return "res://assets/models/characters/%s.glb" % _model_name

# لون الزي يميز الفرقة والصنف، ولون الزومبي يميز نوعه
func _tint_model(inst: Node3D) -> void:
	var uniform := GameState.get_team_color(team).darkened(0.35)
	if _variant == 3:
		uniform = uniform.lerp(Color(0.30, 0.34, 0.18), 0.55)
	var skin: Color = [Color(0.80, 0.60, 0.45), Color(0.66, 0.47, 0.33), Color(0.54, 0.37, 0.25)].pick_random()
	var rot: Color = [Color(0.95, 1.0, 0.92), Color(1.0, 0.68, 0.60), Color(0.62, 0.80, 0.58), Color(0.68, 0.70, 0.82)][_variant % 4]
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in range(mi.mesh.get_surface_count()):
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null:
				continue
			if is_zombie:
				mi.set_surface_override_material(i, Civilian._tinted(src, rot))
			elif src.resource_name == "Swat":
				mi.set_surface_override_material(i, Civilian._tinted(src, uniform))
			elif src.resource_name == "Skin":
				mi.set_surface_override_material(i, Civilian._tinted(src, skin))
			elif _variant == 5 and (src.resource_name == "Black" or src.resource_name == "Swat_Black"):
				mi.set_surface_override_material(i, Civilian._tinted(src, Color(0.45, 0.33, 0.08)))

func _attach_gun() -> void:
	if _model_root == null or is_zombie or _variant < 0 or _variant >= BotClass.GUNS.size():
		return
	var info: Array = BotClass.GUNS[_variant]
	var path := "res://assets/models/weapons/%s.glb" % str(info[0])
	if not ResourceLoader.exists(path):
		push_warning("تعذر العثور على مجسم سلاح الروبوت: " + path)
		return
	var packed := ModelUtils.load_scene(path)
	if packed == null:
		push_warning("تعذر تحميل مجسم سلاح الروبوت: " + path)
		return
	var gun := packed.instantiate() as Node3D
	if gun == null:
		return
	var box := ModelUtils.compute_local_aabb(gun)
	var size := float(info[1]) / maxf(0.001, box.size.x)
	var skeletons := _model_root.find_children("*", "Skeleton3D", true, false)
	var skeleton: Skeleton3D = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	var bone := -1
	if skeleton != null:
		for bone_name in ["Wrist.R", "Wrist_R", "Hand.R", "Hand_R", "LowerArm.R", "LowerArm_R"]:
			bone = skeleton.find_bone(str(bone_name))
			if bone >= 0:
				break
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	# طرف الفوهة الفعلي في مجسمات weapons/*.glb يقع على المحور +X من الصندوق المحلي.
	muzzle.position = Vector3(box.position.x + box.size.x, box.position.y + box.size.y * 0.55, box.position.z + box.size.z * 0.5)
	gun.add_child(muzzle)
	_bot_gun_muzzle = muzzle
	if skeleton != null and bone >= 0:
		var hand := BoneAttachment3D.new()
		hand.name = "VisibleWeaponAttachment"
		hand.bone_name = skeleton.get_bone_name(bone)
		skeleton.add_child(hand)
		var holder := Node3D.new()
		holder.name = "VisibleWeapon"
		holder.transform = ModelUtils.grip_transform(BotClass.grip(_model_name), size)
		hand.add_child(holder)
		holder.add_child(gun)
		_bot_gun_node = holder
	else:
		# لا نُسقط السلاح بصمت إذا اختلف اسم العظمة في ملف GLB.
		_model_root.add_child(gun)
		gun.position = Vector3(0.28, 1.18, -0.22)
		gun.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		gun.scale = Vector3.ONE * size
		_bot_gun_node = gun
		push_warning("لم تُعثر عظمة اليد في مجسم الروبوت %s؛ استُخدم موضع حمل احتياطي." % _model_name)
	_bot_gun_base_pos = _bot_gun_node.position
	_bot_gun_base_rot = _bot_gun_node.rotation
	_bot_gun_base_scale = _bot_gun_node.scale

func _on_noise_heard(pos: Vector3, radius: float, source_team: String) -> void:
	if is_dead or source_team == team or _seated_vehicle != null:
		return
	var listen_mult: float = 1.25 if is_zombie else float([0.80, 0.95, 1.15][clampi(GameState.difficulty, 0, 2)])
	if global_position.distance_to(pos) <= radius * listen_mult:
		_investigate_pos = Vector3(pos.x, global_position.y, pos.z)
		_investigate_timer = randf_range(3.2, 5.8)
		_target_scan_timer = 0.0

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

func _loop_movement_anims() -> void:
	if _anim_player == null:
		return
	for n in _anim_player.get_animation_list():
		var low := n.to_lower()
		if low.contains("idle") or low.contains("walk") or low.contains("run") or low.contains("bite") or low.contains("crawl"):
			_anim_player.get_animation(n).loop_mode = Animation.LOOP_LINEAR

func _play_anim(partial: String) -> void:
	if _anim_player == null:
		return
	# لا تقطع حركة التأثر بالإصابة قبل أن تظهر
	if _hit_anim > 0.0 and partial != "Death" and not partial.begins_with("Hit"):
		return
	if _thinking and (partial == "Walk" or partial == "Idle_Gun"):
		return
	if is_zombie and _variant == 3 and partial.begins_with("Zombie"):
		partial = "ZombieCrawl"
	var target := ""
	for n in _anim_player.get_animation_list():
		if n == partial or n.ends_with("|" + partial):
			target = n
			break
	for n in _anim_player.get_animation_list() if target == "" else PackedStringArray():
		if n.to_lower().ends_with(partial.to_lower()) or n.to_lower().contains(partial.to_lower()):
			target = n
			break
	if target != "" and _anim_player.current_animation != target:
		_anim_player.play(target, 0.2)

func _smooth_turn_toward(dir: Vector3, delta: float, rate: float = 6.5) -> void:
	if dir.length_squared() < 0.002:
		return
	var desired_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, delta * rate))

func _get_detection_range_for(n: Node3D) -> float:
	var base: float = 68.0 if is_zombie else float([58.0, 66.0, 76.0][clampi(GameState.difficulty, 0, 2)])
	if GameState.time_of_day == 2:
		base *= 0.72
	match GameState.weather:
		1: base *= 0.62
		2: base *= 0.56
		3: base *= 0.84
	if "is_crouching" in n and n.is_crouching:
		base *= 0.55
	if "is_hidden" in n and n.is_hidden:
		base *= 0.44
	if "is_sprinting" in n and n.is_sprinting:
		base *= 1.15
	return base

func force_eject_from_vehicle(exit_pos: Vector3) -> void:
	_seated_vehicle = null
	_seat_idx = -1
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	if _model_root:
		_model_root.position.y = 0.0
		_model_root.scale = Vector3.ONE * _base_scale
	global_position = exit_pos
	_pick_new_patrol()

func _leave_vehicle_safely() -> void:
	if _seated_vehicle == null:
		return
	var v: VehicleController = _seated_vehicle
	var exit_p: Vector3 = v.exit_seat(self) if is_instance_valid(v) else global_position
	_seated_vehicle = null
	_seat_idx = -1
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	if _model_root:
		_model_root.position.y = 0.0
		_model_root.scale = Vector3.ONE * _base_scale
	global_position = exit_p
	_play_anim("Idle_Gun")

func _find_friendly_vehicle_to_board() -> VehicleController:
	if home != Vector3.INF:
		return null
	if is_zombie or team != GameState.player_team:
		return null
	var best_v: VehicleController = null
	var best_d := 16.0
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v is VehicleController and is_instance_valid(v) and not v.is_destroyed:
			if v.has_friendly_driver(team) and v.get_free_passenger_seat() != -1:
				var d := global_position.distance_to(v.global_position)
				if d < best_d:
					best_d = d
					best_v = v
	return best_v

func _update_lod(delta: float) -> void:
	_lod_timer -= delta
	if _lod_timer > 0.0:
		return
	_lod_timer = randf_range(0.4, 0.6)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(global_position)
	_far = d > 70.0
	if _anim_player:
		_anim_player.active = d < 110.0

func _physics_process(delta: float) -> void:
	if GameState.is_multiplayer and not multiplayer.is_server():
		return
	if _knock_timer > 0.0:
		_move_vel = Vector2.ZERO
		_knock_timer -= delta
		velocity.y -= gravity * delta
		if is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
		move_and_slide()
		if _knock_timer <= 0.0 and not is_dead and _model_root:
			_model_root.rotation.x = 0.0
		return
	_update_lod(delta)
	if is_dead:
		if _seated_vehicle != null:
			_leave_vehicle_safely()
		if not is_zombie:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				respawn()
		return

	# Handle riding inside a friendly vehicle (up to 4 seats per vehicle!)
	if _seated_vehicle != null:
		if not is_instance_valid(_seated_vehicle) or _seated_vehicle.is_destroyed:
			_leave_vehicle_safely()
			return
		var drv := _seated_vehicle.get_driver()
		if drv == null or not is_instance_valid(drv) or ("team" in drv and str(drv.team) != team):
			_leave_vehicle_safely()
			return
		collision_layer = 0
		collision_mask = 0
		velocity = Vector3.ZERO
		if _model_root:
			_model_root.position.y = -0.32
			_model_root.scale = Vector3(0.95, 0.78, 0.95) * _base_scale
		_play_anim("Idle_Gun")
		# Allow passengers to calmly shoot nearby enemies while riding
		_target_scan_timer -= delta
		if _target_scan_timer <= 0.0 or _target_lost():
			_cached_target = _find_nearest_enemy()
			_target_scan_timer = 0.45
		if _cached_target != null and _sees(_cached_target):
			var td := _cached_target.global_position - global_position
			td.y = 0.0
			_smooth_turn_toward(td.normalized(), delta, 5.0)
			_fire_timer -= delta
			if td.length() < 36.0 and _fire_timer <= 0.0:
				_fire_timer = float([1.7, 1.25, 0.9][clampi(GameState.difficulty, 0, 2)])
				_bot_shoot(_cached_target)
		return

	# Periodically check if player is driving a nearby vehicle with an open seat
	if not is_zombie and team == GameState.player_team:
		_veh_scan_timer -= delta
		if _veh_scan_timer <= 0.0:
			_veh_scan_timer = 0.85
			var v_to_board := _find_friendly_vehicle_to_board()
			if v_to_board != null:
				var dist_v := global_position.distance_to(v_to_board.global_position)
				if dist_v <= 5.5:
					var seat := v_to_board.try_enter_passenger(self)
					if seat != -1:
						_seated_vehicle = v_to_board
						_seat_idx = seat
						collision_layer = 0
						collision_mask = 0
						velocity = Vector3.ZERO
						return
				else:
					var to_v := (v_to_board.global_position - global_position)
					to_v.y = 0.0
					if to_v.length() > 0.2:
						to_v = to_v.normalized()
						_smooth_turn_toward(to_v, delta, 7.0)
						velocity.x = to_v.x * 4.4
						velocity.z = to_v.z * 4.4
						_play_anim("Run")
						if not is_on_floor():
							velocity.y -= gravity * delta
						move_and_slide()
						return

	if not is_on_floor():
		velocity.y -= gravity * delta

	if _hit_anim > 0.0:
		_hit_anim -= delta
	if _stuck_timer > 0.0:
		_stuck_timer -= delta
	if _wall_bump_cd > 0.0:
		_wall_bump_cd -= delta
	if _investigate_timer > 0.0:
		_investigate_timer -= delta
	if _last_seen_timer > 0.0:
		_last_seen_timer -= delta
	if _combat_pause_timer > 0.0:
		_combat_pause_timer -= delta
	if _cover_scan_cd > 0.0:
		_cover_scan_cd -= delta
	if _cover_timer > 0.0:
		_cover_timer -= delta
		if _cover_timer <= 0.0:
			_has_cover = false
	if _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_shots_in_mag = _mag
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(3.5, 6.0)
		_strafe_dir = -1.0 if randf() < 0.5 else 1.0
		if not is_zombie and randf() < 0.45:
			_combat_pause_timer = randf_range(0.8, 1.8)

	_target_scan_timer -= delta
	if _target_scan_timer <= 0.0 or _target_lost():
		_cached_target = _choose_target()
		_target_scan_timer = 0.7 if _far else (0.22 if not is_zombie else 0.18)
	var target := _cached_target
	_thinking = not is_zombie

	# Calm, natural speeds (no manic nonstop sprinting)
	var diff_speed: float = [2.8, 3.4, 4.0][clampi(GameState.difficulty, 0, 2)]
	var move_spd: float = (3.4 + minf(GameState.zombie_wave * 0.18, 1.4)) if is_zombie else diff_speed
	move_spd *= speed_mult

	if target != null:
		var has_los := _sees(target)
		var to_t := target.global_position - global_position
		var dist := Vector2(to_t.x, to_t.z).length()
		var dir := Vector3(to_t.x, 0.0, to_t.z).normalized()

		if has_los:
			_last_seen_pos = target.global_position
			_last_seen_timer = 3.0

		_smooth_turn_toward(dir, delta, 5.5)

		var move_dir := dir
		move_dir = _avoid_wall_ahead(move_dir)

		if is_zombie:
			is_crouching = false
			_groan_timer -= delta
			if _groan_timer <= 0.0:
				_groan_timer = randf_range(6.0, 11.0)
				AudioManager.play_3d("zombie_groan", global_position, -13.0, randf_range(0.86, 1.12))
			var can_bite := dist <= 1.85 and absf(to_t.y) < 1.6 and has_los
			if dist > 1.85:
				velocity.x = move_dir.x * move_spd
				velocity.z = move_dir.z * move_spd
				_play_anim("ZombieWalk" if dist > 9.0 else "ZombieRun")
			elif not can_bite:
				velocity.x = 0.0
				velocity.z = 0.0
				_play_anim("ZombieIdle")
			else:
				velocity.x = 0.0
				velocity.z = 0.0
				_play_anim("ZombieBite")
				_fire_timer -= delta
				if _fire_timer <= 0.0:
					_fire_timer = 1.15
					if target.has_method("take_damage"):
						target.take_damage(int((14 + (GameState.zombie_wave - 1) * 2) * damage_mult), self)
		else:
			# Tactical SFG2-style cover seeking when hurt, reloading, or mid-range firefight
			var need_cover: bool = (_reload_timer > 0.0) or (hp < int(max_hp * 0.55)) or (has_los and dist > 10.0 and dist < maxf(34.0, advance_dist) and randf() < 0.015)
			if need_cover and not _has_cover and _cover_scan_cd <= 0.0:
				_cover_scan_cd = 2.6
				_try_pick_cover(target)

			if _has_cover:
				var to_cov: Vector3 = _cover_pos - global_position
				to_cov.y = 0.0
				if to_cov.length() > 1.1:
					var cdir := _avoid_wall_ahead(to_cov.normalized())
					velocity.x = cdir.x * (move_spd * 1.05)
					velocity.z = cdir.z * (move_spd * 1.05)
					is_crouching = false
					_play_anim("Walk")
				else:
					# Hold behind cover and crouch down to reload/peek
					velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
					velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
					is_crouching = _reload_timer > 0.0 or _fire_timer > 0.45
					_play_anim("Idle_Gun")
			elif dist > _engage_dist() or not has_los:
				is_crouching = false
				velocity.x = move_dir.x * move_spd
				velocity.z = move_dir.z * move_spd
				_play_anim("Walk")
			elif dist < retreat_dist:
				is_crouching = false
				velocity.x = -move_dir.x * (move_spd * 0.48)
				velocity.z = -move_dir.z * (move_spd * 0.48)
				_play_anim("Idle_Gun")
			elif _combat_pause_timer > 0.0:
				# Crouch slightly while taking calm aimed burst shots
				is_crouching = true
				velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
				_play_anim("Idle_Gun")
			else:
				is_crouching = false
				var right := _avoid_wall_ahead(dir.cross(Vector3.UP).normalized() * _strafe_dir)
				velocity.x = right.x * (move_spd * 0.38)
				velocity.z = right.z * (move_spd * 0.38)
				_play_anim("Walk")

			# Burst-fire + realistic reload cycle
			_fire_timer -= delta
			if has_los and _reload_timer <= 0.0 and _fire_timer <= 0.0 and _can_fire_at(target):
				if _shots_in_mag <= 0:
					_reload_timer = 1.9
					_burst_left = 0
					is_crouching = true
					AudioManager.play_3d("reload_rifle", global_position, -14.0, 1.0)
				else:
					if _burst_left <= 0:
						_burst_left = randi_range(_burst.x, _burst.y)
					_burst_left -= 1
					_shots_in_mag -= 1
					_bot_shoot(target)
					if _burst_left > 0:
						_fire_timer = 0.16 # Rapid burst inside volley
					else:
						var cadence: float = [1.55, 1.10, 0.78][clampi(GameState.difficulty, 0, 2)]
						_fire_timer = cadence * _cadence_mult + randf_range(0.10, 0.45)
	elif _investigate_timer > 0.0 or _last_seen_timer > 0.0:
		is_crouching = false
		var goal := _last_seen_pos if _last_seen_timer > 0.0 else _investigate_pos
		var idir := goal - global_position
		idir.y = 0.0
		if idir.length() > 2.4:
			idir = idir.normalized()
			_smooth_turn_toward(idir, delta, 6.0)
			velocity.x = idir.x * (move_spd * 0.72)
			velocity.z = idir.z * (move_spd * 0.72)
			_play_anim("ZombieWalk" if is_zombie else "Walk")
		else:
			_investigate_timer = 0.0
			_last_seen_timer = 0.0
			velocity.x = 0.0
			velocity.z = 0.0
			_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")
	else:
		# Calm patrol with natural idle pauses
		is_crouching = false
		if _patrol_pause_timer > 0.0:
			_patrol_pause_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")
		else:
			_patrol_timer -= delta
			var hit_wall := is_on_wall() and _wall_bump_cd <= 0.0
			if _on_route:
				hit_wall = false
				if _patrol_timer <= 0.0:
					_route.clear() # علق: اختر طريقاً آخر
			if _patrol_timer <= 0.0 or global_position.distance_to(_patrol_target) < (0.8 if _on_route else 2.2) or hit_wall:
				if hit_wall:
					_wall_bump_cd = 1.6
				_patrol_pause_timer = 0.0 if _on_route else randf_range(1.6, 3.8)
				_pick_new_patrol()
				velocity.x = 0.0
				velocity.z = 0.0
				_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")
			else:
				var pdir := (_patrol_target - global_position)
				pdir.y = 0.0
				if pdir.length() > 0.6:
					pdir = pdir.normalized()
					_smooth_turn_toward(pdir, delta, 5.2)
					velocity.x = pdir.x * (move_spd * 0.56)
					velocity.z = pdir.z * (move_spd * 0.56)
					_play_anim("ZombieWalk" if is_zombie else "Walk")
				else:
					velocity.x = 0.0
					velocity.z = 0.0
					_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")

	_brain.think(delta, target, move_spd)

	# Speed-synced foot animation & relative gun recoil recovery
	_gun_recoil = lerpf(_gun_recoil, 0.0, minf(1.0, delta * 14.0))
	if _bot_gun_node != null and is_instance_valid(_bot_gun_node):
		var kick_scale := _bot_gun_base_scale.x
		_bot_gun_node.position = _bot_gun_base_pos + Vector3(-0.04 * kick_scale * _gun_recoil, 0.015 * kick_scale * _gun_recoil, 0.0)
		_bot_gun_node.rotation = _bot_gun_base_rot + Vector3(0.0, 0.0, _gun_recoil * 0.12)
	if _anim_player and _seated_vehicle == null:
		var hspd: float = Vector2(velocity.x, velocity.z).length()
		_anim_player.speed_scale = clampf(hspd / 3.1, 0.72, 1.32) if hspd > 0.25 else 1.0
		_lod_timer -= delta
		if _lod_timer <= 0.0:
			_lod_timer = 0.5
			var cam := get_viewport().get_camera_3d()
			_far = cam != null and cam.global_position.distance_to(global_position) > 140.0
		if _far:
			_anim_player.speed_scale = 0.0

	# Smooth visual crouch height (when NOT seated in a vehicle)
	if _model_root and _seated_vehicle == null:
		var target_my: float = -0.22 if is_crouching else 0.0
		var target_sy: float = (0.88 if is_crouching else 1.0) * _base_scale
		_model_root.position.y = lerpf(_model_root.position.y, target_my, minf(1.0, delta * 9.0))
		_model_root.scale.y = lerpf(_model_root.scale.y, target_sy, minf(1.0, delta * 9.0))

	_thinking = false
	_unstick(delta)
	_smooth_velocity(delta, target == null)
	_brain.finalize(delta)
	if not is_zombie:
		_update_locomotion(delta, target != null or _last_seen_timer > 0.0)
	move_and_slide()
	_apply_slide_collision_physics(delta)
	_door_timer -= delta
	if _door_timer <= 0.0:
		_door_timer = 0.25
		_try_open_nearby_door()

# تسارع وتباطؤ تدريجي، والجسم يلتفت باتجاه المشي عند عدم وجود هدف
func _smooth_velocity(delta: float, face_move: bool) -> void:
	var accel := 11.0 if is_zombie else 8.0
	_sep_timer -= delta
	if _sep_timer <= 0.0:
		_sep_timer = 0.2
		_sep = Vector2.ZERO
		for n in get_tree().get_nodes_in_group("bots"):
			var mate := n as BotAI
			if mate == null or mate == self or mate.is_dead or mate.team != team:
				continue
			var away := Vector2(global_position.x - mate.global_position.x, global_position.z - mate.global_position.z)
			var gap := away.length()
			if gap > 0.05 and gap < 1.8:
				_sep += away / gap * (1.8 - gap)
	_move_vel = _move_vel.move_toward(Vector2(velocity.x, velocity.z) + _sep, accel * delta)
	velocity.x = _move_vel.x
	velocity.z = _move_vel.y
	if face_move and _move_vel.length() > 0.6:
		_smooth_turn_toward(Vector3(_move_vel.x, 0.0, _move_vel.y).normalized(), delta, 5.0)

# إذا أراد الحركة ولم يتقدم: يتنحى جانباً لحظة
func _unstick(delta: float) -> void:
	var wanted := Vector3(velocity.x, 0.0, velocity.z)
	if _unstick_time > 0.0:
		_unstick_time -= delta
		velocity.x = _unstick_dir.x
		velocity.z = _unstick_dir.z
		return
	_progress_timer += delta
	if _progress_timer < 0.8:
		return
	_progress_timer = 0.0
	if wanted.length() > 1.2 and global_position.distance_to(_progress_pos) < 0.25:
		_stuck_steer = -_stuck_steer
		_unstick_dir = wanted.cross(Vector3.UP).normalized() * _stuck_steer * wanted.length()
		_unstick_time = 0.6
	_progress_pos = global_position

func _avoid_wall_ahead(desired_dir: Vector3) -> Vector3:
	if desired_dir.length_squared() < 0.01:
		return desired_dir
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.0, 0)
	var fwd_ray := PhysicsRayQueryParameters3D.create(origin, origin + desired_dir * 2.1)
	fwd_ray.collision_mask = 1
	fwd_ray.exclude = [self]
	var hit := space.intersect_ray(fwd_ray)
	if hit.is_empty():
		return desired_dir
	var n: Vector3 = hit["normal"]
	n.y = 0.0
	if n.length_squared() < 0.001:
		return desired_dir
	n = n.normalized()
	# Slide cleanly along the wall tangent instead of bashing into it!
	var slide_dir := desired_dir.slide(n)
	slide_dir.y = 0.0
	if slide_dir.length_squared() > 0.04:
		return slide_dir.normalized()
	var side_dir := n.cross(Vector3.UP).normalized() * _stuck_steer
	return side_dir

func _try_pick_cover(threat: Node3D) -> void:
	if threat == null or not is_instance_valid(threat):
		return
	var space := get_world_3d().direct_space_state
	var away: Vector3 = global_position - threat.global_position
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3.FORWARD
	away = away.normalized()
	var best_pos := Vector3.ZERO
	var best_dist := INF
	# Cast 8 short probes to find a nearby wall/crate surface to tuck behind
	for i in range(8):
		var ang: float = (TAU * float(i)) / 8.0
		var pdir := Vector3(cos(ang), 0.0, sin(ang))
		var origin := global_position + Vector3(0, 0.9, 0)
		var rq := PhysicsRayQueryParameters3D.create(origin, origin + pdir * 10.5)
		rq.collision_mask = 1
		rq.exclude = [self]
		var hit := space.intersect_ray(rq)
		if hit.is_empty():
			continue
		var hit_p: Vector3 = hit["position"]
		var candidate: Vector3 = hit_p + away * 1.15
		candidate.y = global_position.y
		var d := global_position.distance_to(candidate)
		if d < 1.8 or d > best_dist:
			continue
		# Confirm the cover spot actually blocks the threat's line of sight
		var blk := PhysicsRayQueryParameters3D.create(candidate + Vector3(0, 1.0, 0), threat.global_position + Vector3(0, 1.3, 0))
		blk.collision_mask = 1
		blk.exclude = [self]
		if not space.intersect_ray(blk).is_empty():
			best_dist = d
			best_pos = candidate
	if best_dist < INF:
		_cover_pos = best_pos
		_has_cover = true
		_cover_timer = randf_range(3.5, 6.0)

func _apply_slide_collision_physics(delta: float) -> void:
	var col_count: int = get_slide_collision_count()
	for i in range(col_count):
		var col := get_slide_collision(i)
		if col == null:
			continue
		var n := col.get_normal()
		var other := col.get_collider()
		if absf(n.y) < 0.45:
			# Solid bump against another character (player or bot) — gentle physical push separation
			if other is CharacterBody3D and other != self:
				var push_dir := Vector3(n.x, 0.0, n.z)
				if push_dir.length_squared() > 0.01:
					push_dir = push_dir.normalized()
					velocity.x += push_dir.x * 2.2 * delta * 6.0
					velocity.z += push_dir.z * 2.2 * delta * 6.0
			else:
				# Real wall bump: slide velocity along the wall tangent and pick side turn
				if _stuck_timer <= 0.0:
					var right_side := Vector3(-n.z, 0.0, n.x)
					_stuck_steer = 1.0 if velocity.dot(right_side) >= 0.0 else -1.0
					_stuck_timer = 1.1

func _spawn_bot_tracer(start_p: Vector3, end_p: Vector3) -> void:
	if not _far:
		Fx.tracer(get_tree(), start_p, end_p)

func _has_line_of_sight(target: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.45, 0)
	var dest_h := 0.85 if ("is_crouching" in target and target.is_crouching) else 1.25
	var dest := target.global_position + Vector3(0, dest_h, 0)
	var q := PhysicsRayQueryParameters3D.create(origin, dest)
	q.collision_mask = 1
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	return hit.is_empty()

func _pick_new_patrol() -> void:
	_patrol_timer = randf_range(4.5, 8.5)
	if home != Vector3.INF:
		_pick_city_patrol()
		return
	var best_e: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("combatants"):
		if n == self or not (n is Node3D):
			continue
		if "is_dead" in n and n.is_dead:
			continue
		if "team" in n and n.team == team:
			continue
		var dd := global_position.distance_to(n.global_position)
		if dd < best_d:
			best_d = dd
			best_e = n
	if GameState.game_mode == GameState.GameMode.DOMINATION and randf() < 0.65:
		var zone_x: float = [-28.0, 0.0, 28.0][randi() % 3]
		_patrol_target = Vector3(zone_x + randf_range(-3.0, 3.0), global_position.y, randf_range(-3.0, 3.0))
		_patrol_timer = 14.0
		return
	if best_e != null and randf() < 0.78:
		# Advance tactically toward enemy squad area with flanking offset
		_patrol_target = best_e.global_position + Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))
	else:
		# Roam toward town crossroads where firefights break out
		_patrol_target = Vector3(randf_range(-28.0, 28.0), 0.0, randf_range(-28.0, 28.0))
	_patrol_target.y = global_position.y

# فقد الهدف: كان موجوداً ثم حُذف أو مات
func _target_lost() -> bool:
	if typeof(_cached_target) == TYPE_NIL:
		return false
	if not is_instance_valid(_cached_target):
		return true
	return "is_dead" in _cached_target and _cached_target.is_dead

func _sees(target: Node3D) -> bool:
	var now := Time.get_ticks_msec()
	if target != _los_target or now >= _los_next_ms:
		_los_target = target
		_los_next_ms = now + 150
		_los_value = _has_line_of_sight(target)
	return _los_value

# لا يبدّل هدفه كل لحظة: يغيّره فقط إذا ظهر عدو أقرب بوضوح أو اختفى الحالي
func _choose_target() -> Node3D:
	var found := _find_nearest_enemy()
	if _target_lost() or typeof(_cached_target) == TYPE_NIL or found == _cached_target:
		return found
	if not _sees(_cached_target):
		return found
	var keep := global_position.distance_to(_cached_target.global_position)
	if found != null and global_position.distance_to(found.global_position) < keep * 0.65:
		return found
	return _cached_target if keep < _get_detection_range_for(_cached_target) else found

# حركة الرجلين حسب اتجاه السير: أمام، خلف، يمين، يسار
func _update_locomotion(delta: float, alert: bool) -> void:
	_anim_hold -= delta
	if _anim_player == null or _hit_anim > 0.0:
		return
	var move := Vector3(velocity.x, 0.0, velocity.z)
	var speed := move.length()
	var want := "Idle_Gun_Pointing" if alert else "Idle_Gun"
	if speed > 0.35:
		var facing := global_transform.basis
		var ahead := move.dot(-facing.z)
		var side := move.dot(facing.x)
		if alert and ahead < -0.4 * speed:
			want = "Run_Back"
		elif alert and absf(side) > absf(ahead):
			want = "Run_Right" if side > 0.0 else "Run_Left"
		elif speed > 2.4:
			want = "Run_Shoot" if alert else "Run"
		else:
			want = "Walk"
	if want != _locomotion and _anim_hold <= 0.0:
		_locomotion = want
		_anim_hold = 0.25
	if _locomotion != "":
		_play_anim(_locomotion)
	if speed > 0.35 and _anim_player.speed_scale > 0.0:
		_anim_player.speed_scale = clampf(speed / (1.7 if _locomotion == "Walk" else 3.4), 0.7, 1.35)

func _find_nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_score := INF
	for n in get_tree().get_nodes_in_group("combatants"):
		if n == self or not (n is Node3D):
			continue
		if "is_dead" in n and n.is_dead:
			continue
		if "team" in n and n.team == team:
			continue
		var d := global_position.distance_to(n.global_position)
		var det_r := _get_detection_range_for(n)
		if d > det_r:
			continue
		var score := d - (3.5 if n.is_in_group("players") else 0.0)
		# فحص الرؤية مكلف: لا نجريه إلا لمن قد يصبح الهدف
		if score >= best_score:
			continue
		if d > 8.5 and not _has_line_of_sight(n):
			continue
		best_score = score
		best = n
	return best

# لا إطلاق عبر الجدران أو من بعيد جداً، مع زمن رد فعل عند أول رؤية
# أبعد مسافة يطلق منها هذا الصنف على الصعوبة الحالية
func _reach() -> float:
	var scale_by_level: float = [0.6, 0.75, 0.95][clampi(GameState.difficulty, 0, 2)]
	return fire_range * scale_by_level

# مسافة التقدم يجب أن تبقى داخل مدى الإطلاق حتى لا يقف دون فعل
func _engage_dist() -> float:
	return minf(advance_dist, _reach() - 3.0)

func _can_fire_at(target: Node3D) -> bool:
	var level := clampi(GameState.difficulty, 0, 2)
	var d := global_position.distance_to(target.global_position)
	if d > _reach() or not _has_line_of_sight(target):
		return false
	var now := Time.get_ticks_msec()
	if target != _aim_target or now - _last_aim_at > 5000:
		_aim_target = target
		_aim_ready_at = now + int([1300.0, 900.0, 550.0][level] + d * 12.0)
	_last_aim_at = now
	return now >= _aim_ready_at

func hit_by_vehicle(push: Vector3) -> void:
	velocity = push
	_knock_timer = 0.9
	if _model_root and not is_dead:
		_model_root.rotation.x = -1.35

func get_muzzle_position() -> Vector3:
	if _bot_gun_muzzle != null and is_instance_valid(_bot_gun_muzzle):
		return _bot_gun_muzzle.global_position
	return global_position + Vector3(0.0, 1.32, 0.0)

func play_muzzle_fx(origin: Vector3 = Vector3.INF) -> void:
	_gun_recoil = 1.0
	var fx_pos := get_muzzle_position() if origin == Vector3.INF else origin
	Fx.puff(get_tree(), fx_pos, 0.14, Color(1.0, 0.85, 0.35, 0.95), 0.055)

func _bot_shoot(target: Node3D) -> void:
	if not _can_fire_at(target):
		return
	# توجيه الروبوت نحو الهدف قبل الإطلاق وتشغيل حركة الرماية الفعلية.
	var aim_dir := target.global_position - global_position
	aim_dir.y = 0.0
	if aim_dir.length_squared() > 0.01:
		rotation.y = atan2(-aim_dir.x, -aim_dir.z)
	if not is_zombie and _seated_vehicle == null:
		var hspd := Vector2(velocity.x, velocity.z).length()
		_play_anim("Run_Shoot" if hspd > 1.2 else "Gun_Shoot")
	var chest_pos := global_position + Vector3(0.0, 1.32, 0.0)
	var shot_origin := get_muzzle_position()
	# منع اختراق الجدار إذا دخلت فوهة السلاح بداخله
	if get_world_3d() != null:
		var wall_q := PhysicsRayQueryParameters3D.create(chest_pos, shot_origin)
		wall_q.collision_mask = 1
		wall_q.exclude = [self]
		var wall_hit := get_world_3d().direct_space_state.intersect_ray(wall_q)
		if not wall_hit.is_empty():
			var hit_pos: Vector3 = wall_hit.get("position", chest_pos)
			var pull_dir := (shot_origin - chest_pos).normalized()
			shot_origin = hit_pos - pull_dir * 0.08
	AudioManager.play_3d("shot_rifle", shot_origin, -12.0, randf_range(0.92, 1.06))
	GameState.emit_noise(global_position, 26.0, team)
	var acc: float = [0.32, 0.48, 0.66][clampi(GameState.difficulty, 0, 2)]
	var aim_distance := global_position.distance_to(target.global_position)
	acc *= clampf(1.0 - (aim_distance - 8.0) / fire_range, 0.15, 1.0)
	if "is_crouching" in target and target.is_crouching:
		acc *= 0.80
	if "is_hidden" in target and target.is_hidden:
		acc *= 0.65
	if target is CharacterBody3D and Vector2(target.velocity.x, target.velocity.z).length() > 3.5:
		acc *= 0.82
	match GameState.weather:
		1: acc *= 0.72
		2: acc *= 0.78
		3: acc *= 0.88
	acc = clampf(acc, 0.03, 0.7)
	var hit := randf() <= acc
	if hit:
		var dmg: int = [6, 9, 12][clampi(GameState.difficulty, 0, 2)]
		dmg = int(roundf(dmg * damage_mult))
		if aim_distance > 28.0 and fire_range <= 42.0:
			dmg = maxi(3, int(roundf(float(dmg) * 0.78)))
		if target.has_method("take_damage"):
			target.take_damage(dmg, self)
	play_muzzle_fx(shot_origin)
	# أثر الرصاصة الخائبة يمر بجانب الهدف
	var miss := Vector3.ZERO if hit else Vector3(randf_range(-1.4, 1.4), randf_range(-0.3, 0.9), randf_range(-1.4, 1.4))
	var shot_end := target.global_position + Vector3(0, 1.15, 0) + miss
	_spawn_bot_tracer(shot_origin, shot_end)
	if GameState.is_multiplayer and multiplayer.is_server() and net_id >= 0:
		NetworkManager.broadcast_bot_shot(net_id, shot_origin, shot_end)

func take_damage(amount: int, attacker: Node = null) -> void:
	take_damage_check(amount, attacker)

func take_damage_check(amount: int, attacker: Node = null) -> bool:
	if is_dead:
		return false
	if GameState.is_multiplayer and not multiplayer.is_server():
		if net_id >= 0:
			NetworkManager.request_bot_damage(net_id, clampi(amount, 1, 180))
		return false
	hp -= amount
	_update_hp_label()
	if attacker is Node3D:
		_last_seen_pos = attacker.global_position
		_last_seen_timer = 5.0
	if hp <= 0:
		hp = 0
		_die(attacker)
		return true
	if not is_zombie and _seated_vehicle == null:
		_hit_anim = 0.0
		_play_anim("HitRecieve")
		_play_anim("HitReact")
		_hit_anim = 0.28
	return false

func _die(attacker: Node = null) -> void:
	is_dead = true
	_respawn_timer = 4.5
	collision_layer = 0
	if _seated_vehicle != null:
		_leave_vehicle_safely()
	_hit_anim = 0.0
	if _anim_player:
		_anim_player.speed_scale = 1.0
	if is_zombie:
		# لا توجد حركة موت للزومبي: يسقط للخلف
		if _anim_player:
			_anim_player.pause()
		var fall := create_tween().set_parallel(true)
		fall.tween_property(_model_root, "rotation:x", PI * 0.5, 0.45).set_ease(Tween.EASE_IN)
		fall.tween_property(_model_root, "position:y", 0.25, 0.45)
	else:
		_play_anim("Death")
	var k_team := "blue"
	var k_name := "مقاتل"
	if attacker != null and "team" in attacker:
		k_team = str(attacker.team)
	if attacker != null and "display_name" in attacker:
		k_name = str(attacker.display_name)
	if attacker is PlayerController:
		GameState.total_kills += 1
		GameState.match_kills += 1
		if attacker.is_hidden or attacker.is_crouching:
			GameState.match_stealth_kills += 1
	if is_zombie:
		GameState.zombies_killed += 1
		zombie_defeated.emit(self)
		get_tree().create_timer(1.2).timeout.connect(queue_free)
	GameState.add_kill(k_team, k_name, display_name)
	if GameState.is_multiplayer:
		NetworkManager.broadcast_kill(k_team, k_name, display_name)

func respawn() -> void:
	is_dead = false
	hp = max_hp
	_knock_timer = 0.0
	if _model_root:
		_model_root.rotation.x = 0.0
	_update_hp_label()
	_route.clear()
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	_investigate_timer = 0.0
	_last_seen_timer = 0.0
	_patrol_pause_timer = 1.0
	_cached_target = null
	_los_target = null
	_has_cover = false
	_reload_timer = 0.0
	_shots_in_mag = _mag
	_unstick_time = 0.0
	velocity = Vector3.ZERO
	global_position = spawn_pos + Vector3(randf_range(-2.5, 2.5), 0.2, randf_range(-2.5, 2.5))
	_pick_new_patrol()
	_play_anim("Idle_Gun")

func _try_open_nearby_door() -> void:
	if is_zombie or _seated_vehicle != null:
		return
	for dr in get_tree().get_nodes_in_group("doors"):
		if dr is DoorController and not dr.is_open:
			if global_position.distance_to(dr.global_position) < 2.6:
				dr.set_open(true, true, false)
				break
