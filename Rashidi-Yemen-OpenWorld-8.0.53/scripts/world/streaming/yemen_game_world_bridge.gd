class_name YemenGameWorldBridge
extends Node3D
## جسر دمج عالم اليمن الكامل داخل مشهد اللعب الأساسي (بدء المعركة / اللعب مع صديق LAN).
## يدير الطبقات الخمس حول موقع اللاعب الفعلي:
## 1) السواحل والبحار والجزر والبراكين والعقبات والأودية والقمم (YemenGeoEnvironmentLayer)
## 2) الطرق الإسفلتية الحقيقية ولافتات المدن والقرى (YemenRoadsLayer)
## 3) البيوت السكنية الـ 444,653 عبر MultiMeshInstance3D (YemenBuildingsLayer)
## 4) المباني الحيوية القابلة للدخول بأبواب ونوافذ ودرج (YemenPoisLayer)
## 5) السيارات المتحركة والواقفة على الطرق الحقيقية (YemenTrafficLayer)

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
const ENV_LAYER := preload("res://scripts/world/streaming/yemen_geo_environment_layer.gd")
const ROADS_LAYER := preload("res://scripts/world/streaming/yemen_roads_layer.gd")
const BLDG_LAYER := preload("res://scripts/world/streaming/yemen_buildings_layer.gd")
const POIS_LAYER := preload("res://scripts/world/streaming/yemen_pois_layer.gd")
const TRAFFIC_LAYER := preload("res://scripts/world/streaming/yemen_traffic_layer.gd")

var _world_offset := Vector2.ZERO
var _env_layer: Node3D
var _roads_layer: Node3D
var _bldg_layer: Node3D
var _pois_layer: Node3D
var _traffic_layer: Node3D
var _player: Node3D
var _ready_once := false
var _shas_spawned := false
const VEHICLE_SCRIPT := preload("res://scripts/vehicles/vehicle_controller.gd")

func _ready() -> void:
	add_to_group("yemen_world_bridge")
	_env_layer = ENV_LAYER.new()
	_env_layer.name = "YemenGeoEnvironmentLayer"
	add_child(_env_layer)

	_roads_layer = ROADS_LAYER.new()
	_roads_layer.name = "YemenRoadsLayer"
	add_child(_roads_layer)

	_bldg_layer = BLDG_LAYER.new()
	_bldg_layer.name = "YemenBuildingsLayer"
	add_child(_bldg_layer)

	_pois_layer = POIS_LAYER.new()
	_pois_layer.name = "YemenPoisLayer"
	add_child(_pois_layer)

	_traffic_layer = TRAFFIC_LAYER.new()
	_traffic_layer.name = "YemenTrafficLayer"
	add_child(_traffic_layer)

func get_ground_height(_world_xy: Vector2) -> float:
	return 0.0

func _find_player() -> Node3D:
	if _player != null and is_instance_valid(_player):
		return _player
	var p: Node = get_tree().get_first_node_in_group("player")
	if p is Node3D:
		_player = p as Node3D
		return _player
	return null

func get_current_world_xy() -> Vector2:
	var p: Node3D = _find_player()
	if p == null:
		return _world_offset
	return _world_offset + Vector2(p.global_position.x, -p.global_position.z)

func teleport_to_lat_lon(lat: float, lon: float) -> void:
	var p: Node3D = _find_player()
	var target_xy: Vector2 = PROJECTION.lat_lon_to_xy(lat, lon)
	if p != null:
		_world_offset = target_xy - Vector2(p.global_position.x, -p.global_position.z)
		_force_refresh(target_xy)
	else:
		_world_offset = target_xy
		_force_refresh(target_xy)

func _force_refresh(world_xy: Vector2) -> void:
	for layer in [_env_layer, _roads_layer, _bldg_layer, _pois_layer, _traffic_layer]:
		if layer != null and layer.has_method("update_for_world_xy"):
			layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)

func _process(delta: float) -> void:
	var world_xy: Vector2 = get_current_world_xy()
	if not _ready_once:
		_ready_once = true
		_force_refresh(world_xy)
		_spawn_shas_fleet()
		return
	for layer in [_env_layer, _roads_layer, _bldg_layer, _pois_layer, _traffic_layer]:
		if layer != null and layer.has_method("update_for_world_xy"):
			layer.call("update_for_world_xy", world_xy, _world_offset, self, delta, false)
	_update_player_swimming(delta)

func _update_player_swimming(delta: float) -> void:
	if _env_layer == null or not _env_layer.has_method("get_water_surface_at"):
		return
	var p: Node3D = _find_player()
	if p == null:
		return
	var water_y: float = float(_env_layer.call("get_water_surface_at", p.global_position))
	if water_y > -9000.0 and p.global_position.y <= water_y + 0.35:
		# طفو وسباحة واقعية على سطح ماء البحر
		var target_y: float = water_y - 0.12
		p.global_position.y = lerpf(p.global_position.y, target_y, minf(1.0, delta * 5.0))
		if p is CharacterBody3D:
			var cb: CharacterBody3D = p as CharacterBody3D
			if cb.velocity.y < 0.0:
				cb.velocity.y = 0.0
			cb.set_meta("is_swimming", true)
		return
	if p is CharacterBody3D:
		(p as CharacterBody3D).set_meta("is_swimming", false)

func _spawn_shas_fleet() -> void:
	if _shas_spawned or GameState.is_multiplayer:
		return
	var p: Node3D = _find_player()
	if p == null:
		return
	_shas_spawned = true
	var configs: Array[Dictionary] = [
		{"name": "شاص بيج صحراوي", "offset": Vector3(8.0, 1.0, -10.0), "tint": Color(0.92, 0.85, 0.70)},
		{"name": "شاص أبيض ملكي", "offset": Vector3(-8.0, 1.0, -10.0), "tint": Color(0.98, 0.98, 0.96)},
		{"name": "شاص زيتي جبلي", "offset": Vector3(14.0, 1.0, -18.0), "tint": Color(0.58, 0.62, 0.46)},
		{"name": "شاص رملي تهامة", "offset": Vector3(-14.0, 1.0, -18.0), "tint": Color(0.84, 0.70, 0.50)},
	]
	for i in range(configs.size()):
		var cfg: Dictionary = configs[i]
		var v := VEHICLE_SCRIPT.new() as CharacterBody3D
		v.name = "YemeniShas_%d" % i
		v.set("vehicle_id", "shas_%d" % i)
		v.set("display_name_ar", str(cfg["name"]))
		v.set("model_path", "res://assets/models/vehicles/pickup_truck.glb")
		v.set("max_speed", 24.0)
		v.set("accel", 17.0)
		v.set("body_tint", cfg["tint"])
		v.global_position = p.global_position + (cfg["offset"] as Vector3)
		add_child(v)
