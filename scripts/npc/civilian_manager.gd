class_name CivilianManager
extends Node3D

## Keeps a believable crowd around the player and recycles the far ones,
## so the whole 670 m world feels populated at a fixed cost.

const SPAWN_MIN := 16.0
const SPAWN_MAX := 90.0
const DESPAWN := 125.0

var roads: Array = []
var wander_areas: Array = []
var player: Node3D = null
var population: int = 26
var people: Array[Civilian] = []
var _sweep := 0.0
var _frame := 0

func _ready() -> void:
	add_to_group("civilian_manager")
	if GameState.is_multiplayer:
		# المضيف فقط ينشئ ويحرك المدنيين؛ الأجهزة القديمة تستخدم عدداً أقل لتخفيف CPU والذاكرة.
		population = (3 if PerfOptimizer.is_low_end() else 8) if multiplayer.is_server() else 0
	else:
		population = [8, 14, 20][clampi(GameState.graphics_quality, 0, 2)]
		if PerfOptimizer.is_low_end():
			population = 2
	if GameState.game_mode == GameState.GameMode.ZOMBIE or not GameState.civilians_enabled:
		population = 0
	elif GameState.time_of_day == 2:
		population = int(population * 0.6)
	GameState.noise_emitted.connect(_on_noise)
	for i in range(population):
		var c := Civilian.new()
		c.type = Civilian.TYPES[i % Civilian.TYPES.size()]
		c.set_meta("net_id", i)
		add_child(c)
		people.append(c)
		_relocate(c, 4.0)

func _relocate(c: Civilian, min_dist: float) -> void:
	var center := player.global_position if player else Vector3.ZERO
	var p2 := Vector2(center.x, center.z)
	# Parks and markets first, sidewalks otherwise.
	if randf() < 0.25:
		var near: Array = []
		for w in wander_areas:
			var d: float = (w["pos"] as Vector3).distance_to(center)
			if d > min_dist and d < SPAWN_MAX:
				near.append(w)
		if not near.is_empty():
			var w: Dictionary = near[randi() % near.size()]
			var r: float = w["r"]
			var a: Vector3 = w["pos"] + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
			var b: Vector3 = w["pos"] + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
			c.place(a, b, randf())
			return
	var close: Array = roads.filter(func(r): return p2.distance_to(Geometry2D.get_closest_point_to_segment(p2, r["a"], r["b"])) < SPAWN_MAX)
	if close.is_empty():
		close = roads
	for attempt in range(30):
		var road: Dictionary = close[randi() % close.size()]
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if a.distance_to(b) < 8.0:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p2, a, b)
		var dir := (b - a).normalized()
		var at := q + dir * randf_range(-SPAWN_MAX, SPAWN_MAX)
		at = Geometry2D.get_closest_point_to_segment(at, a, b)
		var dist := at.distance_to(p2)
		if dist < min_dist or dist > SPAWN_MAX:
			continue
		var side := Vector2(-dir.y, dir.x) * (float(road["w"]) * 0.5 + 1.0) * (1.0 if randf() < 0.5 else -1.0)
		var s := Geometry2D.get_closest_point_to_segment(at - dir * 30.0, a, b) + side
		var e := Geometry2D.get_closest_point_to_segment(at + dir * 30.0, a, b) + side
		var on := at + side
		var span := maxf(0.01, s.distance_to(e))
		c.place(Vector3(s.x, 0.06, s.y), Vector3(e.x, 0.06, e.y), clampf(s.distance_to(on) / span, 0.0, 1.0))
		return

func _on_noise(pos: Vector3, radius: float, _team: String) -> void:
	for c in people:
		if c.position.distance_to(pos) < radius * 0.9:
			c.panic(pos)

func _physics_process(delta: float) -> void:
	if GameState.is_multiplayer and not multiplayer.is_server():
		return
	if player == null:
		return
	var vehicles: Array = get_tree().get_nodes_in_group("vehicles")
	_sweep -= delta
	var recycle := _sweep <= 0.0
	if recycle:
		_sweep = 1.0
	_frame += 1
	var index := 0
	for c in people:
		index += 1
		var dist := c.position.distance_to(player.global_position)
		if recycle and dist > DESPAWN:
			_relocate(c, 45.0)
			c.lag = 0.0
			continue
		c.set_animating(dist < 45.0)
		# البعيد يتحرك كل أربعة إطارات بنفس سرعته
		c.lag += delta
		if dist < 50.0 or c.down_time > 0.0 or (_frame + index) % 4 == 0:
			c.tick(c.lag)
			c.lag = 0.0
		if dist > 80.0 or c.down_time > 0.0:
			continue
		for v in vehicles:
			var veh := v as VehicleController
			if veh == null or veh.is_destroyed or absf(veh.current_speed) < 3.5:
				continue
			var local := veh.to_local(c.global_position)
			if absf(local.x) < 1.35 and absf(local.z) < 2.6 and absf(local.y) < 1.5:
				var fwd := veh.global_transform.basis.z * signf(veh.current_speed)
				c.knock((fwd + (c.global_position - veh.global_position).normalized() * 0.5).normalized(), absf(veh.current_speed))
				veh.current_speed *= 0.85
				var drv := veh.get_driver()
				if drv != null and drv.has_method("add_camera_shake"):
					drv.add_camera_shake(0.06)
					GameState.vibrate(40)
				break

func nearest(pos: Vector3, max_dist: float) -> Civilian:
	var best: Civilian = null
	var best_d := max_dist
	for c in people:
		var d := c.position.distance_to(pos)
		if d < best_d and c.down_time <= 0.0:
			best_d = d
			best = c
	return best
