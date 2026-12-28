class_name BotBrain
extends Node
## طبقة القرار فوق BotAI: ملاحة A*، إنذار الفريق، التفاف، انسحاب وتعافٍ، مراوغة، قنابل.

enum Role { ASSAULT, FLANKER, HOLDER }

var bot: BotAI
var role: int = Role.ASSAULT
var _path: PackedVector3Array = PackedVector3Array()
var _repath := 0.0
var _alert := 0.0
var _dodge := 0.0
var _dodge_dir := Vector3.ZERO
var _calm := 0.0
var _heal := 0.0
var _grenade_cd := 8.0
var _last_hp := 0
var _push: Vector2 = Vector2.ZERO
var _push_timer: float = 0.0

func _ready() -> void:
	bot = get_parent() as BotAI
	role = Role.HOLDER if bot.fire_range > 42.0 else randi() % 3
	_last_hp = bot.hp

func think(delta: float, target: Node3D, speed: float) -> void:
	_repath -= delta
	_alert -= delta
	_grenade_cd -= delta
	_calm += delta
	if bot.hp < _last_hp:
		_on_hurt(target)
	_last_hp = bot.hp
	if target != null:
		if _alert <= 0.0:
			_alert = 1.0
			_alert_squad(target.global_position)
		_fight(target, speed)
	elif bot._investigate_timer > 0.0 or bot._last_seen_timer > 0.0:
		var goal := bot._last_seen_pos if bot._last_seen_timer > 0.0 else bot._investigate_pos
		_walk(goal, speed * 0.95)
	_recover(delta, speed)
	if _dodge > 0.0:
		_dodge -= delta
		bot.velocity.x = _dodge_dir.x * speed * 0.9
		bot.velocity.z = _dodge_dir.z * speed * 0.9

# تباعد بين الروبوتات حتى لا تتراكم (التنعيم وفك التعليق في bot_ai.gd)
func finalize(delta: float) -> void:
	_push_timer -= delta
	if _push_timer <= 0.0:
		_push_timer = 0.2
		_push = Vector2.ZERO
		for node in get_tree().get_nodes_in_group("bots"):
			var mate := node as Node3D
			if mate == null or mate == bot:
				continue
			var away := Vector2(bot.global_position.x - mate.global_position.x, bot.global_position.z - mate.global_position.z)
			var gap: float = away.length()
			if gap > 0.01 and gap < 1.1:
				_push += away / gap * (1.1 - gap) * 2.5
	bot.velocity.x += _push.x
	bot.velocity.z += _push.y

func _on_hurt(target: Node3D) -> void:
	_calm = 0.0
	if bot.is_zombie:
		return
	# خطوة جانبية أحياناً بدل القفز والمراوغة السريعة
	if randf() < 0.25 and _dodge <= 0.0:
		var from := target.global_position if target else bot.global_position - bot.global_transform.basis.z
		var to := (from - bot.global_position).normalized()
		_dodge_dir = to.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
		_dodge = 0.45
	_alert_squad(target.global_position if target else bot.global_position)

func _alert_squad(pos: Vector3) -> void:
	for n in get_tree().get_nodes_in_group("bots"):
		var mate := n as BotAI
		if mate and mate != bot and not mate.is_dead and mate.team == bot.team:
			if mate.global_position.distance_to(bot.global_position) < 45.0 and mate._last_seen_timer <= 0.0:
				mate._last_seen_pos = pos
				mate._last_seen_timer = 6.0

func _fight(target: Node3D, speed: float) -> void:
	var d := bot.global_position.distance_to(target.global_position)
	var sees := bot._sees(target)
	if bot.is_zombie:
		if d > 3.0:
			_walk(target.global_position, speed)
		return
	if _grenade_cd <= 0.0 and d > 9.0 and d < 28.0 and (not sees or randf() < 0.01):
		_grenade_cd = 16.0
		_throw_grenade(target.global_position)
	# لا يغادر الساتر وهو يحتمي فيه
	if bot._has_cover and d <= bot._reach():
		return
	if not sees or d > bot._engage_dist() + 2.0:
		var goal := target.global_position
		if role == Role.FLANKER and d > 14.0:
			var side := (goal - bot.global_position).cross(Vector3.UP).normalized()
			goal += side * 14.0
		if role != Role.HOLDER or not sees or d > bot._reach():
			bot.is_crouching = false
			_walk(goal, speed * (1.08 if role == Role.ASSAULT else 1.0))

# صحة منخفضة: ينسحب، ثم يتعافى إذا هدأ الاشتباك
func _recover(delta: float, speed: float) -> void:
	if bot.is_zombie or bot.hp >= int(bot.max_hp * 0.35):
		if not bot.is_zombie and _calm > 8.0 and bot.hp < bot.max_hp:
			_regen(delta)
		return
	var t := bot._cached_target
	if _calm < 3.0 and is_instance_valid(t):
		var away := bot.global_position - t.global_position
		away.y = 0.0
		var dir := bot._avoid_wall_ahead(away.normalized())
		bot.velocity.x = dir.x * speed * 1.12
		bot.velocity.z = dir.z * speed * 1.12
	elif _calm > 4.0:
		_regen(delta)

func _regen(delta: float) -> void:
	_heal += delta * 8.0
	if _heal >= 1.0:
		bot.hp = mini(bot.max_hp, bot.hp + int(_heal))
		_heal -= int(_heal)
		_last_hp = bot.hp
		bot._update_hp_label()

func _walk(goal: Vector3, speed: float) -> void:
	var next := goal
	if bot.city != null and is_instance_valid(bot.city):
		if _repath <= 0.0:
			_repath = randf_range(0.5, 0.8)
			_path = bot.city.find_path(bot.global_position, goal)
		while _path.size() > 0 and Vector2(_path[0].x - bot.global_position.x, _path[0].z - bot.global_position.z).length() < 1.2:
			_path.remove_at(0)
		if _path.size() > 0:
			next = _path[0]
	var dir := next - bot.global_position
	dir.y = 0.0
	if dir.length() < 0.8:
		return
	dir = dir.normalized()
	if bot.city == null:
		dir = bot._avoid_wall_ahead(dir)
	bot.velocity.x = dir.x * speed
	bot.velocity.z = dir.z * speed
	if bot._cached_target == null:
		bot._smooth_turn_toward(dir, get_physics_process_delta_time(), 7.0)
	bot._play_anim("ZombieRun" if bot.is_zombie else "Walk")

func _throw_grenade(pos: Vector3) -> void:
	var scene := get_tree().current_scene
	var marker := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.25
	mesh.height = 0.5
	marker.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.2, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.2, 0.1)
	marker.material_override = mat
	scene.add_child(marker)
	marker.global_position = pos + Vector3(0, 0.3, 0)
	var tree := get_tree()
	var thrower: WeakRef = weakref(bot)
	var team := bot.team
	# تحذير أحمر 1.6 ثانية قبل الانفجار
	tree.create_timer(1.6).timeout.connect(func():
		if not is_instance_valid(marker):
			return
		var at := marker.global_position
		marker.queue_free()
		AudioManager.play_3d("explosion", at, 2.0)
		var space: PhysicsDirectSpaceState3D = (scene as Node3D).get_world_3d().direct_space_state
		for n in tree.get_nodes_in_group("combatants"):
			var c := n as Node3D
			if c == null or c.get("team") == team or c.global_position.distance_to(at) > 5.0:
				continue
			var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.3, 0), c.global_position + Vector3(0, 0.9, 0), 1)
			if space.intersect_ray(q).is_empty() and c.has_method("take_damage"):
				c.take_damage(int(45.0 * (1.0 - c.global_position.distance_to(at) / 6.0)), thrower.get_ref()))
