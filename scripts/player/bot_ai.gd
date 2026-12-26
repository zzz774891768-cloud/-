class_name BotAI
extends CharacterBody3D

@export var display_name: String = "مقاتل"
@export var team: String = "red" # "blue", "red", or "zombie"
@export var is_zombie: bool = false
@export var max_hp: int = 85

var hp: int = 85
var is_dead: bool = false
var _respawn_timer: float = 0.0
var _fire_timer: float = 0.6
var _patrol_target: Vector3 = Vector3.ZERO
var _patrol_timer: float = 0.0
var _groan_timer: float = 4.0
var _anim_player: AnimationPlayer = null
var _model_root: Node3D = null
var spawn_pos: Vector3 = Vector3.ZERO
var gravity: float = 20.0

func _ready() -> void:
	add_to_group("bots")
	add_to_group("combatants")
	if is_zombie:
		add_to_group("zombies")
		team = "zombie"
		max_hp = 110
	hp = max_hp
	spawn_pos = global_position
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	_setup_collider_and_model()
	_pick_new_patrol()

func _setup_collider_and_model() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.44
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)

	_model_root = Node3D.new()
	add_child(_model_root)
	var mpath := "res://assets/models/zombies/zombie.glb" if is_zombie else ("res://assets/models/characters/swat.glb" if team == "blue" else "res://assets/models/characters/soldier.glb")
	if ResourceLoader.exists(mpath):
		var scene: PackedScene = load(mpath)
		if scene:
			var inst := scene.instantiate()
			inst.scale = Vector3.ONE * (0.98 if is_zombie else 0.95)
			inst.rotation_degrees = Vector3(0, 180, 0)
			_model_root.add_child(inst)
			_anim_player = _find_anim_player(inst)
			if not is_zombie:
				_tint_team_marker(inst)
	_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")

	# Overhead team dot indicator for fast friend/foe readability
	var dot := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.28
	dot.mesh = sph
	var mat := StandardMaterial3D.new()
	if team == "blue":
		mat.albedo_color = Color(0.22, 0.62, 1.0)
	elif team == "red":
		mat.albedo_color = Color(1.0, 0.28, 0.24)
	else:
		mat.albedo_color = Color(0.35, 0.95, 0.35)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	dot.material_override = mat
	dot.position = Vector3(0, 2.25, 0)
	add_child(dot)

func _tint_team_marker(_root: Node) -> void:
	# Keeps Quaternius clean PBR colors while ensuring clear overhead team indicator
	pass

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

func _play_anim(partial: String) -> void:
	if _anim_player == null:
		return
	var target := ""
	for n in _anim_player.get_animation_list():
		if n.to_lower().ends_with(partial.to_lower()) or n.to_lower().contains(partial.to_lower()):
			target = n
			break
	if target != "" and _anim_player.current_animation != target:
		_anim_player.play(target)

func _physics_process(delta: float) -> void:
	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			respawn()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	var target := _find_nearest_enemy()
	var diff_speed: float = [4.0, 4.9, 5.8][clamp(GameState.difficulty, 0, 2)]
	var move_spd: float = (4.2 if is_zombie else diff_speed)

	if target != null:
		var to_t := target.global_position - global_position
		var dist := Vector2(to_t.x, to_t.z).length()
		var dir := Vector3(to_t.x, 0.0, to_t.z).normalized()
		if dir.length() > 0.05:
			look_at(global_position + dir, Vector3.UP)

		if is_zombie:
			_groan_timer -= delta
			if _groan_timer <= 0.0:
				_groan_timer = randf_range(5.0, 9.0)
				AudioManager.play_3d("zombie_groan", global_position, -9.0, randf_range(0.85, 1.15))
			if dist > 1.75:
				velocity.x = dir.x * move_spd
				velocity.z = dir.z * move_spd
				_play_anim("ZombieRun" if dist < 14.0 else "ZombieWalk")
			else:
				velocity.x = 0.0
				velocity.z = 0.0
				_play_anim("ZombieBite")
				_fire_timer -= delta
				if _fire_timer <= 0.0:
					_fire_timer = 1.15
					if target.has_method("take_damage"):
						target.take_damage(16, self)
		else:
			if dist > 16.0:
				velocity.x = dir.x * move_spd
				velocity.z = dir.z * move_spd
				_play_anim("Run_Shoot" if dist < 28.0 else "Run")
			elif dist < 7.0:
				velocity.x = -dir.x * (move_spd * 0.55)
				velocity.z = -dir.z * (move_spd * 0.55)
				_play_anim("Run_Back")
			else:
				velocity.x = 0.0
				velocity.z = 0.0
				_play_anim("Idle_Gun_Shoot")
			# Shoot when within range and roughly visible
			_fire_timer -= delta
			if dist < 42.0 and _fire_timer <= 0.0:
				var cadence: float = [1.55, 1.05, 0.7][clamp(GameState.difficulty, 0, 2)]
				_fire_timer = cadence + randf_range(0.0, 0.35)
				_bot_shoot(target)
	else:
		_patrol_timer -= delta
		if _patrol_timer <= 0.0 or global_position.distance_to(_patrol_target) < 2.2:
			_pick_new_patrol()
		var pdir := (_patrol_target - global_position)
		pdir.y = 0.0
		if pdir.length() > 0.5:
			pdir = pdir.normalized()
			look_at(global_position + pdir, Vector3.UP)
			velocity.x = pdir.x * (move_spd * 0.6)
			velocity.z = pdir.z * (move_spd * 0.6)
			_play_anim("ZombieWalk" if is_zombie else "Walk")
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")

	move_and_slide()

func _pick_new_patrol() -> void:
	_patrol_timer = randf_range(4.0, 8.0)
	_patrol_target = Vector3(randf_range(-34.0, 34.0), global_position.y, randf_range(-34.0, 34.0))

func _find_nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_dist := 55.0
	for n in get_tree().get_nodes_in_group("combatants"):
		if n == self or not (n is Node3D):
			continue
		if "is_dead" in n and n.is_dead:
			continue
		if "team" in n and n.team == team:
			continue
		var d := global_position.distance_to(n.global_position)
		if d < best_dist:
			best_dist = d
			best = n
	return best

func _bot_shoot(target: Node3D) -> void:
	AudioManager.play_3d("shot_rifle", global_position, -7.0, randf_range(0.92, 1.08))
	var acc: float = [0.35, 0.55, 0.72][clamp(GameState.difficulty, 0, 2)]
	if randf() <= acc:
		var dmg: int = [6, 9, 13][clamp(GameState.difficulty, 0, 2)]
		if target.has_method("take_damage"):
			target.take_damage(dmg, self)

func take_damage(amount: int, attacker: Node = null) -> void:
	take_damage_check(amount, attacker)

func take_damage_check(amount: int, attacker: Node = null) -> bool:
	if is_dead:
		return false
	hp -= amount
	if hp <= 0:
		hp = 0
		_die(attacker)
		return true
	if not is_zombie:
		_play_anim("HitRecieve")
	return false

func _die(attacker: Node = null) -> void:
	is_dead = true
	_respawn_timer = 5.5 if is_zombie else 4.0
	collision_layer = 0
	if not is_zombie:
		_play_anim("Death")
	var k_team := "blue"
	var k_name := "مقاتل"
	if attacker != null and "team" in attacker:
		k_team = str(attacker.team)
	if attacker != null and "display_name" in attacker:
		k_name = str(attacker.display_name)
	if attacker is PlayerController:
		GameState.total_kills += 1
	if is_zombie:
		GameState.zombies_killed += 1
	GameState.add_kill(k_team, k_name, display_name)

func respawn() -> void:
	is_dead = false
	hp = max_hp
	collision_layer = 2
	global_position = spawn_pos + Vector3(randf_range(-2.5, 2.5), 0.2, randf_range(-2.5, 2.5))
	_pick_new_patrol()
	_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")
