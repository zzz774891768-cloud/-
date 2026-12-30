class_name YemenPoisLayer
extends Node3D
## طبقة بث المباني الحيوية القابلة للدخول (مستشفيات، مدارس، مساجد، محطات وقود، قلاع، مطاعم، أسواق)
## حول اللاعب فقط لحماية أداء الهواتف الضعيفة مع دعم إعادة تمركز الأصل.

const CATALOG := preload("res://scripts/world/streaming/yemen_pois_catalog.gd")
const BUILDER := preload("res://scripts/world/streaming/yemen_enterable_poi_builder.gd")

const REBUILD_MOVE_THRESHOLD_M := 160.0
const UPDATE_INTERVAL_LOW := 0.90
const UPDATE_INTERVAL_HIGH := 0.50

var _last_center_xy := Vector2(1e12, 1e12)
var _timer := 0.0
var _active_nodes: Dictionary = {} # "cat_id" -> Node3D

func apply_origin_shift(shift: Vector3) -> void:
	for node_variant in _active_nodes.values():
		var node := node_variant as Node3D
		if is_instance_valid(node):
			node.position -= shift

func get_active_count() -> int:
	return _active_nodes.size()

func update_for_world_xy(world_xy: Vector2, world_offset: Vector2, streamer: Node, delta: float, force: bool = false) -> void:
	_timer -= delta
	if not force and _timer > 0.0:
		return
	var low := PerfOptimizer.is_low_end()
	_timer = UPDATE_INTERVAL_LOW if low else UPDATE_INTERVAL_HIGH
	if not force and world_xy.distance_to(_last_center_xy) < REBUILD_MOVE_THRESHOLD_M:
		return
	_last_center_xy = world_xy

	var radius_m := 750.0 if low else 1400.0
	var max_items := 6 if low else 14
	var found := CATALOG.get_pois_near(world_xy, radius_m, [], max_items)
	var keep: Dictionary = {}

	for item in found:
		var key := "%s_%s" % [str(item.get("cat", "")), str(item.get("id", ""))]
		keep[key] = true
		if _active_nodes.has(key):
			continue
		var pxy := Vector2(float(item.get("x", 0.0)), float(item.get("y", 0.0)))
		var gy := 0.0
		if streamer != null and streamer.has_method("get_ground_height"):
			gy = float(streamer.call("get_ground_height", pxy))
		var node := BUILDER.build_poi_building(item)
		node.name = key
		node.position = Vector3(pxy.x - world_offset.x, gy, -(pxy.y - world_offset.y))
		add_child(node)
		_active_nodes[key] = node

	var to_remove: Array[String] = []
	for key_var in _active_nodes.keys():
		var key := str(key_var)
		if not keep.has(key):
			to_remove.append(key)
	for key in to_remove:
		var old_node := _active_nodes[key] as Node3D
		if is_instance_valid(old_node):
			old_node.queue_free()
		_active_nodes.erase(key)
