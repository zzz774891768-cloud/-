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
var grounded: bool = true
var seated_vehicle_id: int = -1
var seat_index: int = -1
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

	_set_character_model(_pick_team_model(team))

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

func _pick_team_model(t: String) -> String:
	match t:
		"blue": return "res://assets/models/characters/swat.glb"
		"green": return "res://assets/models/characters/soldier.glb"
		_: return "res://assets/models/characters/soldier.glb"

func _set_character_model(path: String) -> void:
	if path.is_empty() or path == _model_path:
		return
	if _model != null and is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
	_model = null
	_anim_player = null
	_model_path = path
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var instance := packed.instantiate() as Node3D
	if instance == null:
		return
	ModelUtils.fit_to_height(instance, 1.82, true)
	instance.rotation_degrees = Vector3(0, 180, 0)
	add_child(instance)
	_model = instance
	_weapon_attachment = null
	_weapon_holder = null
	_applied_weapon_idx = -1
	_anim_player = _find_anim_player(instance)
	_rebuild_remote_weapon()
	if _anim_player:
		for animation_name in _anim_player.get_animation_list():
			if animation_name.to_lower().contains("idle_gun"):
				_anim_player.play(animation_name)
				break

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
	_target_pos = pos_value
	var vel_value: Variant = snapshot.get("velocity", Vector3.ZERO)
	_target_velocity = vel_value if typeof(vel_value) == TYPE_VECTOR3 else Vector3.ZERO
	# تُستخدم السرعة أيضاً لحساب التخفي والحركة، رغم أن الشخصية البعيدة لا تقود الفيزياء.
	velocity = _target_velocity
	_target_yaw = float(snapshot.get("yaw", rotation.y))
	_target_pitch = float(snapshot.get("pitch", 0.0))
	hp = int(snapshot.get("hp", hp))
	armor = int(snapshot.get("armor", armor))
	is_dead = bool(snapshot.get("dead", hp <= 0))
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
			_set_character_model(CharacterData.model_path(character_id))
	elif character_id < 0:
		_set_character_model(_pick_team_model(team))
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

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _rebuild_remote_weapon() -> void:
	if _weapon_attachment != null and is_instance_valid(_weapon_attachment):
		_weapon_attachment.queue_free()
	elif _weapon_holder != null and is_instance_valid(_weapon_holder):
		# في نماذج GLB التي لا تملك عظمة يد، يكون السلاح ابناً مباشراً للمجسم.
		# احذف السلاح السابق عند التبديل حتى لا تتراكم أسلحة مخفية فوق بعضها.
		_weapon_holder.queue_free()
	_weapon_attachment = null
	_weapon_holder = null
	_applied_weapon_idx = weapon_idx
	if _model == null or not is_instance_valid(_model) or weapon_idx < 0 or weapon_idx >= WeaponData.WEAPONS.size():
		return
	var weapon_info: Dictionary = WeaponData.WEAPONS[weapon_idx]
	var path := str(weapon_info.get("model", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var packed := ModelUtils.load_scene(path)
	if packed == null:
		return
	var gun := packed.instantiate() as Node3D
	if gun == null:
		return
	var box := ModelUtils.compute_local_aabb(gun)
	var desired_len := float(weapon_info.get("desired_len", 0.62))
	var size := desired_len / maxf(0.001, box.size.x)
	var skeleton := _find_skeleton(_model)
	if skeleton == null:
		_model.add_child(gun)
		gun.position = Vector3(0.28, 1.18, -0.22)
		gun.rotation_degrees = Vector3(0, 90, 0)
		gun.scale = Vector3.ONE * size
		_weapon_holder = gun
		push_warning("لم يُعثر على Skeleton3D للشخصية البعيدة؛ استُخدم موضع حمل احتياطي للسلاح.")
		return
	var bone := -1
	for bone_name in ["Wrist.R", "Wrist_R", "Hand.R", "Hand_R", "LowerArm.R", "LowerArm_R"]:
		bone = skeleton.find_bone(str(bone_name))
		if bone >= 0:
			break
	if bone < 0:
		_model.add_child(gun)
		gun.position = Vector3(0.28, 1.18, -0.22)
		gun.rotation_degrees = Vector3(0, 90, 0)
		gun.scale = Vector3.ONE * size
		_weapon_holder = gun
		push_warning("لم تُعثر عظمة يد متوافقة للشخصية البعيدة؛ استُخدم موضع حمل احتياطي للسلاح.")
		return
	# اختَر تحويل القبضة وفق المجسم الفعلي، لا لون الفريق؛ قد يختار لاعب أزرق شخصية الجندي.
	var character_model := "swat" if character_id == 1 else "soldier"
	var holder := Node3D.new()
	holder.name = "RemoteWeapon_%d" % weapon_idx
	holder.transform = ModelUtils.normalized_scaled_transform(BotClass.grip(character_model), size)
	var attachment := BoneAttachment3D.new()
	attachment.name = "RemoteWeaponAttachment"
	attachment.bone_name = skeleton.get_bone_name(bone)
	skeleton.add_child(attachment)
	attachment.add_child(holder)
	holder.add_child(gun)
	_weapon_attachment = attachment
	_weapon_holder = holder

func _find_animation(fragment: String) -> String:
	if _anim_player == null:
		return ""
	for anim_name in _anim_player.get_animation_list():
		if String(anim_name).to_lower().contains(fragment.to_lower()):
			return String(anim_name)
	return ""

func _update_remote_animation() -> void:
	if _anim_player == null:
		return
	var desired := "idle_gun"
	if is_dead:
		desired = "death"
	elif is_reloading:
		desired = "reload"
	elif is_firing:
		desired = "shoot"
	elif not grounded:
		desired = "jump"
	elif is_crouching:
		desired = "crouch"
	elif _target_velocity.length() > 6.0 or is_sprinting:
		desired = "run"
	elif _target_velocity.length() > 0.35:
		desired = "walk"
	var clip := _find_animation(desired)
	if clip.is_empty() and desired != "idle_gun":
		clip = _find_animation("idle_gun")
	if clip.is_empty():
		clip = _find_animation("idle")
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
	if _shape:
		_shape.disabled = value or is_dead
	if _model:
		_model.position.y += -0.55 if value else 0.55
	_update_remote_animation()

func set_cover_zone(inside: bool, source_id: int = -1) -> void:
	# Keep overlapping smoke/cover volumes independent; leaving one must not
	# reveal a player who is still inside another one.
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
	# حساب التمويه قد يستخدم direct_space_state؛ نفّذه في callback الفيزياء فقط.
	_stealth_refresh_timer -= delta
	if _stealth_refresh_timer <= 0.0:
		_stealth_refresh_timer = 0.18
		_update_remote_stealth()

func _process(delta: float) -> void:
	var share := clampf(12.0 * delta, 0.0, 1.0)
	if not seated and not is_dead:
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
