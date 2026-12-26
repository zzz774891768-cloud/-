class_name BotAI
extends CharacterBody3D

signal zombie_defeated(bot: BotAI)

@export var display_name: String = "مقاتل"
@export var team: String = "red" # "blue", "red", "green", "yellow", or "zombie"
@export var is_zombie: bool = false
@export var max_hp: int = 85

var hp: int = 85
var is_dead: bool = false
var _respawn_timer: float = 0.0
var _fire_timer: float = 0.6
var _patrol_target: Vector3 = Vector3.ZERO
var _patrol_timer: float = 0.0
var _groan_timer: float = 4.0
var _stuck_steer: float = 1.0
var _stuck_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 1.6
var _target_scan_timer: float = 0.0
var _cached_target: Node3D = null
var _investigate_pos: Vector3 = Vector3.ZERO
var _investigate_timer: float = 0.0
var _last_seen_pos: Vector3 = Vector3.ZERO
var _last_seen_timer: float = 0.0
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
		max_hp = 100 + (GameState.zombie_wave - 1) * 18
	hp = max_hp
	spawn_pos = global_position
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	_setup_collider_and_model()
	_pick_new_patrol()
	GameState.noise_emitted.connect(_on_noise_heard)

func _setup_collider_and_model() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.44
	cap.height = 1.82
	col.shape = cap
	col.position = Vector3(0, 0.91, 0)
	add_child(col)

	_model_root = Node3D.new()
	add_child(_model_root)
	var mpath := _pick_model_path()
	if ResourceLoader.exists(mpath):
		var scene: PackedScene = load(mpath)
		if scene:
			var inst := scene.instantiate() as Node3D
			if inst:
				var desired_h := 1.88 if is_zombie else 1.82
				ModelUtils.fit_to_height(inst, desired_h, true)
				inst.rotation_degrees = Vector3(0, 180, 0)
				_model_root.add_child(inst)
				_anim_player = _find_anim_player(inst)
	_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")

	# Overhead team dot indicator for fast 4-squad friend/foe readability
	var dot := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.28
	dot.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GameState.get_team_color(team)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	dot.material_override = mat
	dot.position = Vector3(0, 2.22, 0)
	add_child(dot)

func _pick_model_path() -> String:
	if is_zombie:
		return "res://assets/models/zombies/zombie.glb"
	match team:
		"blue": return "res://assets/models/characters/swat.glb"
		"green": return "res://assets/models/characters/worker.glb"
		"yellow": return "res://assets/models/characters/swat.glb"
		_: return "res://assets/models/characters/soldier.glb"

func _on_noise_heard(pos: Vector3, radius: float, source_team: String) -> void:
	if is_dead or source_team == team:
		return
	var listen_mult: float = 1.25 if is_zombie else float([0.85, 1.0, 1.20][clampi(GameState.difficulty, 0, 2)])
	if global_position.distance_to(pos) <= radius * listen_mult:
		_investigate_pos = Vector3(pos.x, global_position.y, pos.z)
		_investigate_timer = randf_range(4.0, 7.0)
		_target_scan_timer = 0.0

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

func _get_detection_range_for(n: Node3D) -> float:
	var base: float = 62.0 if is_zombie else float([44.0, 52.0, 62.0][clampi(GameState.difficulty, 0, 2)])
	if GameState.time_of_day == 2:
		base *= 0.72 # Darker at night helps stealth
	match GameState.weather:
		1: base *= 0.60 # Sandstorm reduces visibility
		2: base *= 0.55 # Heavy fog reduces visibility
		3: base *= 0.82 # Rain slightly reduces visibility
	if "is_crouching" in n and n.is_crouching:
		base *= 0.52
	if "is_hidden" in n and n.is_hidden:
		base *= 0.42
	if "is_sprinting" in n and n.is_sprinting:
		base *= 1.18
	return base

func _physics_process(delta: float) -> void:
	if is_dead:
		if not is_zombie:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				respawn()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	if _stuck_timer > 0.0:
		_stuck_timer -= delta
	if _investigate_timer > 0.0:
		_investigate_timer -= delta
	if _last_seen_timer > 0.0:
		_last_seen_timer -= delta
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(1.2, 2.8)
		_strafe_dir = -1.0 if randf() < 0.5 else 1.0

	_target_scan_timer -= delta
	if _target_scan_timer <= 0.0 or not is_instance_valid(_cached_target) or (_cached_target != null and "is_dead" in _cached_target and _cached_target.is_dead):
		_cached_target = _find_nearest_enemy()
		_target_scan_timer = 0.18 if not is_zombie else 0.14
	var target := _cached_target
	var diff_speed: float = [4.0, 4.9, 5.8][clampi(GameState.difficulty, 0, 2)]
	var move_spd: float = (4.1 + minf(GameState.zombie_wave * 0.22, 1.8)) if is_zombie else diff_speed

	if target != null:
		var has_los := _has_line_of_sight(target)
		var to_t := target.global_position - global_position
		var dist := Vector2(to_t.x, to_t.z).length()
		var dir := Vector3(to_t.x, 0.0, to_t.z).normalized()

		if has_los:
			_last_seen_pos = target.global_position
			_last_seen_timer = 3.5

		if dir.length() > 0.05:
			look_at(global_position + dir, Vector3.UP)

		var move_dir := dir
		if is_on_wall():
			if _stuck_timer <= 0.0:
				_stuck_steer = -1.0 if randf() < 0.5 else 1.0
				_stuck_timer = 1.2
			move_dir = dir.rotated(Vector3.UP, deg_to_rad(65.0 * _stuck_steer))

		if is_zombie:
			_groan_timer -= delta
			if _groan_timer <= 0.0:
				_groan_timer = randf_range(5.0, 9.0)
				AudioManager.play_3d("zombie_groan", global_position, -9.0, randf_range(0.85, 1.15))
			if dist > 1.85:
				velocity.x = move_dir.x * move_spd
				velocity.z = move_dir.z * move_spd
				_play_anim("ZombieRun" if dist < 16.0 else "ZombieWalk")
			else:
				velocity.x = 0.0
				velocity.z = 0.0
				_play_anim("ZombieBite")
				_fire_timer -= delta
				if _fire_timer <= 0.0:
					_fire_timer = 1.1
					if target.has_method("take_damage"):
						target.take_damage(16 + (GameState.zombie_wave - 1) * 2, self)
		else:
			if dist > 16.0 or not has_los:
				velocity.x = move_dir.x * move_spd
				velocity.z = move_dir.z * move_spd
				_play_anim("Run_Shoot" if (dist < 28.0 and has_los) else "Run")
			elif dist < 7.0:
				velocity.x = -move_dir.x * (move_spd * 0.55)
				velocity.z = -move_dir.z * (move_spd * 0.55)
				_play_anim("Run_Back")
			else:
				# Tactical strafe while firing
				var right := dir.cross(Vector3.UP).normalized() * _strafe_dir
				velocity.x = right.x * (move_spd * 0.48)
				velocity.z = right.z * (move_spd * 0.48)
				_play_anim("Run_Shoot")

			_fire_timer -= delta
			if dist < 44.0 and has_los and _fire_timer <= 0.0:
				var cadence: float = [1.5, 1.0, 0.68][clampi(GameState.difficulty, 0, 2)]
				_fire_timer = cadence + randf_range(0.0, 0.35)
				_bot_shoot(target)
	elif _investigate_timer > 0.0 or _last_seen_timer > 0.0:
		var goal := _last_seen_pos if _last_seen_timer > 0.0 else _investigate_pos
		var idir := goal - global_position
		idir.y = 0.0
		if idir.length() > 2.2:
			idir = idir.normalized()
			look_at(global_position + idir, Vector3.UP)
			velocity.x = idir.x * (move_spd * 0.78)
			velocity.z = idir.z * (move_spd * 0.78)
			_play_anim("ZombieWalk" if is_zombie else "Run")
		else:
			_investigate_timer = 0.0
			_last_seen_timer = 0.0
			velocity.x = 0.0
			velocity.z = 0.0
			_play_anim("ZombieIdle" if is_zombie else "Idle_Gun")
	else:
		_patrol_timer -= delta
		if _patrol_timer <= 0.0 or global_position.distance_to(_patrol_target) < 2.2 or is_on_wall():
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

func _has_line_of_sight(target: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.45, 0)
	var dest_h := 0.85 if ("is_crouching" in target and target.is_crouching) else 1.25
	var dest := target.global_position + Vector3(0, dest_h, 0)
	var q := PhysicsRayQueryParameters3D.create(origin, dest)
	q.collision_mask = 1 # Static world geometry (walls, buildings, doors, solid furniture)
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	return hit.is_empty()

func _pick_new_patrol() -> void:
	_patrol_timer = randf_range(4.0, 8.0)
	_patrol_target = Vector3(randf_range(-34.0, 34.0), global_position.y, randf_range(-34.0, 34.0))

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
		# Close footsteps can be heard through light cover; farther targets need line of sight.
		if d > 8.5 and not _has_line_of_sight(n):
			continue
		# Slightly favor hostile human players over bots at comparable distances.
		var score := d - (4.0 if n.is_in_group("players") else 0.0)
		if score < best_score:
			best_score = score
			best = n
	return best

func _bot_shoot(target: Node3D) -> void:
	AudioManager.play_3d("shot_rifle", global_position, -7.0, randf_range(0.92, 1.08))
	GameState.emit_noise(global_position, 28.0, team)
	var acc: float = [0.35, 0.52, 0.70][clampi(GameState.difficulty, 0, 2)]
	var aim_distance := global_position.distance_to(target.global_position)
	acc *= clampf(1.0 - aim_distance / 125.0, 0.48, 1.0)
	if "is_crouching" in target and target.is_crouching:
		acc *= 0.80
	if "is_hidden" in target and target.is_hidden:
		acc *= 0.65
	if target is CharacterBody3D and Vector2(target.velocity.x, target.velocity.z).length() > 3.5:
		acc *= 0.82
	match GameState.weather:
		1: acc *= 0.72 # Sandstorm
		2: acc *= 0.78 # Fog
		3: acc *= 0.88 # Rain
	acc = clampf(acc, 0.08, 0.82)
	if randf() <= acc:
		var dmg: int = [6, 9, 13][clampi(GameState.difficulty, 0, 2)]
		if aim_distance > 28.0:
			dmg = maxi(3, int(roundf(float(dmg) * 0.78)))
		if target.has_method("take_damage"):
			target.take_damage(dmg, self)

func take_damage(amount: int, attacker: Node = null) -> void:
	take_damage_check(amount, attacker)

func take_damage_check(amount: int, attacker: Node = null) -> bool:
	if is_dead:
		return false
	hp -= amount
	if attacker is Node3D:
		_last_seen_pos = attacker.global_position
		_last_seen_timer = 5.0
	if hp <= 0:
		hp = 0
		_die(attacker)
		return true
	if not is_zombie:
		_play_anim("HitRecieve")
	return false

func _die(attacker: Node = null) -> void:
	is_dead = true
	_respawn_timer = 4.0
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
	collision_layer = 2
	_investigate_timer = 0.0
	_last_seen_timer = 0.0
	global_position = spawn_pos + Vector3(randf_range(-2.5, 2.5), 0.2, randf_range(-2.5, 2.5))
	_pick_new_patrol()
	_play_anim("Idle_Gun")
