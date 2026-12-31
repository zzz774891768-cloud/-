class_name YemenTrafficLayer
extends Node3D
## طبقة حركة المرور والسيارات الواقفة في مدن اليمن وطرقها الحقيقية.
## تستخدم مجسمات المركبات الحقيقية الموجودة في المشروع، وتسيّر السيارات على مسارات الطرق الفعلية
## مع ملاءمة ارتفاع الأرض (get_ground_height) وتفريغ البعيد لحماية أداء الهواتف.

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
const MAJOR_ROADS_PATH := "res://data/geo/yemen_roads_major.json"

const MOVING_MODELS := [
	"res://assets/models/vehicles/pickup_truck.glb", # شاص
	"res://assets/models/vehicles/pickup_truck.glb", # شاص
	"res://assets/models/vehicles/pickup_truck.glb", # شاص
	"res://assets/models/vehicles/suv.glb",
	"res://assets/models/vehicles/buggy.glb",
]
const PARKED_MODELS := [
	"res://assets/models/districts/parked_car.glb",
	"res://assets/models/districts/parked_suv.glb",
]

const LAT_MIN := 11.5
const LAT_MAX := 19.5
const LON_MIN := 41.5
const LON_MAX := 55.0

static var _major_loaded := false
static var _major_roads: Array[Dictionary] = []
static var _model_cache: Dictionary = {}

var _moving_cars: Array[Dictionary] = [] # {node, pts, seg, t, dir, speed}
var _parked_nodes: Array[Node3D] = []
var _spawn_center := Vector2(1e12, 1e12)
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()

static func _load_major_roads() -> void:
	if _major_loaded:
		return
	_major_loaded = true
	if not FileAccess.file_exists(MAJOR_ROADS_PATH):
		return
	var file := FileAccess.open(MAJOR_ROADS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", 0)) != 1:
		return
	var raw: Variant = parsed.get("roads", [])
	if not raw is Array:
		return
	for entry in raw:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var pts_raw: Variant = item.get("pts", [])
		if not pts_raw is Array or pts_raw.size() < 2:
			continue
		var xy_pts := PackedVector2Array()
		var min_x := 1e18
		var max_x := -1e18
		var min_y := 1e18
		var max_y := -1e18
		var ok := true
		for p in pts_raw:
			if not p is Array or p.size() != 2:
				ok = false
				break
			var plat := float(p[0])
			var plon := float(p[1])
			if not is_finite(plat) or not is_finite(plon) or plat < LAT_MIN or plat > LAT_MAX or plon < LON_MIN or plon > LON_MAX:
				ok = false
				break
			var xy := PROJECTION.lat_lon_to_xy(plat, plon)
			xy_pts.append(xy)
			min_x = minf(min_x, xy.x)
			max_x = maxf(max_x, xy.x)
			min_y = minf(min_y, xy.y)
			max_y = maxf(max_y, xy.y)
		if not ok or xy_pts.size() < 2:
			continue
		_major_roads.append({
			"id": str(item.get("id", "")),
			"xy_pts": xy_pts,
			"min_x": min_x,
			"max_x": max_x,
			"min_y": min_y,
			"max_y": max_y,
		})

func _get_scene(path: String) -> PackedScene:
	if _model_cache.has(path):
		return _model_cache[path]
	var sc: PackedScene = null
	if ResourceLoader.exists(path):
		sc = load(path) as PackedScene
	_model_cache[path] = sc
	return sc

func _spawn_car_mesh(path: String, collide: bool) -> Node3D:
	var root := Node3D.new()
	root.add_to_group("geo_car")
	var sc := _get_scene(path)
	if sc != null:
		var inst := sc.instantiate()
		root.add_child(inst)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.9, 1.5, 4.2)
		mi.mesh = bm
		mi.position = Vector3(0.0, 0.75, 0.0)
		root.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.9, 1.4, 4.2)
		col.shape = box
		col.position = Vector3(0.0, 0.7, 0.0)
		body.add_child(col)
		root.add_child(body)
	return root

func apply_origin_shift(shift: Vector3) -> void:
	for entry in _moving_cars:
		var node := entry.get("node") as Node3D
		if is_instance_valid(node):
			node.position -= shift
	for node in _parked_nodes:
		if is_instance_valid(node):
			node.position -= shift

func _clear_all() -> void:
	for entry in _moving_cars:
		var node := entry.get("node") as Node3D
		if is_instance_valid(node):
			node.queue_free()
	_moving_cars.clear()
	for node in _parked_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_parked_nodes.clear()

func update_for_world_xy(world_xy: Vector2, world_offset: Vector2, streamer: Node, delta: float, force: bool = false) -> void:
	_load_major_roads()
	if force or world_xy.distance_to(_spawn_center) > 650.0:
		_spawn_center = world_xy
		# نفس القطاع + بذرة المباراة ينتجان نفس حركة المرور لدى جميع أجهزة LAN.
		var sector := PROJECTION.tile_for_xy(world_xy, 1000.0)
		_rng.seed = int(GameState.multiplayer_world_seed) + sector.x * 73856093 + sector.y * 19349663 if GameState.is_multiplayer else hash(str(sector))
		_respawn_around(world_xy, world_offset, streamer)
	_tick_moving_cars(world_offset, streamer, delta)

func _respawn_around(world_xy: Vector2, world_offset: Vector2, streamer: Node) -> void:
	_clear_all()
	var low := PerfOptimizer.is_low_end()
	var max_moving := 14 if low else 32
	var max_parked := 16 if low else 36
	var radius := 2400.0 if low else 3800.0
	var nearby: Array[Dictionary] = []
	for road in _major_roads:
		if float(road["max_x"]) < world_xy.x - radius or float(road["min_x"]) > world_xy.x + radius:
			continue
		if float(road["max_y"]) < world_xy.y - radius or float(road["min_y"]) > world_xy.y + radius:
			continue
		nearby.append(road)
	if nearby.is_empty():
		return

	# سيارات متحركة على الطرق الحقيقية
	for i in range(max_moving):
		var road := nearby[i % nearby.size()]
		var pts: PackedVector2Array = road["xy_pts"]
		if pts.size() < 2:
			continue
		var seg := _rng.randi_range(0, pts.size() - 2)
		var t := _rng.randf()
		var dir := 1 if (i % 2 == 0) else -1
		var speed := _rng.randf_range(8.0, 17.5)
		var model_path: String = str(MOVING_MODELS[i % MOVING_MODELS.size()])
		var node := _spawn_car_mesh(model_path, false)
		add_child(node)
		var entry := {
			"node": node,
			"pts": pts,
			"seg": seg,
			"t": t,
			"dir": dir,
			"speed": speed,
		}
		_position_moving_car(entry, world_offset, streamer)
		_moving_cars.append(entry)

	# سيارات واقفة بجانب الطرق والمدن
	for j in range(max_parked):
		var road := nearby[j % nearby.size()]
		var pts: PackedVector2Array = road["xy_pts"]
		if pts.size() < 2:
			continue
		var seg := _rng.randi_range(0, pts.size() - 2)
		var a := pts[seg]
		var b := pts[seg + 1]
		var seg_dir := b - a
		if seg_dir.length_squared() < 1.0:
			continue
		var tangent := seg_dir.normalized()
		var side := Vector2(-tangent.y, tangent.x) * (4.8 if (j % 2 == 0) else -4.8)
		var pxy := a.lerp(b, _rng.randf()) + side
		var gy := _ground_height(streamer, pxy) + 0.18
		var model_path: String = str(PARKED_MODELS[j % PARKED_MODELS.size()])
		var node := _spawn_car_mesh(model_path, true)
		node.position = Vector3(pxy.x - world_offset.x, gy, -(pxy.y - world_offset.y))
		node.rotation.y = atan2(tangent.x, -tangent.y)
		add_child(node)
		_parked_nodes.append(node)

func _tick_moving_cars(world_offset: Vector2, streamer: Node, delta: float) -> void:
	if delta <= 0.0:
		return
	for entry in _moving_cars:
		var pts: PackedVector2Array = entry["pts"]
		var seg: int = int(entry["seg"])
		var t: float = float(entry["t"])
		var dir: int = int(entry["dir"])
		var speed: float = float(entry["speed"])
		var a := pts[seg]
		var b := pts[seg + 1]
		var seg_len := maxf(a.distance_to(b), 1.0)
		t += float(dir) * (speed * delta / seg_len)
		if t > 1.0:
			if seg + 1 < pts.size() - 1:
				seg += 1
				t = 0.0
			else:
				t = 1.0
				dir = -1
		elif t < 0.0:
			if seg > 0:
				seg -= 1
				t = 1.0
			else:
				t = 0.0
				dir = 1
		entry["seg"] = seg
		entry["t"] = t
		entry["dir"] = dir
		_position_moving_car(entry, world_offset, streamer)

func _position_moving_car(entry: Dictionary, world_offset: Vector2, streamer: Node) -> void:
	var node := entry.get("node") as Node3D
	if not is_instance_valid(node):
		return
	var pts: PackedVector2Array = entry["pts"]
	var seg: int = clampi(int(entry["seg"]), 0, pts.size() - 2)
	var t: float = clampf(float(entry["t"]), 0.0, 1.0)
	var dir: int = int(entry["dir"])
	var a := pts[seg]
	var b := pts[seg + 1]
	var tangent := (b - a) * float(dir)
	var lateral := Vector2.ZERO
	if tangent.length_squared() > 0.01:
		var tn := tangent.normalized()
		lateral = Vector2(tn.y, -tn.x) * 2.2 # حارة السير اليمنى
		node.rotation.y = atan2(tn.x, -tn.y)
	var pxy := a.lerp(b, t) + lateral
	var gy := _ground_height(streamer, pxy) + 0.22
	node.position = Vector3(pxy.x - world_offset.x, gy, -(pxy.y - world_offset.y))

func _ground_height(streamer: Node, world_xy: Vector2) -> float:
	if streamer != null and streamer.has_method("get_ground_height"):
		return float(streamer.call("get_ground_height", world_xy))
	return 0.0

func get_counts() -> Dictionary:
	return {"moving": _moving_cars.size(), "parked": _parked_nodes.size()}
