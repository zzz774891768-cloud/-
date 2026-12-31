class_name RemotePlayer
extends CharacterBody3D

var peer_id: int = 0
var display_name: String = "لاعب"
var team: String = "red"
var hp: int = 100
var armor: int = 0
var is_dead: bool = false
var is_hidden: bool = false
var in_cover_zone: bool = false
var _cover_sources: Dictionary = {}
var _stealth_refresh_timer: float = 0.0
var _target_pos: Vector3 = Vector3.ZERO
var _target_velocity: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var is_crouching: bool = false
var is_sprinting: bool = false
var is_firing: bool = false
var is_reloading: bool = false
var weapon_idx: int = 0
var character_id: int = -1
var _model_path: String = ""
var _applied_character_id: int = -1
var grounded: bool = true
var seated_vehicle_id: int = -1
var seat_index: int = -1
var _network_seated_vehicle: VehicleController = null
var _network_seat_offset := Vector3.ZERO
var _current_animation: String = ""
var _anim_player: AnimationPlayer = null
var _label: Label3D = null
var _team_dot_mat: StandardMaterial3D = null
var seated: bool = false
var _model: Node3D = null
var _shape: CollisionShape3D = null
var _weapon_attachment: BoneAttachment3D = null
var _weapon_holder: Node3D = null
var _applied_weapon_idx: int = -1

func _ready() -> void:
	add_to_group("remote_players")
	add_to_group("combatants")
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	_target_pos = global_position

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)
	_shape = col

	var initial_char := 1 if team == "blue" else 0
	_set_character_model(CharacterData.model_path(initial_char), initial_char)

	var dot := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.28
	dot.mesh = sph
	_team_dot_mat = StandardMaterial3D.new()
	_team_dot_mat.albedo_color = GameState.get_team_color(team)
	_team_dot_mat.emission_enabled = true
	_team_dot_mat.emission = _team_dot_mat.albedo_color
	dot.material_override = _team_dot_mat
	dot.position = Vector3(0, 2.08, 0)
	add_child(dot)

	_label = Label3D.new()
	_label.text = "%s (%s)" % [display_name, GameState.get_team_name(team)]
	_label.font_size = 32
	_label.modulate = GameState.get_team_color(team)
	_label.position = Vector3(0, 2.38, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_label)

func _set_character_model(path: String, char_idx: int) -> void:
	var safe_char := clampi(char_idx, 0, CharacterData.CHARACTERS.size() - 1)
	if path.is_empty():
		return
	# إن كان المجسم نفسه محمّلاً، طبّق الألوان والعتاد فقط دون إعادة بناء الهيكل العظمي.
	if path == _model_path and _model != null and is_instance_valid(_model):
		if _applied_character_id != safe_char:
			CharacterData.apply_appearance(_model, safe_char)
			_applied_character_id = safe_char
			_applied_weapon_idx = -1
			_rebuild_remote_weapon()
		return
	if _model != null and is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
	_model = null
	_anim_player = null
	_model_path = path
	_applied_character_id = -1
	_current_animation = ""
	if not ResourceLoader.exists(path):
		return
	var packed := ModelUtils.load_scene(path)
	if packed == null:
		return
	var instance := packed.instantiate() as Node3D
	if instance == null:
		return
	ModelUtils.fit_to_height(instance, 1.82, true)
	instance.rotation_degrees = Vector3(0, 180, 0)
	instance.position.y = -0.55 if seated else 0.0
	add_child(instance)
	_model = instance
	_weapon_attachment = null
	_weapon_holder = null
	_applied_weapon_idx = -1
	CharacterData.apply_appearance(instance, safe_char)
	_applied_character_id = safe_char
	_anim_player = _find_anim_player(instance)
	CharacterData.configure_animations(_anim_player)
	_rebuild_remote_weapon()
	var idle_clip := CharacterData.find_clip(_anim_player, "idle")
	if not idle_clip.is_empty() and _anim_player != null:
		_current_animation = idle_clip
		_anim_player.play(idle_clip)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

func apply_network_snapshot(snapshot: Dictionary) -> void:
	var pos_value: Variant = snapshot.get("pos", global_position)
	if typeof(pos_value) != TYPE_VECTOR3:
		return
	var was_dead := is_dead
	_target_pos = pos_value
	var vel_value: Variant = snapshot.get("velocity", Vector3.ZERO)
	_target_velocity = vel_value if typeof(vel_value) == TYPE_VECTOR3 else Vector3.ZERO
	velocity = _target_velocity
	_target_yaw = float(snapshot.get("yaw", rotation.y))
	_target_pitch = float(snapshot.get("pitch", 0.0))
	hp = int(snapshot.get("hp", hp))
	armor = int(snapshot.get("armor", armor))
	is_dead = bool(snapshot.get("dead", hp <= 0))
	if was_dead and not is_dead:
		_current_animation = ""
		if _anim_player != null:
			_anim_player.stop()
	team = str(snapshot.get("team", team))
	display_name = str(snapshot.get("name", display_name))
	is_crouching = bool(snapshot.get("crouching", false))
	is_sprinting = bool(snapshot.get("sprinting", false))
	is_firing = bool(snapshot.get("firing", false))
	is_reloading = bool(snapshot.get("reloading", false))
	weapon_idx = clampi(int(snapshot.get("weapon", weapon_idx)), 0, WeaponData.WEAPONS.size() - 1)
	if snapshot.has("character_id") and int(snapshot.get("character_id", -1)) >= 0:
		var incoming_character := clampi(int(snapshot.get("character_id", 0)), 0, CharacterData.CHARACTERS.size() - 1)
		if incoming_character != character_id:
			character_id = incoming_character
			_set_character_model(CharacterData.model_path(character_id), character_id)
	elif character_id < 0:
		var fallback_char := 1 if team == "blue" else 0
		_set_character_model(CharacterData.model_path(fallback_char), fallback_char)
	grounded = bool(snapshot.get("grounded", true))
	seated_vehicle_id = int(snapshot.get("vehicle_id", -1))
	seat_index = int(snapshot.get("seat", -1))
	var snapshot_seated := bool(snapshot.get("seated", false))
	if snapshot_seated != seated:
		set_seated(snapshot_seated)
	var col := GameState.get_team_color(team)
	if _team_dot_mat:
		_team_dot_mat.albedo_color = col
		_team_dot_mat.emission = col
	if _label:
		_label.text = "%s (%s)" % [display_name, GameState.get_team_name(team)]
		_label.modulate = col
	if _shape:
		_shape.disabled = seated or is_dead
	if _applied_weapon_idx != weapon_idx or _weapon_holder == null or not is_instance_valid(_weapon_holder):
		_rebuild_remote_weapon()
	_update_remote_animation()

func _rebuild_remote_weapon() -> void:
	if _weapon_attachment != null and is_instance_valid(_weapon_attachment):
		_weapon_attachment.queue_free()
	elif _weapon_holder != null and is_instance_valid(_weapon_holder):
		_weapon_holder.queue_free()
	_weapon_attachment = null
	_weapon_holder = null
	_applied_weapon_idx = weapon_idx
	if _model == null or not is_instance_valid(_model) or weapon_idx < 0 or weapon_idx >= WeaponData.WEAPONS.size():
		return
	var char_idx := maxi(0, character_id)
	var attached := CharacterData.attach_weapon_to_model(_model, char_idx, weapon_idx)
	_weapon_attachment = attached.get("attachment") as BoneAttachment3D
	_weapon_holder = attached.get("holder") as Node3D

func _update_remote_animation() -> void:
	if _anim_player == null:
		return
	var speed := Vector2(_target_velocity.x, _target_velocity.z).length()
	var desired := "idle"
	if is_dead:
		desired = "death"
	elif is_reloading:
		desired = "reload"
	elif is_firing and (speed > 1.2 or is_sprinting):
		desired = "run_shoot"
	elif is_firing:
		desired = "shoot"
	elif not grounded and not seated:
		desired = "jump"
	elif is_crouching or seated:
		desired = "crouch"
	elif speed > 6.0 or is_sprinting:
		desired = "run"
	elif speed > 0.35:
		desired = "walk"
	var clip := CharacterData.find_clip(_anim_player, desired)
	if clip.is_empty():
		clip = CharacterData.find_clip(_anim_player, "idle")
	if not clip.is_empty() and clip != _current_animation:
		_current_animation = clip
		_anim_player.play(clip)

func apply_network_state(pos: Vector3, yaw: float, new_hp: int, new_team: String, new_name: String) -> void:
	apply_network_snapshot({"pos": pos, "yaw": yaw, "hp": new_hp, "team": new_team, "name": new_name, "dead": new_hp <= 0})

# داخل المركبة: تضعه المركبة في مقعده ولا يمشي وحده
func set_seated(value: bool) -> void:
	if seated == value:
		return
	seated = value
	if not seated:
		_network_seated_vehicle = null
		_network_seat_offset = Vector3.ZERO
	if _shape:
		_shape.disabled = value or is_dead
	if _model and is_instance_valid(_model):
		_model.position.y = -0.55 if value else 0.0
	_update_remote_animation()

func set_cover_zone(inside: bool, source_id: int = -1) -> void:
	if inside:
		_cover_sources[source_id] = true
	else:
		_cover_sources.erase(source_id)
	in_cover_zone = not _cover_sources.is_empty()
	_update_remote_stealth()

func _update_remote_stealth() -> void:
	if seated or is_dead or is_firing:
		is_hidden = false
		return
	var is_indoors := false
	if is_crouching and is_inside_tree() and get_world_3d() != null:
		var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 1.4, 0.0), global_position + Vector3(0.0, 5.2, 0.0))
		query.collision_mask = 1
		query.exclude = [self]
		is_indoors = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var moving_fast := Vector2(velocity.x, velocity.z).length() > 6.0
	is_hidden = in_cover_zone or (is_crouching and is_indoors) or (is_crouching and not moving_fast and GameState.time_of_day == 2)

func _physics_process(delta: float) -> void:
	_stealth_refresh_timer -= delta
	if _stealth_refresh_timer <= 0.0:
		_stealth_refresh_timer = 0.18
		_update_remote_stealth()

func bind_network_vehicle_seat(vehicle: VehicleController, offset: Vector3) -> void:
	_network_seated_vehicle = vehicle
	_network_seat_offset = offset

func _process(delta: float) -> void:
	var share := clampf(12.0 * delta, 0.0, 1.0)
	if seated and _network_seated_vehicle != null and is_instance_valid(_network_seated_vehicle):
		global_position = _network_seated_vehicle.to_global(_network_seat_offset)
		rotation.y = lerp_angle(rotation.y, _network_seated_vehicle.rotation.y, share)
	elif not seated and not is_dead:
		var extrapolation := _target_velocity * minf(delta, 0.08) * 0.35
		var destination := _target_pos + extrapolation
		global_position = global_position.lerp(destination, share)
		rotation.y = lerp_angle(rotation.y, _target_yaw, share)
	if _model:
		_model.rotation.x = lerpf(_model.rotation.x, clampf(_target_pitch * 0.45, -0.45, 0.45), share)

func take_damage(amount: int, attacker: Node = null) -> void:
	take_damage_check(amount, attacker)

func take_damage_check(amount: int, attacker: Node = null) -> bool:
	var a_name := GameState.player_name
	var a_team := GameState.player_team
	if attacker != null and "display_name" in attacker:
		a_name = str(attacker.display_name)
	if attacker != null and "team" in attacker:
		a_team = str(attacker.team)
	NetworkManager.send_damage_to_peer(peer_id, amount, a_name, a_team)
	return (hp - amount) <= 0
