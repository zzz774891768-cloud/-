class_name PlayerController
extends CharacterBody3D

signal stats_changed(hp: int, armor: int, energy: int, ammo: int, reserve: int, weapon_name: String, grenades: int, bandages: int, reloading: bool, weapon_idx: int)
signal hit_confirmed(killed: bool, headshot: bool)
signal damaged(amount: int)
signal reload_progress(ratio: float, active: bool)
signal sniper_scope_changed(active: bool)
signal streak_achieved(label: String)
signal context_changed(prompt_text: String, can_vehicle: bool, can_door: bool, can_bomb: bool, in_vehicle: bool, seat_idx: int)
signal shop_proximity_changed(near_shop: bool)
signal vehicle_hud_updated(visible: bool, speed_kmh: int, hp: int, max_hp: int)
signal stealth_changed(is_hidden: bool, label: String)
signal inventory_changed(medkits: int, bandages: int, drinks: int, repair_kits: int, smokes: int, grenades: int, bleeding: bool)
signal vehicle_fuel_updated(fuel_pct: int, turbo: bool)
signal player_died()
signal survival_changed(hydration: int, hunger: int)
signal supplies_changed(water_bottles: int, rations: int)

var display_name: String = "أنت"
var team: String = "blue"
var max_hp: int = 100
var hp: int = 100
var armor: int = 50
var max_energy: float = 100.0
var energy: float = 100.0
var _energy_regen_delay: float = 0.0
var _last_air_vy: float = 0.0
var base_armor: int = 50
var _coyote: float = 0.0
var _jump_buffer: float = 0.0

const STAND_HEIGHT := 1.78
const CROUCH_HEIGHT := 1.15
const STEP_HEIGHT := 0.36
const GROUND_ACCEL := 60.0
const AIR_ACCEL := 12.0
var _was_on_floor: bool = true

var grenades: int = 3
var max_grenades: int = 5
var bandages: int = 2
var max_bandages: int = 5
var medkits: int = 1
var max_medkits: int = 3
var energy_drinks: int = 1
var max_energy_drinks: int = 4
var repair_kits: int = 1
var max_repair_kits: int = 3
var smoke_grenades: int = 1
var max_smoke_grenades: int = 3
var water_bottles: int = 2
var max_water_bottles: int = 5
var rations: int = 2
var max_rations: int = 5
var hydration: float = 100.0
var hunger: float = 100.0
var _survival_tick_timer: float = 0.0
var _survival_damage_timer: float = 0.0
var is_bleeding: bool = false
var bleeding_severity: int = 0
var _bleed_tick_timer: float = 0.0
var _cover_sources: Dictionary = {}
var _boost_timer: float = 0.0
var is_dead: bool = false
var _respawn_timer: float = 0.0
var _kill_streak: int = 0

var move_speed: float = 7.2
var sprint_speed: float = 10.6
var jump_velocity: float = 7.2
var gravity: float = 20.0
var is_crouching: bool = false
var is_sprinting: bool = false
var is_hidden: bool = false
var in_cover_zone: bool = false
var is_indoors: bool = false
var lean_dir: float = 0.0
var _stealth_timer: float = 0.0
var _last_stealth_label: String = ""
var is_ads: bool = false
var is_firing: bool = false
var _fire_released: bool = true
var _aiming_at_enemy: bool = false

var move_input: Vector2 = Vector2.ZERO
var vehicle_throttle: float = 0.0
var vehicle_steer: float = 0.0
var vehicle_reverse_mode: bool = false

var _body_col: CollisionShape3D = null
var head: Node3D
var camera: Camera3D
var weapon_pivot: Node3D
var current_weapon_node: Node3D = null
var _fp_hands: Node3D = null
var _fp_body: Node3D = null
var _look_pending: Vector2 = Vector2.ZERO
var _aim_scan_timer: float = 0.0
var muzzle_flash: MeshInstance3D = null
var muzzle_light: OmniLight3D = null
var _flash_timer: float = 0.0
var _bob_phase: float = 0.0
var _shake_amount: float = 0.0
var _weapon_kick: float = 0.0
var _bump_cd: float = 0.0

var weapon_idx: int = 0
var mag_ammo: Array[int] = []
var reserve_ammo: Array[int] = []
var _fire_cooldown: float = 0.0
var _reloading: bool = false
var _reload_timer: float = 0.0
var _reload_duration: float = 1.5
var _step_timer: float = 0.0
var _net_sync_timer: float = 0.0
var _grenade_cooldown: float = 0.0
var _stats_emit_timer: float = 0.0
var _stats_skips := 0
var _stats_last: Array = []

var current_vehicle: VehicleController = null
var current_seat: int = -1
var _nearby_vehicle: VehicleController = null
var _nearby_door: DoorController = null
var _near_shop: bool = false
var _context_timer: float = 0.0
var _near_bomb: bool = false
signal civilian_nearby(available: bool)
var _nearby_civilian: Civilian = null
var spawn_pos: Vector3 = Vector3(0, 1.5, 24)

func _ready() -> void:
	_prewarm_fx.call_deferred()
	add_to_group("players")
	add_to_group("combatants")
	display_name = GameState.player_name
	team = GameState.player_team
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.38
	floor_max_angle = deg_to_rad(52.0)
	safe_margin = 0.01
	_apply_character()
	_setup_body()
	add_child(PlayerInput.new())
	_init_weapons()
	global_position = spawn_pos
	NetworkManager.peer_damage_received.connect(_on_peer_damage_received)
	_emit_stats()

func _apply_character() -> void:
	var c: Dictionary = CharacterData.CHARACTERS[CharacterData.selected()]
	max_hp = int(c["hp"]) + 10 * Progress.level("health")
	hp = max_hp
	base_armor = int(c["armor"]) + 10 * Progress.level("armor")
	armor = base_armor
	max_energy = 100.0 + 10.0 * Progress.level("energy")
	energy = max_energy
	move_speed = float(c["speed"])
	sprint_speed = float(c["sprint"])
	jump_velocity = float(c["jump"])

func armor_cap() -> int:
	return maxi(100, base_armor)

func apply_upgrades() -> void:
	var old_hp := hp
	var old_armor := armor
	var old_max := max_hp
	var old_base := base_armor
	var old_energy := energy
	_apply_character()
	# نمنح الزيادة فقط دون علاج مجاني
	hp = mini(max_hp, old_hp + max_hp - old_max)
	armor = old_armor + maxi(0, base_armor - old_base)
	energy = minf(old_energy, max_energy)
	_emit_stats()

func _setup_body() -> void:
	_body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.78
	_body_col.shape = cap
	_body_col.position = Vector3(0, 0.9, 0)
	add_child(_body_col)

	head = Node3D.new()
	head.position = Vector3(0, 1.58, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = GameState.fov
	camera.current = true
	head.add_child(camera)

	weapon_pivot = Node3D.new()
	weapon_pivot.position = Vector3(0.28, -0.27, -0.52)
	camera.add_child(weapon_pivot)

	muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	muzzle_flash.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.85, 0.3)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.72, 0.15)
	fm.emission_energy_multiplier = 4.5
	muzzle_flash.material_override = fm
	muzzle_flash.position = Vector3(0, 0.04, -0.55)
	muzzle_flash.visible = false
	weapon_pivot.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.78, 0.32)
	muzzle_light.light_energy = 3.2
	muzzle_light.omni_range = 7.0
	muzzle_light.position = Vector3(0, 0.05, -0.6)
	muzzle_light.visible = false
	weapon_pivot.add_child(muzzle_light)

	_build_fp_hands_and_legs()

func _build_fp_hands_and_legs() -> void:
	var rig := FPRig.new()
	rig.player = self
	add_child(rig)
	rig.build()
	_fp_hands = rig.hands
	_fp_body = rig.body

func _init_weapons() -> void:
	mag_ammo.clear()
	reserve_ammo.clear()
	for w in WeaponData.WEAPONS:
		mag_ammo.append(int(w["mag_size"]))
		reserve_ammo.append(int(w["reserve_max"]))
	var start_idx: int = GameState.selected_weapon_idx
	if not GameState.has_weapon(start_idx):
		start_idx = 4
	equip_weapon(start_idx)

func equip_weapon(idx: int) -> void:
	var target_idx: int = clampi(idx, 0, WeaponData.WEAPONS.size() - 1)
	if not GameState.has_weapon(target_idx):
		target_idx = 4
	weapon_idx = target_idx
	_reloading = false
	reload_progress.emit(0.0, false)
	if current_weapon_node != null:
		current_weapon_node.queue_free()
		current_weapon_node = null
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var wid: String = str(w.get("id", "pistol"))
	if wid == "pistol":
		var modern_pistol := _build_modern_pistol()
		weapon_pivot.add_child(modern_pistol)
		current_weapon_node = modern_pistol
	else:
		var mpath: String = str(w["model"])
		if ResourceLoader.exists(mpath):
			var scene: PackedScene = load(mpath)
			if scene:
				var inst := scene.instantiate() as Node3D
				if inst:
					var desired_len: float = float(w.get("desired_len", 0.56))
					ModelUtils.fit_to_max_dim(inst, desired_len, true, false)
					inst.rotation_degrees = Vector3(0, 90, 0)
					weapon_pivot.add_child(inst)
					current_weapon_node = inst
	_update_sniper_scope()
	_emit_stats()
	# Push weapon selection immediately so the host's weapon/range validation
	# does not reject the first shot after a quick weapon switch.
	if GameState.is_multiplayer and GameState.match_active:
		_net_sync_timer = 0.066
		_broadcast_network_state_tick(0.066)

func _build_modern_pistol() -> Node3D:
	var root := Node3D.new()
	root.name = "ModernTacticalPistol"

	var slide_mat := StandardMaterial3D.new()
	slide_mat.albedo_color = Color(0.14, 0.15, 0.17)
	slide_mat.metallic = 0.72
	slide_mat.roughness = 0.34

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.08, 0.085, 0.095)
	frame_mat.metallic = 0.15
	frame_mat.roughness = 0.72

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.32, 0.34, 0.37)
	steel_mat.metallic = 0.85
	steel_mat.roughness = 0.28

	var sight_mat := StandardMaterial3D.new()
	sight_mat.albedo_color = Color(0.35, 1.0, 0.48)
	sight_mat.emission_enabled = true
	sight_mat.emission = Color(0.28, 0.95, 0.42)
	sight_mat.emission_energy_multiplier = 1.6

	var add_box = func(sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos
		mi.rotation_degrees = rot
		root.add_child(mi)

	# Upper metal slide (Glock/Beretta profile)
	add_box.call(Vector3(0.044, 0.050, 0.275), Vector3(0.0, 0.032, -0.045), slide_mat)
	# Top bevel ridge
	add_box.call(Vector3(0.034, 0.010, 0.268), Vector3(0.0, 0.059, -0.045), slide_mat)
	# Ejection port accent
	add_box.call(Vector3(0.008, 0.022, 0.068), Vector3(0.021, 0.038, -0.025), steel_mat)
	# Exposed steel barrel tip
	var barrel := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.011
	bc.bottom_radius = 0.011
	bc.height = 0.045
	barrel.mesh = bc
	barrel.material_override = steel_mat
	barrel.position = Vector3(0.0, 0.032, -0.195)
	barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(barrel)

	# Lower polymer frame & tactical rail
	add_box.call(Vector3(0.040, 0.030, 0.255), Vector3(0.0, -0.004, -0.038), frame_mat)
	add_box.call(Vector3(0.032, 0.012, 0.095), Vector3(0.0, -0.022, -0.115), frame_mat)

	# Angled ergonomic grip & magazine baseplate
	add_box.call(Vector3(0.042, 0.145, 0.068), Vector3(0.0, -0.080, 0.068), frame_mat, Vector3(15.0, 0.0, 0.0))
	add_box.call(Vector3(0.046, 0.018, 0.074), Vector3(0.0, -0.150, 0.088), slide_mat, Vector3(15.0, 0.0, 0.0))

	# Trigger guard & trigger
	add_box.call(Vector3(0.014, 0.009, 0.065), Vector3(0.0, -0.056, -0.012), frame_mat)
	add_box.call(Vector3(0.014, 0.040, 0.010), Vector3(0.0, -0.038, -0.042), frame_mat)
	add_box.call(Vector3(0.008, 0.026, 0.008), Vector3(0.0, -0.032, 0.005), steel_mat, Vector3(-16.0, 0.0, 0.0))

	# Crisp 3-dot tactical night sights (front + rear)
	add_box.call(Vector3(0.010, 0.014, 0.014), Vector3(0.0, 0.068, -0.168), slide_mat)
	add_box.call(Vector3(0.006, 0.006, 0.004), Vector3(0.0, 0.070, -0.160), sight_mat)
	add_box.call(Vector3(0.011, 0.014, 0.018), Vector3(-0.012, 0.068, 0.078), slide_mat)
	add_box.call(Vector3(0.011, 0.014, 0.018), Vector3(0.012, 0.068, 0.078), slide_mat)
	add_box.call(Vector3(0.005, 0.005, 0.004), Vector3(-0.012, 0.070, 0.088), sight_mat)
	add_box.call(Vector3(0.005, 0.005, 0.004), Vector3(0.012, 0.070, 0.088), sight_mat)

	return root

func next_weapon() -> void:
	var owned: Array[int] = GameState.get_owned_weapon_indices()
	if owned.size() <= 1:
		GameState.show_toast("اجمع أسلحة أو اشترِ من المتجر", Color(1.0, 0.85, 0.35))
		return
	var pos: int = owned.find(weapon_idx)
	var next_i: int = owned[(pos + 1) % owned.size()]
	equip_weapon(next_i)

func look_delta(dx: float, dy: float) -> void:
	if is_dead:
		return
	var sens: float = GameState.look_sensitivity * (ControlSettings.value("sens_ads") if is_ads else 1.0)
	if GameState.aim_assist and _aiming_at_enemy:
		sens *= 0.58 # Smart magnetic slowdown over enemy!
	_look_pending.x += dx * sens * ControlSettings.value("sens_x")
	_look_pending.y += dy * sens * ControlSettings.value("sens_y")

# توزيع حركة النظر على إطارات متتالية لتبدو أنعم
func _process(delta: float) -> void:
	if _look_pending == Vector2.ZERO:
		return
	if is_dead:
		_look_pending = Vector2.ZERO
		return
	var smooth: float = ControlSettings.value("smooth")
	var share: float = 1.0 if smooth <= 0.0 else 1.0 - exp(-delta * lerpf(70.0, 20.0, smooth))
	var turn: Vector2 = _look_pending * share
	_look_pending -= turn
	if _look_pending.length() < 0.0004:
		turn += _look_pending
		_look_pending = Vector2.ZERO
	rotate_y(-turn.x)
	head.rotation.x = clampf(head.rotation.x - turn.y, deg_to_rad(-75.0), deg_to_rad(75.0))

func jump() -> void:
	if current_vehicle != null or is_dead:
		return
	if is_crouching:
		if _can_stand():
			is_crouching = false
		return
	_jump_buffer = 0.14

func _can_stand() -> bool:
	if _body_col == null or (_body_col.shape as CapsuleShape3D).height >= STAND_HEIGHT - 0.01:
		return true
	return not test_move(global_transform, Vector3.UP * (STAND_HEIGHT - CROUCH_HEIGHT))

func toggle_crouch() -> void:
	if current_vehicle != null:
		return
	if is_crouching and not _can_stand():
		return
	is_crouching = not is_crouching
	if is_crouching:
		is_sprinting = false

func toggle_sprint() -> void:
	if current_vehicle != null:
		return
	if not is_sprinting and (energy < 18.0 or (is_crouching and not _can_stand())):
		return
	is_sprinting = not is_sprinting
	if is_sprinting:
		is_crouching = false

func _update_capsule() -> void:
	var cap := _body_col.shape as CapsuleShape3D
	var h := CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
	if not is_equal_approx(cap.height, h):
		cap.height = h
		_body_col.position.y = h * 0.5 + 0.01

func _try_step_up(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.5 or velocity.y > 0.1:
		return
	if not test_move(global_transform, flat * delta):
		return
	var up := Vector3.UP * STEP_HEIGHT
	var ahead := flat.normalized() * 0.45
	if test_move(global_transform, up):
		return
	var raised := global_transform.translated(up)
	if test_move(raised, ahead):
		return
	var floor_hit := KinematicCollision3D.new()
	if not test_move(raised.translated(ahead), -up, floor_hit):
		return
	if floor_hit.get_normal().y < 0.7:
		return
	var rise := STEP_HEIGHT + floor_hit.get_travel().y
	if rise > 0.03:
		global_position.y += rise + 0.01

func toggle_ads() -> void:
	is_ads = not is_ads
	if is_ads:
		is_sprinting = false
	_update_sniper_scope()

func use_bandage() -> void:
	if is_dead or bandages <= 0:
		return
	if hp >= max_hp and energy >= max_energy - 2.0 and not is_bleeding:
		return
	bandages -= 1
	var stopped := is_bleeding
	is_bleeding = false
	bleeding_severity = 0
	hp = mini(max_hp, hp + 35)
	energy = minf(max_energy, energy + 35.0)
	AudioManager.play("bandage", -1.0)
	GameState.vibrate(25)
	streak_achieved.emit("ضمادة: +35 صحة • توقف النزيف!" if stopped else "ضمادة: +35 صحة • +35 طاقة")
	_emit_stats()

func use_medkit() -> void:
	if is_dead or medkits <= 0:
		return
	if hp >= max_hp and energy >= max_energy - 2.0 and not is_bleeding:
		return
	medkits -= 1
	is_bleeding = false
	bleeding_severity = 0
	hp = mini(max_hp, hp + 65)
	energy = minf(max_energy, energy + 50.0)
	AudioManager.play("bandage", 0.0, 0.9)
	GameState.vibrate(35)
	streak_achieved.emit("حقيبة إسعاف: +65 صحة • توقف النزيف!")
	_emit_stats()

func use_energy_drink() -> void:
	if is_dead or energy_drinks <= 0:
		return
	energy_drinks -= 1
	energy = minf(max_energy, energy + 60.0)
	hp = mini(max_hp, hp + 12)
	_boost_timer = 10.0
	AudioManager.play("drink", -1.0)
	GameState.vibrate(20)
	streak_achieved.emit("مشروب طاقة: +60 طاقة • نشاط 10ث!")
	_emit_stats()

func use_water_bottle() -> void:
	if is_dead or water_bottles <= 0 or hydration >= 98.0:
		return
	water_bottles -= 1
	hydration = minf(100.0, hydration + 55.0)
	energy = minf(max_energy, energy + 12.0)
	AudioManager.play("drink", -1.0, 0.9)
	streak_achieved.emit("ماء: استعادة الترطيب والطاقة")
	_emit_stats()

func use_ration() -> void:
	if is_dead or rations <= 0 or hunger >= 98.0:
		return
	rations -= 1
	hunger = minf(100.0, hunger + 50.0)
	energy = minf(max_energy, energy + 10.0)
	AudioManager.play("pickup", -2.0, 0.85)
	streak_achieved.emit("وجبة ميدانية: استعادة التغذية")
	_emit_stats()

func use_repair_kit() -> void:
	if is_dead or repair_kits <= 0:
		return
	var target_v: VehicleController = current_vehicle if current_vehicle != null else _nearby_vehicle
	if target_v == null or target_v.is_destroyed:
		streak_achieved.emit("اقترب من مركبة لإصلاحها!")
		return
	repair_kits -= 1
	if GameState.is_multiplayer and not multiplayer.is_server():
		NetworkManager.request_vehicle_repair(int(target_v.get_meta("net_id", -1)), 120, 60.0)
	else:
		target_v.repair_and_refuel(120, 60.0)
	GameState.vibrate(35)
	streak_achieved.emit("تم إصلاح المركبة والتزود بالوقود!")
	_emit_stats()

func _emit_player_world_noise(radius: float) -> void:
	GameState.emit_noise(global_position, radius, team)
	if GameState.is_multiplayer:
		NetworkManager.broadcast_player_noise(global_position, radius)

func throw_smoke_grenade() -> void:
	if is_dead or smoke_grenades <= 0 or get_tree().current_scene == null:
		return
	smoke_grenades -= 1
	_emit_player_world_noise(14.0)
	var pos := global_position + (-global_transform.basis.z * 5.0)
	pos.y = maxf(0.8, pos.y)
	if GameState.is_multiplayer:
		NetworkManager.request_network_smoke(pos)
		streak_achieved.emit("تم إطلاق قنبلة دخان!")
		_emit_stats()
		return
	AudioManager.play("smoke_hiss", -1.0)
	var cloud := Node3D.new()
	cloud.position = pos
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.82, 0.84, 0.86, 0.72)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for off in [Vector3.ZERO, Vector3(1.5, 0.4, 0.6), Vector3(-1.4, 0.3, -0.8), Vector3(0.2, 1.3, 0.0)]:
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 2.4
		sp.height = 4.2
		mi.mesh = sp
		mi.material_override = smat
		mi.position = off
		cloud.add_child(mi)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var acol := CollisionShape3D.new()
	var ashp := SphereShape3D.new()
	ashp.radius = 4.2
	acol.shape = ashp
	area.add_child(acol)
	var smoke_area_id := area.get_instance_id()
	area.body_entered.connect(func(b):
		if b is PlayerController: b.set_cover_zone(true, smoke_area_id)
	)
	area.body_exited.connect(func(b):
		if b is PlayerController: b.set_cover_zone(false, smoke_area_id)
	)
	cloud.add_child(area)
	get_tree().current_scene.add_child(cloud)
	get_tree().create_timer(10.0).timeout.connect(func():
		for combatant in get_tree().get_nodes_in_group("players"):
			if is_instance_valid(combatant):
				combatant.set_cover_zone(false, smoke_area_id)
		if is_instance_valid(cloud): cloud.queue_free()
	)
	streak_achieved.emit("تم إطلاق قنبلة دخان!")
	_emit_stats()

func set_vehicle_turbo(active: bool) -> void:
	if current_vehicle != null and current_seat == 0:
		current_vehicle.set_turbo(active)

func set_lean(dir: float) -> void:
	lean_dir = clampf(dir, -1.0, 1.0)

func toggle_lean_left() -> void:
	lean_dir = 0.0 if lean_dir < -0.5 else -1.0

func toggle_lean_right() -> void:
	lean_dir = 0.0 if lean_dir > 0.5 else 1.0

func set_cover_zone(inside: bool, source_id: int = -1) -> void:
	# Track each cover volume independently so leaving smoke cannot cancel a nearby bush/house cover.
	if inside:
		_cover_sources[source_id] = true
	else:
		_cover_sources.erase(source_id)
	in_cover_zone = not _cover_sources.is_empty()

func set_firing(active: bool) -> void:
	is_firing = active
	if not active:
		_fire_released = true

func start_reload() -> void:
	if _reloading or is_dead:
		return
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var mag_max: int = int(w["mag_size"])
	if mag_ammo[weapon_idx] >= mag_max or reserve_ammo[weapon_idx] <= 0:
		return
	_reloading = true
	_reload_duration = float(w["reload_time"])
	_reload_timer = _reload_duration
	AudioManager.play(str(w["sfx_reload"]), -2.0)
	_emit_stats()

func _drain_energy(amount: float, delay: float = 0.8) -> void:
	energy = maxf(0.0, energy - amount)
	_energy_regen_delay = maxf(_energy_regen_delay, delay)
	if energy <= 4.0 and is_sprinting:
		is_sprinting = false

func _update_sniper_scope() -> void:
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var show_scope := is_ads and str(w["id"]) == "sniper" and current_vehicle == null
	sniper_scope_changed.emit(show_scope)
	weapon_pivot.visible = (not show_scope) and (current_vehicle == null or current_seat != 0)
	if _fp_hands:
		_fp_hands.visible = weapon_pivot.visible
	if _fp_body:
		_fp_body.visible = (not is_dead) and (current_vehicle == null) and (not show_scope)

func throw_grenade() -> void:
	if is_dead or grenades <= 0 or _grenade_cooldown > 0.0:
		return
	if current_vehicle != null and current_seat == 0:
		return
	if get_tree().current_scene == null:
		return
	grenades -= 1
	_grenade_cooldown = 1.0
	_emit_player_world_noise(22.0)
	_drain_energy(10.0, 0.7)
	AudioManager.play("ui_click", -3.0, 0.7)
	GameState.vibrate(30)
	_emit_stats()

	var fwd := -camera.global_transform.basis.z.normalized()
	var grenade_origin := camera.global_position + fwd * 0.9 + Vector3(0, 0.1, 0)
	var grenade_velocity := fwd * 17.5 + Vector3(0, 5.2, 0)
	if GameState.is_multiplayer:
		NetworkManager.request_network_grenade(grenade_origin, grenade_velocity)
		return

	var g := RigidBody3D.new()
	g.collision_layer = 8
	g.collision_mask = 1 | 2 | 4
	var col := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.16
	col.shape = sp
	g.add_child(col)

	var mpath := "res://assets/models/weapons/grenade.glb"
	if ResourceLoader.exists(mpath):
		var sc: PackedScene = load(mpath)
		if sc:
			var inst := sc.instantiate() as Node3D
			if inst:
				ModelUtils.fit_to_max_dim(inst, 0.30, true, false)
				g.add_child(inst)

	get_tree().current_scene.add_child(g)
	g.global_position = grenade_origin
	g.linear_velocity = grenade_velocity
	g.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))

	get_tree().create_timer(2.0).timeout.connect(func():
		if is_instance_valid(g):
			_detonate_grenade(g.global_position)
			g.queue_free()
	)

func _detonate_grenade(pos: Vector3) -> void:
	AudioManager.play_3d("explosion", pos, 6.0)
	if global_position.distance_to(pos) < 16.0:
		_shake_amount = maxf(_shake_amount, 0.14)
		GameState.vibrate(90)
	if get_tree().current_scene:
		Fx.puff(get_tree(), pos, 3.5, Color(1.0, 0.55, 0.12, 0.75), 0.32)

	for body in get_tree().get_nodes_in_group("pushable"):
		var rb := body as RigidBody3D
		if rb and rb.global_position.distance_to(pos) < 9.0:
			var away := rb.global_position - pos + Vector3(0, 0.8, 0)
			rb.apply_central_impulse(away.normalized() * 90.0 * (1.0 - rb.global_position.distance_to(pos) / 9.0))

	var any_hit := false
	var any_kill := false
	for c in get_tree().get_nodes_in_group("combatants"):
		if c is Node3D and is_instance_valid(c):
			var d: float = pos.distance_to((c as Node3D).global_position)
			if d < 9.0:
				# Solid cover absorbs the blast; this prevents damage through intact walls.
				var blast_space := get_world_3d().direct_space_state
				var blast_origin := pos + Vector3(0, 0.35, 0)
				var target_point: Vector3 = (c as Node3D).global_position + Vector3(0, 0.9, 0)
				var blast_query := PhysicsRayQueryParameters3D.create(blast_origin, target_point)
				blast_query.collision_mask = 1
				blast_query.exclude = [self]
				if not blast_space.intersect_ray(blast_query).is_empty():
					continue
				var falloff := 1.0 - (d / 9.0)
				var dmg := int(130.0 * falloff)
				if c == self:
					take_damage(int(dmg * 0.45), self)
				elif ("team" in c and c.team == team):
					continue
				elif c.has_method("take_damage_check"):
					var killed: bool = c.take_damage_check(dmg, self)
					any_hit = true
					if killed:
						any_kill = true
						_register_kill_streak()
						var g_is_zombie: bool = ("team" in c and str(c.team) == "zombie")
						GameState.add_money(60 if g_is_zombie else 100, "قتل بالقنبلة")
				elif c.has_method("take_damage"):
					c.take_damage(dmg, self)
					any_hit = true
	if any_hit:
		AudioManager.play("hit_marker", -1.0, 1.25 if any_kill else 1.0)
		hit_confirmed.emit(any_kill, false)

func _register_kill_streak() -> void:
	_kill_streak += 1
	if _kill_streak == 2:
		streak_achieved.emit("قتل مزدوج! ×2")
	elif _kill_streak == 3:
		streak_achieved.emit("ثلاثية نارية! ×3")
	elif _kill_streak == 5:
		streak_achieved.emit("لا يُقهر! ×5")
	elif _kill_streak >= 7 and _kill_streak % 2 == 1:
		streak_achieved.emit("أسطورة المعركة! ×%d" % _kill_streak)

func _check_crosshair_enemy() -> bool:
	if current_vehicle != null and current_seat == 0:
		return false
	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var fwd := -camera.global_transform.basis.z.normalized()
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * float(w["range"]))
	q.exclude = [self]
	if current_vehicle != null:
		q.exclude.append(current_vehicle)
	var hit := space.intersect_ray(q)
	if hit.size() > 0:
		var col_obj = hit["collider"]
		if col_obj != null and col_obj.is_in_group("combatants") and col_obj != self:
			if "is_dead" in col_obj and col_obj.is_dead:
				return false
			if "team" in col_obj and col_obj.team == team:
				return false
			return true
	return false

func _physics_process(delta: float) -> void:
	if is_dead:
		_broadcast_network_state_tick(delta)
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			respawn()
		return

	if _grenade_cooldown > 0.0:
		_grenade_cooldown -= delta

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			if muzzle_flash: muzzle_flash.visible = false
			if muzzle_light: muzzle_light.visible = false

	# Smooth camera shake decay
	if _shake_amount > 0.001:
		camera.h_offset = randf_range(-_shake_amount, _shake_amount)
		camera.v_offset = randf_range(-_shake_amount, _shake_amount)
		_shake_amount = lerpf(_shake_amount, 0.0, 14.0 * delta)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	# Smart aim-assist & auto-fire detection (throttled ~12 Hz for smooth mobile FPS)
	_aim_scan_timer -= delta
	if _aim_scan_timer <= 0.0:
		_aim_scan_timer = 0.08
		_aiming_at_enemy = _check_crosshair_enemy()

	# Smooth ADS / Sprint FOV & weapon bobbing
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var base_fov: float = GameState.fov + (6.0 if (is_sprinting and move_input.length() > 0.1) else 0.0)
	if current_vehicle != null:
		base_fov += 8.0 * clampf(absf(current_vehicle.current_speed) / maxf(1.0, current_vehicle.max_speed), 0.0, 1.0)
	var target_fov: float = float(w["ads_fov"]) if is_ads else base_fov
	camera.fov = lerpf(camera.fov, target_fov, 10.0 * delta)

	var bob_x := 0.0
	var bob_y := 0.0
	if current_vehicle == null and not is_ads:
		if move_input.length() > 0.1 and is_on_floor():
			_bob_phase += delta * (13.0 if is_sprinting else 8.8)
			bob_x = cos(_bob_phase) * 0.016
			bob_y = absf(sin(_bob_phase)) * 0.016
		else:
			_bob_phase += delta * 2.0
			bob_y = sin(_bob_phase) * 0.004

	_weapon_kick = lerpf(_weapon_kick, 0.0, minf(1.0, delta * 14.0))
	var target_wp := Vector3(0.0, -0.17, -0.44 + _weapon_kick) if is_ads else Vector3(0.28 + bob_x, -0.27 + bob_y, -0.52 + _weapon_kick)
	weapon_pivot.position = weapon_pivot.position.lerp(target_wp, 14.0 * delta)
	weapon_pivot.rotation_degrees.x = lerpf(weapon_pivot.rotation_degrees.x, _weapon_kick * 110.0, minf(1.0, delta * 16.0))
	if _bump_cd > 0.0:
		_bump_cd -= delta

	var target_eye: float = 0.68 if current_vehicle != null else (1.08 if is_crouching else 1.58)
	head.position.y = lerpf(head.position.y, target_eye, 10.0 * delta)
	var eff_lean := 0.0 if current_vehicle != null else lean_dir
	var lean_scale := 1.0
	if eff_lean != 0.0:
		var from := global_position + Vector3(0, head.position.y, 0)
		var lq := PhysicsRayQueryParameters3D.create(from, from + global_transform.basis.x * eff_lean * 0.7, 1, [get_rid()])
		var lh := get_world_3d().direct_space_state.intersect_ray(lq)
		if not lh.is_empty():
			lean_scale = clampf((from.distance_to(lh["position"]) - 0.25) / 0.44, 0.0, 1.0)
	head.position.x = lerpf(head.position.x, eff_lean * 0.44 * lean_scale, 11.0 * delta)
	head.rotation_degrees.z = lerpf(head.rotation_degrees.z, -eff_lean * 8.5, 11.0 * delta)
	_stealth_timer -= delta
	if _stealth_timer <= 0.0:
		_stealth_timer = 0.22
		_update_stealth_state()

	# Reload progress
	if _reloading:
		_reload_timer -= delta
		var ratio := clampf(1.0 - (_reload_timer / maxf(0.01, _reload_duration)), 0.0, 1.0)
		reload_progress.emit(ratio, true)
		if _reload_timer <= 0.0:
			_finish_reload()

	# Firing (manual button OR smart auto-fire when crosshair is on an enemy!)
	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta
	var is_auto: bool = bool(w.get("auto", true))
	var manual_pull := is_firing and (is_auto or _fire_released)
	var auto_pull := GameState.auto_fire and _aiming_at_enemy
	if (manual_pull or auto_pull) and _fire_cooldown <= 0.0 and not _reloading:
		_fire_released = false
		_try_fire()

	# Energy drain & natural regeneration
	if _energy_regen_delay > 0.0:
		_energy_regen_delay -= delta
	if _boost_timer > 0.0:
		_boost_timer -= delta
		energy = minf(max_energy, energy + 8.0 * delta)
	if is_bleeding and not is_dead:
		_bleed_tick_timer -= delta
		if _bleed_tick_timer <= 0.0:
			_bleed_tick_timer = maxf(1.15, 2.2 - float(bleeding_severity) * 0.28)
			var bleed_damage := 1 + bleeding_severity
			hp = maxi(0, hp - bleed_damage)
			energy = maxf(0.0, energy - float(3 + bleeding_severity * 2))
			AudioManager.play("bleed_tick", -3.0)
			damaged.emit(bleed_damage)
			if hp <= 0:
				_die_raw("نزيف", "red" if team == "blue" else "blue")
			_emit_stats()

	# Survival supplies are active in the zombie endurance mode. They drain slowly,
	# while sandstorms increase water consumption and starvation/dehydration weaken the player.
	if GameState.game_mode == GameState.GameMode.ZOMBIE:
		_survival_tick_timer += delta
		if _survival_tick_timer >= 1.0:
			_survival_tick_timer -= 1.0
			var water_drain := 0.11 * (1.35 if GameState.weather == 1 else 1.0)
			hydration = maxf(0.0, hydration - water_drain)
			hunger = maxf(0.0, hunger - 0.055)
			if hydration <= 0.0 or hunger <= 0.0:
				_survival_damage_timer += 1.0
				if _survival_damage_timer >= 9.0:
					_survival_damage_timer = 0.0
					_apply_damage_raw(1, "الجوع والعطش", "environment")
			else:
				_survival_damage_timer = 0.0
			_emit_stats()

	# Movement vs vehicle
	if current_vehicle != null:
		weapon_pivot.visible = (current_seat != 0) and (GameState.vehicle_camera_mode == 1)
		if _fp_hands:
			_fp_hands.visible = weapon_pivot.visible
		if _fp_body:
			_fp_body.visible = false
		velocity = Vector3.ZERO
		if _body_col:
			_body_col.disabled = true
		if camera:
			if not camera.top_level:
				camera.top_level = true
			var desired_xform: Transform3D = current_vehicle.get_camera_world_transform(GameState.vehicle_camera_mode)
			var follow := 1.0 - exp(-11.0 * delta)
			if GameState.vehicle_camera_mode == 1:
				# الكاميرا الداخلية تثبت في مكانها، وإلا تتأخر داخل جسم المركبة عند السرعة
				var smooth := camera.global_transform.basis.orthonormalized().slerp(desired_xform.basis.orthonormalized(), 1.0 - exp(-18.0 * delta))
				camera.global_transform = Transform3D(smooth, desired_xform.origin)
			else:
				camera.global_transform = camera.global_transform.interpolate_with(desired_xform, follow)
		if _energy_regen_delay <= 0.0:
			energy = minf(max_energy, energy + 15.0 * delta)
		vehicle_hud_updated.emit(
			true,
			int(roundf(absf(current_vehicle.current_speed) * 3.6)),
			current_vehicle.hp,
			current_vehicle.max_hp
		)
		vehicle_fuel_updated.emit(int(roundf((current_vehicle.fuel / maxf(1.0, current_vehicle.max_fuel)) * 100.0)), current_vehicle.turbo_active)
	else:
		if camera and camera.top_level:
			camera.top_level = false
			camera.transform = Transform3D.IDENTITY
		_update_sniper_scope()
		if _body_col:
			_body_col.disabled = false
		vehicle_hud_updated.emit(false, 0, 0, 1)

		_update_capsule()
		var on_fl := is_on_floor()
		var is_swimming := bool(get_meta("is_swimming", false))
		_coyote = 0.12 if on_fl else _coyote - delta
		_jump_buffer -= delta
		if global_position.y < -25.0:
			global_position = spawn_pos
			velocity = Vector3.ZERO
			_last_air_vy = 0.0
		if is_swimming:
			# طفو مستقر: لا تستمر الجاذبية بسحب اللاعب تحت سطح البحر، مع إمكانية السباحة أفقياً.
			velocity.y = move_toward(velocity.y, 0.0, 14.0 * delta)
			_last_air_vy = 0.0
		elif not on_fl:
			velocity.y -= gravity * delta
			_last_air_vy = velocity.y
		elif not _was_on_floor:
			# Realistic fall damage when landing hard from rooftops!
			if _last_air_vy < -13.5:
				var fall_dmg := int(clampf((absf(_last_air_vy) - 13.0) * 5.5, 8.0, 55.0))
				take_damage(fall_dmg, null)
			_last_air_vy = 0.0
		_was_on_floor = on_fl

		if _jump_buffer > 0.0 and is_swimming and energy >= 4.0:
			velocity.y = 3.2
			_jump_buffer = 0.0
			_drain_energy(4.0, 0.5)
		elif _jump_buffer > 0.0 and _coyote > 0.0 and energy >= 10.0:
			velocity.y = jump_velocity
			_jump_buffer = 0.0
			_coyote = 0.0
			_drain_energy(12.0, 0.8)

		# Auto-sprint when pushing joystick fully forward
		var moving := move_input.length() > 0.08
		if is_sprinting and moving and energy > 0.0 and not is_swimming:
			_drain_energy(18.0 * delta, 0.9)
		elif _energy_regen_delay <= 0.0:
			var regen_rate := 14.5 if not moving else 7.5
			if GameState.game_mode == GameState.GameMode.ZOMBIE:
				if hydration < 25.0: regen_rate *= 0.72
				if hunger < 25.0: regen_rate *= 0.82
			energy = minf(max_energy, energy + regen_rate * delta)

		# Fatigue / injury / weather movement penalty.
		var speed := move_speed * (0.62 if is_swimming else 1.0)
		if is_crouching and not is_swimming:
			speed *= 0.58
		elif is_sprinting and energy > 5.0 and not is_swimming:
			speed = sprint_speed
		if energy < 25.0:
			speed *= 0.78
		elif hp < 30:
			speed *= 0.86
		if is_bleeding:
			speed *= 1.0 - minf(0.20, float(bleeding_severity) * 0.055)
		if GameState.weather == 1:
			speed *= 0.94
		if GameState.game_mode == GameState.GameMode.ZOMBIE:
			if hydration < 15.0 or hunger < 15.0: speed *= 0.84

		var dir := (transform.basis * Vector3(move_input.x, 0.0, move_input.y))
		if dir.length() > 1.0:
			dir = dir.normalized()
		var accel := GROUND_ACCEL if (on_fl or is_swimming) else AIR_ACCEL
		if dir.length() > 0.08:
			velocity.x = move_toward(velocity.x, dir.x * speed, accel * delta)
			velocity.z = move_toward(velocity.z, dir.z * speed, accel * delta)
			if on_fl:
				_step_timer -= delta
				if _step_timer <= 0.0:
					_step_timer = 0.28 if is_sprinting else (0.58 if is_crouching else 0.42)
					AudioManager.play("footstep", -15.0, randf_range(0.92, 1.08))
		else:
			var brake := 4.0
			if on_fl:
				brake = 40.0
			if is_swimming:
				brake = 8.0
			velocity.x = move_toward(velocity.x, 0.0, brake * delta)
			velocity.z = move_toward(velocity.z, 0.0, brake * delta)
		if on_fl:
			_try_step_up(delta)
		move_and_slide()
		_handle_player_collision_physics(delta)

	# Periodically sync energy bar to HUD
	_stats_emit_timer += delta
	if _stats_emit_timer >= 0.12:
		_stats_emit_timer = 0.0
		# لا نعيد رسم الواجهة إن لم يتغير شيء (مع تحديث احتياطي كل ثانية تقريباً)
		_stats_skips += 1
		if _stats_skips >= 8 or _stats_signature() != _stats_last:
			_emit_stats()

	_broadcast_network_state_tick(delta)

	_context_timer -= delta
	if _context_timer <= 0.0:
		_context_timer = 0.1
		_update_context_interactions()
		_update_nearby_civilian()
	_auto_open_door()

func get_network_snapshot() -> Dictionary:
	var vehicle_id := int(current_vehicle.get_meta("net_id", -1)) if current_vehicle != null and is_instance_valid(current_vehicle) else -1
	return {
		"pos": global_position,
		"velocity": velocity,
		"yaw": rotation.y,
		"pitch": head.rotation.x if head != null else 0.0,
		"hp": hp,
		"armor": armor,
		"team": team,
		"name": display_name,
		"crouching": is_crouching,
		"sprinting": is_sprinting,
		"grounded": is_on_floor(),
		"firing": is_firing,
		"reloading": _reloading,
		"weapon": weapon_idx,
		"character_id": CharacterData.selected(),
		"dead": is_dead,
		"seated": current_vehicle != null,
		"vehicle_id": vehicle_id,
		"seat": current_seat
	}

func _broadcast_network_state_tick(delta: float) -> void:
	if not GameState.is_multiplayer:
		return
	_net_sync_timer += delta
	if _net_sync_timer < 0.066:
		return
	_net_sync_timer = 0.0
	NetworkManager.broadcast_player_snapshot(get_network_snapshot())

func _handle_player_collision_physics(delta: float) -> void:
	var col_count: int = get_slide_collision_count()
	for i in range(col_count):
		var col := get_slide_collision(i)
		if col == null:
			continue
		var n := col.get_normal()
		var other := col.get_collider()
		if absf(n.y) < 0.45:
			var push_dir := Vector3(n.x, 0.0, n.z)
			if push_dir.length_squared() < 0.01:
				continue
			push_dir = push_dir.normalized()
			if other is RigidBody3D:
				(other as RigidBody3D).apply_central_impulse(-push_dir * 130.0 * delta)
				continue
			# Solid bump against bots/players: gentle push-apart so nobody passes through
			if other is CharacterBody3D and other != self:
				velocity.x += push_dir.x * 2.4 * delta * 5.0
				velocity.z += push_dir.z * 2.4 * delta * 5.0
			# Sprinting straight into a solid wall gives a realistic micro-thud
			elif _bump_cd <= 0.0 and is_sprinting and velocity.dot(-push_dir) > 4.2:
				_bump_cd = 0.45
				_shake_amount = maxf(_shake_amount, 0.032)
				GameState.vibrate(18)

func interact() -> void:
	_context_timer = 0.0
	if not is_instance_valid(_nearby_door): _nearby_door = null
	if not is_instance_valid(_nearby_vehicle): _nearby_vehicle = null
	if current_vehicle == null and _near_bomb: interact_bomb()
	elif current_vehicle == null and _nearby_door != null: interact_door()
	elif current_vehicle == null and _nearby_vehicle == null and _nearby_civilian != null: talk_to_civilian()
	else: interact_vehicle()

func talk_to_civilian() -> void:
	if is_dead or current_vehicle != null or not is_instance_valid(_nearby_civilian):
		return
	GameState.show_toast(_nearby_civilian.talk(self), Color(1.0, 0.95, 0.8))

# الباب المغلق يفتح عند المشي نحوه، ويبقى زر الباب للإغلاق
func _auto_open_door() -> void:
	if current_vehicle != null or is_dead or move_input.y > -0.3:
		return
	for dr in get_tree().get_nodes_in_group("doors"):
		if dr is DoorController and not dr.is_open:
			var to: Vector3 = dr.global_transform * Vector3(dr.door_width * 0.5, 0.0, 0.0) - global_position
			if absf(to.y) < 2.0:
				to.y = 0.0
				if to.length() < 1.8 and (-global_transform.basis.z).dot(to.normalized()) > 0.6:
					dr.set_open(true, true, false)

func _update_nearby_civilian() -> void:
	var found: Civilian = null
	if current_vehicle == null and not is_dead:
		var crowd := get_tree().get_first_node_in_group("civilian_manager") as CivilianManager
		if crowd:
			found = crowd.nearest(global_position, 2.8)
	_nearby_civilian = found
	civilian_nearby.emit(found != null and _nearby_vehicle == null and _nearby_door == null and not _near_bomb)

func _update_context_interactions() -> void:
	_nearby_vehicle = null
	_nearby_door = null
	_near_bomb = false
	var prompt := ""
	if current_vehicle != null:
		var seat_txt := "السائق" if current_seat == 0 else "راكب %d" % current_seat
		prompt = "%s — %s" % [current_vehicle.display_name_ar, seat_txt]
		context_changed.emit(prompt, false, false, false, true, current_seat)
		return

	var best_v_dist := 4.8
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v is VehicleController and not v.is_destroyed:
			var d := global_position.distance_to(v.global_position)
			if d < best_v_dist:
				best_v_dist = d
				_nearby_vehicle = v

	var best_d_dist := 3.4
	for dr in get_tree().get_nodes_in_group("doors"):
		if dr is DoorController:
			var d := global_position.distance_to(dr.global_position)
			if d < best_d_dist:
				best_d_dist = d
				_nearby_door = dr

	if GameState.game_mode == GameState.GameMode.BOMB:
		var bomb_nodes := get_tree().get_nodes_in_group("bomb_site")
		if bomb_nodes.size() > 0 and bomb_nodes[0] is Node3D:
			if global_position.distance_to((bomb_nodes[0] as Node3D).global_position) < 4.0:
				_near_bomb = true

	if _near_bomb:
		if GameState.bomb_state == "idle":
			prompt = "موقع القنبلة — جاهز للزرع"
		elif GameState.bomb_state == "planted":
			var action := "دافع عنها" if GameState.bomb_team == team else "إبطال"
			prompt = "القنبلة مزروعة! (%.0f ث) — %s" % [GameState.bomb_time_left, action]
	elif _nearby_vehicle != null:
		prompt = "ركوب: %s" % _nearby_vehicle.display_name_ar
	elif _nearby_door != null:
		prompt = "إغلاق الباب" if _nearby_door.is_open else "فتح الباب"
	var near_s := false
	for sh in get_tree().get_nodes_in_group("shop_hub"):
		if sh is Node3D and global_position.distance_to(sh.global_position) < 9.0:
			near_s = true
			break
	if near_s != _near_shop:
		_near_shop = near_s
		shop_proximity_changed.emit(_near_shop)
	if near_s and prompt == "":
		prompt = "اضغط متجر لشراء أسلحة أو طلب عمال بناء"
	context_changed.emit(prompt, _nearby_vehicle != null, _nearby_door != null, _near_bomb, false, -1)

func interact_bomb() -> void:
	if not _near_bomb:
		return
	if GameState.is_multiplayer:
		NetworkManager.request_bomb_interaction(team)
		return
	if get_tree().current_scene and get_tree().current_scene.has_method("trigger_bomb_interact"):
		get_tree().current_scene.trigger_bomb_interact(team)

func interact_vehicle() -> void:
	_context_timer = 0.0
	if not is_instance_valid(_nearby_vehicle): _nearby_vehicle = null
	if current_vehicle != null:
		# بعد النزول ينظر اللاعب باتجاه مقدمة المركبة
		rotation.y = current_vehicle.rotation.y + PI
		head.rotation.x = 0.0
		var exit_pos := current_vehicle.exit_seat(self)
		current_vehicle = null
		current_seat = -1
		vehicle_reverse_mode = false
		if camera:
			camera.top_level = false
			camera.transform = Transform3D.IDENTITY
		if _body_col:
			_body_col.disabled = false
		global_position = exit_pos
		_update_sniper_scope()
		return
	if _nearby_vehicle != null:
		CrashTrace.mark("ركوب مركبة")
		var seat := _nearby_vehicle.try_enter(self)
		if seat != -1:
			current_vehicle = _nearby_vehicle
			current_seat = seat
			vehicle_reverse_mode = false
			vehicle_throttle = 0.0
			vehicle_steer = 0.0
			is_crouching = false
			is_sprinting = false
			is_ads = false
			_update_sniper_scope()

func move_to_free_seat() -> void:
	if current_vehicle != null:
		current_seat = current_vehicle.switch_seat(self)

func switch_vehicle_seat() -> void:
	var net := get_tree().get_first_node_in_group("vehicle_net") as VehicleNet
	if GameState.is_multiplayer:
		if current_vehicle == null:
			return
		var vid := int(current_vehicle.get_meta("net_id", -1))
		# إن كان مقعد السائق فارغاً، اطلب الانتقال إليه مباشرة عبر المضيف دون تغيير محلي.
		if current_seat > 0 and current_vehicle.seats.size() > 0 and (current_vehicle.seats[0] == null or not is_instance_valid(current_vehicle.seats[0])):
			NetworkManager.request_seat_change(vid, 0)
			GameState.show_toast("جارٍ طلب مقعد السائق…")
			return
		# انتقال إلى أول مقعد فارغ (للراكب أو السائق) عبر اعتماد المضيف دون تعديل محلي.
		if current_seat == 0:
			for idx in range(1, current_vehicle.seats.size()):
				if current_vehicle.seats[idx] == null or not is_instance_valid(current_vehicle.seats[idx]):
					NetworkManager.request_seat_change(vid, idx)
					GameState.show_toast("جارٍ الانتقال إلى مقعد فارغ…")
					return
			GameState.show_toast("لا يوجد مقعد فارغ في المركبة")
			return
		# وجود سائق: نرسل طلب موافقة
		if net != null and net.request_swap():
			return
		for idx in range(current_vehicle.seats.size()):
			if idx != current_seat and (current_vehicle.seats[idx] == null or not is_instance_valid(current_vehicle.seats[idx])):
				NetworkManager.request_seat_change(vid, idx)
				GameState.show_toast("جارٍ الانتقال إلى مقعد فارغ…")
				return
		GameState.show_toast("لا يوجد مقعد فارغ أو سائق متصل للمبادلة")
		return
	if current_vehicle != null:
		current_seat = current_vehicle.switch_seat(self)
		vehicle_reverse_mode = false

func toggle_vehicle_reverse() -> void:
	if current_vehicle == null or current_seat != 0:
		return
	vehicle_reverse_mode = not vehicle_reverse_mode
	AudioManager.play("ui_click", -5.0, 0.85 if vehicle_reverse_mode else 1.05)
	streak_achieved.emit("تم تعشيق ترس الرجوع" if vehicle_reverse_mode else "تم تعشيق السير الأمامي")

func honk_vehicle() -> void:
	if current_vehicle != null:
		current_vehicle.honk()

func toggle_vehicle_camera() -> void:
	GameState.vehicle_camera_mode = 1 if GameState.vehicle_camera_mode == 0 else 0
	GameState.save_settings()
	AudioManager.play("ui_click", -6.0, 1.1 if GameState.vehicle_camera_mode == 1 else 0.95)

func _update_stealth_state() -> void:
	if current_vehicle != null:
		is_hidden = false
		if _last_stealth_label != "مكشوف (مركبة)":
			_last_stealth_label = "مكشوف (مركبة)"
			stealth_changed.emit(false, _last_stealth_label)
		return
	var space := get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.4, 0), global_position + Vector3(0, 5.2, 0))
	rq.collision_mask = 1
	rq.exclude = [self]
	is_indoors = not space.intersect_ray(rq).is_empty()
	var moving_fast := Vector2(velocity.x, velocity.z).length() > 6.0
	var hidden_now := (in_cover_zone and not is_firing) or (is_crouching and is_indoors and not is_firing) or (is_crouching and not moving_fast and GameState.time_of_day == 2 and not is_firing)
	is_hidden = hidden_now
	var lbl := "متخفّي (ساتر)" if in_cover_zone and not is_firing else ("متخفّي (داخل بيت)" if hidden_now and is_indoors else ("متخفّي (ظلام)" if hidden_now else ("حذر (منحني)" if is_crouching else "ظاهر")))
	if lbl != _last_stealth_label:
		_last_stealth_label = lbl
		stealth_changed.emit(is_hidden, lbl)

func interact_door() -> void:
	_context_timer = 0.0
	if is_instance_valid(_nearby_door):
		if is_sprinting:
			_nearby_door.kick_open(team)
		else:
			_nearby_door.toggle(team, false)

func get_vehicle_input() -> Vector2:
	return Vector2(vehicle_steer, vehicle_throttle)

func force_enter_vehicle(vehicle: VehicleController, seat_index: int) -> bool:
	if vehicle == null or not is_instance_valid(vehicle) or seat_index < 0 or seat_index >= vehicle.seats.size() or vehicle.is_destroyed:
		return false
	current_vehicle = vehicle
	current_seat = seat_index
	vehicle_reverse_mode = false
	vehicle_throttle = 0.0
	vehicle_steer = 0.0
	velocity = Vector3.ZERO
	is_crouching = false
	is_sprinting = false
	is_ads = false
	if _body_col:
		_body_col.disabled = true
	if camera and not camera.top_level:
		camera.top_level = true
	_update_sniper_scope()
	return true

func force_eject_from_vehicle(exit_pos: Vector3) -> void:
	current_vehicle = null
	current_seat = -1
	vehicle_reverse_mode = false
	if camera:
		camera.top_level = false
		camera.transform = Transform3D.IDENTITY
	if _body_col:
		_body_col.disabled = false
	global_position = exit_pos

func _finish_reload() -> void:
	_reloading = false
	reload_progress.emit(1.0, false)
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var mag_max: int = int(w["mag_size"])
	var need: int = mag_max - mag_ammo[weapon_idx]
	var take: int = mini(need, reserve_ammo[weapon_idx])
	mag_ammo[weapon_idx] += take
	reserve_ammo[weapon_idx] -= take
	_emit_stats()

func _try_fire() -> void:
	if current_vehicle != null and current_seat == 0:
		return
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	if mag_ammo[weapon_idx] <= 0:
		if GameState.auto_reload:
			start_reload()
		return
	mag_ammo[weapon_idx] -= 1
	CrashTrace.mark("إطلاق: " + str(w["name_ar"]))
	_emit_player_world_noise(34.0 if str(w["name_ar"]).contains("قناص") else 28.0)
	_fire_cooldown = float(w["fire_rate"])
	AudioManager.play(str(w["sfx_shot"]), -5.5, randf_range(0.96, 1.05))
	GameState.vibrate(16)
	if muzzle_flash: muzzle_flash.visible = true
	pass # ضوء الفوهة ملغى للأداء
	_flash_timer = 0.055
	var rec := float(w["recoil"]) * (0.50 if is_ads else 1.0)
	head.rotation.x = clampf(head.rotation.x + rec, deg_to_rad(-75.0), deg_to_rad(75.0))
	_shake_amount = maxf(_shake_amount, rec * 1.25)
	_weapon_kick = clampf(_weapon_kick + 0.075, 0.0, 0.14)

	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var fwd := -camera.global_transform.basis.z.normalized()
	var pellets: int = int(w["pellets"])
	var spread: float = float(w["spread"]) * (0.28 if is_ads else 1.0)
	var rng_dist: float = float(w["range"])
	var base_dmg: int = int(roundf(float(w["damage"]) * (1.0 + 0.08 * Progress.level("damage"))))

	var any_hit := false
	var any_kill := false
	var any_headshot := false
	var tracer_end := origin + fwd * minf(rng_dist, 75.0)
	for p in range(pellets):
		var dir := (fwd + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * rng_dist)
		q.exclude = [self]
		if current_vehicle != null:
			q.exclude.append(current_vehicle)
		var res := space.intersect_ray(q)
		if res.size() > 0:
			var hit_pos: Vector3 = res["position"]
			tracer_end = hit_pos
			var col_obj = res["collider"]
			if col_obj != null and col_obj.has_method("take_damage"):
				var was_enemy := true
				if "team" in col_obj and col_obj.team == team:
					was_enemy = false
				if was_enemy:
					# Headshots apply consistently to bots and networked human players.
					var is_hs: bool = col_obj is Node3D and (col_obj as Node3D).is_in_group("combatants") and (hit_pos.y - (col_obj as Node3D).global_position.y >= float(col_obj.get("head_height") if col_obj.get("head_height") != null else 1.34))
					var range_factor := clampf(1.0 - maxf(0.0, origin.distance_to(hit_pos) - rng_dist * 0.42) / maxf(1.0, rng_dist * 1.35), 0.58, 1.0)
					var dmg := maxi(1, int(roundf(float(base_dmg) * range_factor * (2.0 if is_hs else 1.0))))
					var killed := false
					if col_obj.has_method("take_damage_check"):
						killed = col_obj.take_damage_check(dmg, self)
					else:
						col_obj.take_damage(dmg, self)
					any_hit = true
					if is_hs:
						any_headshot = true
					if killed:
						any_kill = true
						var f_is_zombie: bool = ("team" in col_obj and str(col_obj.team) == "zombie")
						if is_hs:
							GameState.match_headshots += 1
							GameState.total_headshots += 1
							streak_achieved.emit("إصابة رأسية! ×2")
							GameState.add_money(110 if f_is_zombie else 150, "إصابة رأسية!")
						else:
							_register_kill_streak()
							GameState.add_money(60 if f_is_zombie else 100, "قتل زومبي" if f_is_zombie else "قتل عدو")
			_spawn_impact_dot(hit_pos)
	if muzzle_flash:
		_spawn_tracer(muzzle_flash.global_position, tracer_end)
	if GameState.is_multiplayer:
		NetworkManager.broadcast_shot(muzzle_flash.global_position if muzzle_flash else origin, tracer_end)
	if any_hit:
		AudioManager.play("hit_marker", -1.0, 1.35 if any_headshot else (1.2 if any_kill else 1.0))
		hit_confirmed.emit(any_kill, any_headshot)
		if any_kill:
			GameState.vibrate(55)
	_emit_stats()

func _spawn_tracer(start_p: Vector3, end_p: Vector3) -> void:
	Fx.tracer(get_tree(), start_p, end_p)

func _spawn_impact_dot(pos: Vector3) -> void:
	Fx.puff(get_tree(), pos, 0.08, Color(1.0, 0.78, 0.25), 0.16)

func _prewarm_fx() -> void:
	if camera == null or not is_inside_tree():
		return
	Fx.prewarm(get_tree(), camera.global_position - camera.global_transform.basis.z * 3.0)
	if muzzle_flash:
		muzzle_flash.visible = true
		_flash_timer = 0.2

func add_camera_shake(strength: float) -> void:
	_shake_amount = maxf(_shake_amount, strength)

func _on_peer_damage_received(target_peer_id: int, amount: int, attacker_name: String, attacker_team: String) -> void:
	if target_peer_id == NetworkManager.get_my_peer_id():
		_apply_damage_raw(amount, attacker_name, attacker_team)

func take_damage(amount: int, attacker: Node = null) -> void:
	var k_name := "سقوط مرتفع" if attacker == null else "العدو"
	var k_team := "red" if team == "blue" else "blue"
	if attacker != null and "display_name" in attacker:
		k_name = str(attacker.display_name)
	if attacker != null and "team" in attacker:
		k_team = str(attacker.team)
	_apply_damage_raw(amount, k_name, k_team)

func _apply_damage_raw(amount: int, attacker_name: String, attacker_team: String) -> void:
	if is_dead or not GameState.match_active or GameState.game_mode == GameState.GameMode.FREE_ROAM:
		return
	var rem := amount
	if armor > 0:
		var absorb: int = mini(armor, int(rem * 0.6))
		armor -= absorb
		rem -= absorb
	hp -= rem
	# REALISTIC: Taking a hit directly drains player Energy/Stamina and can cause Bleeding!
	_drain_energy(float(amount) * 0.65, 1.3)
	var bleed_chance := (0.32 if armor <= 0 else 0.10)
	if not is_bleeding and amount >= 10 and randf() < bleed_chance:
		is_bleeding = true
		bleeding_severity = clampi(int(amount / 22), 1, 3)
		_bleed_tick_timer = 1.8
		streak_achieved.emit("إصابة خطيرة: نزيف بدرجة %d — استخدم ضمادة" % bleeding_severity)
	_shake_amount = maxf(_shake_amount, 0.05)
	GameState.vibrate(45)
	damaged.emit(amount)
	if hp <= 0:
		hp = 0
		_die_raw(attacker_name, attacker_team)
	_emit_stats()

func _die_raw(k_name: String, k_team: String) -> void:
	is_dead = true
	_kill_streak = 0
	_respawn_timer = 3.0
	is_firing = false
	is_ads = false
	if _fp_body:
		_fp_body.visible = false
	_update_sniper_scope()
	GameState.total_deaths += 1
	GameState.match_deaths += 1
	if current_vehicle != null:
		var exit_p := current_vehicle.exit_seat(self)
		current_vehicle = null
		current_seat = -1
		vehicle_reverse_mode = false
		global_position = exit_p
	if _body_col:
		_body_col.disabled = false
	GameState.add_kill(k_team, k_name, display_name)
	if GameState.is_multiplayer:
		NetworkManager.broadcast_kill(k_team, k_name, display_name)
	player_died.emit()
	_broadcast_network_state_tick(0.07)

func respawn() -> void:
	is_dead = false
	hp = max_hp
	armor = base_armor
	velocity = Vector3.ZERO
	is_crouching = false
	energy = max_energy
	grenades = maxi(grenades, 2)
	bandages = maxi(bandages, 2)
	medkits = maxi(medkits, 1)
	energy_drinks = maxi(energy_drinks, 1)
	is_bleeding = false
	bleeding_severity = 0
	_bleed_tick_timer = 0.0
	_boost_timer = 0.0
	if _body_col:
		_body_col.disabled = false
	global_position = spawn_pos + Vector3(randf_range(-2.0, 2.0), 0.2, randf_range(-2.0, 2.0))
	_init_weapons()
	_emit_stats()

func apply_pickup(kind: String) -> bool:
	if kind == "medkit":
		if hp >= max_hp and energy >= max_energy - 2.0 and bandages >= max_bandages and medkits >= max_medkits:
			return false
		hp = mini(max_hp, hp + 45)
		energy = minf(max_energy, energy + 40.0)
		bandages = mini(max_bandages, bandages + 1)
		medkits = mini(max_medkits, medkits + 1)
		is_bleeding = false
		bleeding_severity = 0
		_emit_stats()
		return true
	elif kind == "water":
		if water_bottles >= max_water_bottles:
			return false
		water_bottles += 1
		_emit_stats()
		return true
	elif kind == "ration":
		if rations >= max_rations:
			return false
		rations += 1
		_emit_stats()
		return true
	elif kind == "energy_drink":
		if energy_drinks >= max_energy_drinks and energy >= max_energy - 2.0:
			return false
		energy_drinks = mini(max_energy_drinks, energy_drinks + 1)
		energy = minf(max_energy, energy + 25.0)
		_emit_stats()
		return true
	elif kind == "repair_kit":
		if repair_kits >= max_repair_kits:
			return false
		repair_kits = mini(max_repair_kits, repair_kits + 1)
		_emit_stats()
		return true
	elif kind == "armor":
		if armor >= armor_cap(): return false
		armor = mini(armor_cap(), armor + 50)
		_emit_stats()
		return true
	elif kind == "grenade":
		if grenades >= max_grenades: return false
		grenades = mini(max_grenades, grenades + 2)
		_emit_stats()
		return true
	elif kind == "ammo":
		var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
		var rmax: int = int(w["reserve_max"])
		if reserve_ammo[weapon_idx] >= rmax: return false
		reserve_ammo[weapon_idx] = mini(rmax, reserve_ammo[weapon_idx] + int(w["mag_size"]) * 2)
		_emit_stats()
		return true
	elif kind == "cash":
		var amounts := [75, 100, 125, 150, 200]
		var reward: int = int(amounts[randi() % amounts.size()])
		GameState.add_money(reward, "حزمة نقود!")
		return true
	elif kind.begins_with("weapon_"):
		var wid: String = kind.trim_prefix("weapon_")
		var wi: int = WeaponData.find_index_by_id(wid)
		if wi >= 0:
			var winfo: Dictionary = WeaponData.WEAPONS[wi]
			var newly: bool = GameState.unlock_weapon(wi)
			mag_ammo[wi] = int(winfo["mag_size"])
			reserve_ammo[wi] = int(winfo["reserve_max"])
			if newly:
				equip_weapon(wi)
				GameState.show_toast("غنيمة سلاح: " + str(winfo["name_ar"]), Color(0.35, 0.92, 1.0))
			else:
				GameState.add_money(65, "ذخيرة " + str(winfo["name_ar"]))
			_emit_stats()
			return true
	return false

func buy_shop_supply(item_key: String) -> bool:
	if item_key == "ammo":
		var cur: Dictionary = WeaponData.WEAPONS[weapon_idx]
		if mag_ammo[weapon_idx] >= int(cur["mag_size"]) and reserve_ammo[weapon_idx] >= int(cur["reserve_max"]):
			GameState.show_toast("الذخيرة ممتلئة")
			return false
		if not GameState.spend_money(50, "شراء ذخيرة"):
			return false
		var wi: int = weapon_idx
		var winfo: Dictionary = WeaponData.WEAPONS[wi]
		mag_ammo[wi] = int(winfo["mag_size"])
		reserve_ammo[wi] = int(winfo["reserve_max"])
		GameState.show_toast("تمت تعبئة الذخيرة بالكامل!", Color(0.45, 1.0, 0.55))
		AudioManager.play("pickup", -1.0)
		_emit_stats()
		return true
	elif item_key == "medkit":
		if hp >= max_hp and medkits >= max_medkits and not is_bleeding:
			GameState.show_toast("لا تحتاج إسعافاً الآن")
			return false
		if not GameState.spend_money(80, "شراء حقيبة إسعاف"):
			return false
		hp = mini(max_hp, hp + 50)
		medkits = mini(max_medkits, medkits + 1)
		is_bleeding = false
		GameState.show_toast("تم شراء حقيبة إسعاف", Color(0.45, 1.0, 0.55))
		AudioManager.play("pickup", -1.0)
		_emit_stats()
		return true
	elif item_key == "armor":
		if armor >= armor_cap():
			GameState.show_toast("الدرع ممتلئ")
			return false
		if not GameState.spend_money(100, "شراء درع"):
			return false
		armor = mini(armor_cap(), armor + 60)
		GameState.show_toast("تم تجهيز الدرع (+60)", Color(0.40, 0.82, 1.0))
		AudioManager.play("pickup", -1.0)
		_emit_stats()
		return true
	elif item_key == "grenade":
		if grenades >= max_grenades:
			GameState.show_toast("القنابل ممتلئة")
			return false
		if not GameState.spend_money(75, "شراء قنابل"):
			return false
		grenades = mini(max_grenades, grenades + 2)
		GameState.show_toast("تم شراء قنبلتين يدويتين", Color(1.0, 0.65, 0.25))
		AudioManager.play("pickup", -1.0)
		_emit_stats()
		return true
	elif item_key == "repair":
		if repair_kits >= max_repair_kits:
			GameState.show_toast("عدة الإصلاح ممتلئة")
			return false
		if not GameState.spend_money(90, "شراء عدة إصلاح"):
			return false
		repair_kits = mini(max_repair_kits, repair_kits + 1)
		GameState.show_toast("تم شراء عدة إصلاح للمركبات", Color(0.35, 0.95, 0.95))
		AudioManager.play("pickup", -1.0)
		_emit_stats()
		return true
	return false

func on_weapon_purchased(w_idx: int) -> void:
	var wi: int = clampi(w_idx, 0, WeaponData.WEAPONS.size() - 1)
	var winfo: Dictionary = WeaponData.WEAPONS[wi]
	mag_ammo[wi] = int(winfo["mag_size"])
	reserve_ammo[wi] = int(winfo["reserve_max"])
	equip_weapon(wi)
	AudioManager.play("pickup", -1.0)
	_emit_stats()

func _stats_signature() -> Array:
	return [hp, armor, int(roundf(energy)), weapon_idx, mag_ammo[weapon_idx], reserve_ammo[weapon_idx], _reloading, grenades, bandages, medkits, energy_drinks, repair_kits, smoke_grenades, is_bleeding, int(roundf(hydration)), int(roundf(hunger)), water_bottles, rations]

func _emit_stats() -> void:
	_stats_last = _stats_signature()
	_stats_skips = 0
	var w: Dictionary = WeaponData.WEAPONS[weapon_idx]
	stats_changed.emit(hp, armor, int(roundf(energy)), mag_ammo[weapon_idx], reserve_ammo[weapon_idx], str(w["name_ar"]), grenades, bandages, _reloading, weapon_idx)
	inventory_changed.emit(medkits, bandages, energy_drinks, repair_kits, smoke_grenades, grenades, is_bleeding)
	survival_changed.emit(int(roundf(hydration)), int(roundf(hunger)))
	supplies_changed.emit(water_bottles, rations)
