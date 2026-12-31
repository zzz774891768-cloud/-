class_name YemenRoadsLayer
extends Node3D
## طبقة شبكة الطرق الإسفلتية الحقيقية (1:1 بالمتر الحقيقي) ولافتات المدن والقرى حول اللاعب.
## تستخدم خامات الأسفلت الموجودة في المشروع مع حساب اتجاه المقطع المتوسط عند كل عقدة (Miter Join)
## لتتصل المقاطع بسلاسة دون فراغات أو التواءات، وتحمّل ملفات المحافظات القريبة عند الحاجة فقط (LRU).

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
const SETTLEMENTS := preload("res://scripts/world/streaming/yemen_settlements_catalog.gd")

const ROADS_DIR := "res://data/geo/roads/"
const ASPHALT_TEX_LOW := "res://assets/textures/asphalt_road.png"
const ASPHALT_TEX_HIGH := "res://assets/textures/road_surface.png"

const LAT_MIN := 11.5
const LAT_MAX := 19.5
const LON_MIN := 41.5
const LON_MAX := 55.0

const REBUILD_MOVE_THRESHOLD_M := 220.0
const UPDATE_INTERVAL_LOW := 0.85
const UPDATE_INTERVAL_HIGH := 0.45

var _road_cache: Dictionary = {} # gov_id -> Array[Dictionary]
var _road_order: Array[String] = []
var _active_roads: Dictionary = {} # road_id -> Node3D
var _active_labels: Dictionary = {} # settlement_id -> Node3D
var _last_center_xy := Vector2(1e12, 1e12)
var _timer := 0.0

var _asphalt_mat: StandardMaterial3D
var _shoulder_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _active_road_count := 0
var _active_settlement_count := 0

func _ready() -> void:
	_init_materials()

func _init_materials() -> void:
	var low := PerfOptimizer.is_low_end()
	_asphalt_mat = StandardMaterial3D.new()
	var tex_path := ASPHALT_TEX_LOW if low else ASPHALT_TEX_HIGH
	if not ResourceLoader.exists(tex_path):
		tex_path = ASPHALT_TEX_LOW
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			_asphalt_mat.albedo_texture = tex
			_asphalt_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_asphalt_mat.albedo_color = Color(0.92, 0.92, 0.94)
	_asphalt_mat.roughness = 0.88
	_asphalt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_shoulder_mat = StandardMaterial3D.new()
	_shoulder_mat.albedo_color = Color(0.56, 0.50, 0.40)
	_shoulder_mat.roughness = 0.96
	_shoulder_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_line_mat = StandardMaterial3D.new()
	_line_mat.albedo_color = Color(0.96, 0.84, 0.24)
	_line_mat.roughness = 0.65
	_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

func get_active_road_count() -> int:
	return _active_road_count

func get_active_settlement_count() -> int:
	return _active_settlement_count

func apply_origin_shift(shift: Vector3) -> void:
	for node_variant in _active_roads.values():
		var node := node_variant as Node3D
		if is_instance_valid(node):
			node.position -= shift
	for lbl_variant in _active_labels.values():
		var node := lbl_variant as Node3D
		if is_instance_valid(node):
			node.position -= shift

func _road_half_width(hw: String) -> float:
	match hw:
		"motorway":
			return 7.0
		"motorway_link":
			return 5.0
		"trunk":
			return 6.0
		"trunk_link":
			return 4.5
		"primary":
			return 5.0
		"primary_link":
			return 4.0
		"secondary":
			return 4.25
		"secondary_link":
			return 3.5
		"tertiary", "tertiary_link":
			return 3.5
		_:
			return 2.75

func _has_center_line(hw: String) -> bool:
	return hw in ["motorway", "trunk", "primary", "secondary"]

func _get_roads_in_governorate(gov_id: String) -> Array[Dictionary]:
	if gov_id.is_empty():
		return []
	if _road_cache.has(gov_id):
		_touch_lru(gov_id)
		return _road_cache[gov_id]
	var path := ROADS_DIR + gov_id + ".json"
	if not FileAccess.file_exists(path):
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", 0)) != 1:
		return []
	var raw_roads: Variant = parsed.get("roads", [])
	if not raw_roads is Array:
		return []
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for entry in raw_roads:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var rid := str(item.get("id", ""))
		var pts_raw: Variant = item.get("pts", [])
		if rid.is_empty() or seen.has(rid) or not pts_raw is Array or pts_raw.size() < 2:
			continue
		var xy_pts := PackedVector2Array()
		var min_x := 1e18
		var max_x := -1e18
		var min_y := 1e18
		var max_y := -1e18
		var valid := true
		for p in pts_raw:
			if not p is Array or p.size() != 2:
				valid = false
				break
			var plat := float(p[0])
			var plon := float(p[1])
			if not is_finite(plat) or not is_finite(plon) or plat < LAT_MIN or plat > LAT_MAX or plon < LON_MIN or plon > LON_MAX:
				valid = false
				break
			var pxy := PROJECTION.lat_lon_to_xy(plat, plon)
			xy_pts.append(pxy)
			min_x = minf(min_x, pxy.x)
			max_x = maxf(max_x, pxy.x)
			min_y = minf(min_y, pxy.y)
			max_y = maxf(max_y, pxy.y)
		if not valid or xy_pts.size() < 2:
			continue
		seen[rid] = true
		out.append({
			"id": rid,
			"hw": str(item.get("hw", "road")),
			"name_ar": str(item.get("name_ar", "")),
			"length_km": float(item.get("length_km", 0.0)),
			"sharp": int(item.get("sharp", 0)),
			"hairpins": int(item.get("hairpins", 0)),
			"xy_pts": xy_pts,
			"min_x": min_x,
			"max_x": max_x,
			"min_y": min_y,
			"max_y": max_y,
		})
	_road_cache[gov_id] = out
	_touch_lru(gov_id)
	var cap := 2 if PerfOptimizer.is_low_end() else 4
	while _road_order.size() > cap:
		var oldest: String = str(_road_order.pop_front())
		_road_cache.erase(oldest)
	return out

func is_on_road_at_world_xy(world_xy: Vector2, extra_margin_m: float = 2.5) -> bool:
	# اختبار مسافة المركبة عن مسارات OSM الفعلية؛ لا يعتمد على شبكة الطرق التجريبية القديمة.
	var search_margin := 18.0
	for gid in SETTLEMENTS.get_nearest_governorate_ids(world_xy, 2):
		for road in _get_roads_in_governorate(gid):
			if float(road.get("max_x", 0.0)) < world_xy.x - search_margin or float(road.get("min_x", 0.0)) > world_xy.x + search_margin:
				continue
			if float(road.get("max_y", 0.0)) < world_xy.y - search_margin or float(road.get("min_y", 0.0)) > world_xy.y + search_margin:
				continue
			var points: PackedVector2Array = road.get("xy_pts", PackedVector2Array())
			if points.size() < 2:
				continue
			var half_width := _road_half_width(str(road.get("hw", "road"))) + maxf(0.0, extra_margin_m)
			var max_distance_sq := half_width * half_width
			for i in range(points.size() - 1):
				var a := points[i]
				var segment := points[i + 1] - a
				var length_sq := segment.length_squared()
				if length_sq <= 0.0001:
					continue
				var t := clampf((world_xy - a).dot(segment) / length_sq, 0.0, 1.0)
				if world_xy.distance_squared_to(a + segment * t) <= max_distance_sq:
					return true
	return false

func _touch_lru(gov_id: String) -> void:
	_road_order.erase(gov_id)
	_road_order.append(gov_id)

func update_for_world_xy(world_xy: Vector2, world_offset: Vector2, streamer: Node, delta: float, force: bool = false) -> void:
	_timer -= delta
	if not force and _timer > 0.0:
		return
	var low := PerfOptimizer.is_low_end()
	_timer = UPDATE_INTERVAL_LOW if low else UPDATE_INTERVAL_HIGH
	if not force and world_xy.distance_to(_last_center_xy) < REBUILD_MOVE_THRESHOLD_M:
		return
	_last_center_xy = world_xy

	var road_radius := 2800.0 if low else 5200.0
	var max_roads := 55 if low else 120
	var label_radius := 4500.0 if low else 9000.0
	var max_labels := 16 if low else 36

	_sync_roads(world_xy, world_offset, streamer, road_radius, max_roads)
	_sync_settlement_labels(world_xy, world_offset, streamer, label_radius, max_labels, low)

func _sync_roads(world_xy: Vector2, world_offset: Vector2, streamer: Node, radius_m: float, max_roads: int) -> void:
	var candidates: Array[Dictionary] = []
	var seen: Dictionary = {}
	for gid in SETTLEMENTS.get_nearest_governorate_ids(world_xy, 2):
		for road in _get_roads_in_governorate(gid):
			var rid := str(road.get("id", ""))
			if seen.has(rid):
				continue
			if float(road.get("max_x", 0.0)) < world_xy.x - radius_m or float(road.get("min_x", 0.0)) > world_xy.x + radius_m:
				continue
			if float(road.get("max_y", 0.0)) < world_xy.y - radius_m or float(road.get("min_y", 0.0)) > world_xy.y + radius_m:
				continue
			seen[rid] = true
			candidates.append(road)

	candidates.sort_custom(func(a, b):
		var pa := _road_priority(str(a.get("hw", "")))
		var pb := _road_priority(str(b.get("hw", "")))
		if pa != pb:
			return pa < pb
		return float(a.get("length_km", 0.0)) > float(b.get("length_km", 0.0))
	)
	if candidates.size() > max_roads:
		candidates.resize(max_roads)

	var keep: Dictionary = {}
	for road in candidates:
		var rid := str(road.get("id", ""))
		keep[rid] = true
		if _active_roads.has(rid):
			continue
		var node := _build_connected_road_node(road, world_offset, streamer)
		node.name = "road_" + rid
		add_child(node)
		_active_roads[rid] = node

	var remove_ids: Array[String] = []
	for rid_var in _active_roads.keys():
		var rid := str(rid_var)
		if not keep.has(rid):
			remove_ids.append(rid)
	for rid in remove_ids:
		var old_node := _active_roads[rid] as Node3D
		if is_instance_valid(old_node):
			old_node.queue_free()
		_active_roads.erase(rid)
	_active_road_count = _active_roads.size()

func _road_priority(hw: String) -> int:
	match hw:
		"motorway", "motorway_link":
			return 0
		"trunk", "trunk_link":
			return 1
		"primary", "primary_link":
			return 2
		"secondary", "secondary_link":
			return 3
		"tertiary", "tertiary_link":
			return 4
		_:
			return 5

func _sync_settlement_labels(world_xy: Vector2, world_offset: Vector2, streamer: Node, radius_m: float, max_labels: int, low: bool) -> void:
	var max_tier := 3 if low else 5
	var places := SETTLEMENTS.get_settlements_near(world_xy, radius_m, max_tier, max_labels)
	var keep: Dictionary = {}
	for item in places:
		var sid := str(item.get("id", ""))
		keep[sid] = true
		if _active_labels.has(sid):
			continue
		var pxy := Vector2(float(item.get("x", 0.0)), float(item.get("y", 0.0)))
		var gy := _ground_height(streamer, pxy)
		var tier := int(item.get("tier", 4))
		var lbl := Label3D.new()
		lbl.text = str(item.get("name_ar", ""))
		lbl.font_size = 56 if tier <= 2 else (42 if tier == 3 else 34)
		lbl.pixel_size = 0.16 if tier <= 2 else 0.12
		lbl.modulate = Color(1.0, 0.92, 0.55) if tier <= 2 else (Color(0.88, 0.95, 1.0) if tier == 3 else Color(0.82, 0.85, 0.82))
		lbl.outline_size = 8
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(pxy.x - world_offset.x, gy + (18.0 if tier <= 2 else 9.0), -(pxy.y - world_offset.y))
		lbl.name = "place_" + sid
		add_child(lbl)
		_active_labels[sid] = lbl

	var remove_ids: Array[String] = []
	for sid_var in _active_labels.keys():
		var sid := str(sid_var)
		if not keep.has(sid):
			remove_ids.append(sid)
	for sid in remove_ids:
		var old_lbl := _active_labels[sid] as Node3D
		if is_instance_valid(old_lbl):
			old_lbl.queue_free()
		_active_labels.erase(sid)
	_active_settlement_count = _active_labels.size()

func _ground_height(streamer: Node, world_xy: Vector2) -> float:
	if streamer != null and streamer.has_method("get_ground_height"):
		return float(streamer.call("get_ground_height", world_xy))
	return 0.0

func _build_connected_road_node(road: Dictionary, world_offset: Vector2, streamer: Node) -> Node3D:
	var root := Node3D.new()
	var pts: PackedVector2Array = road.get("xy_pts", PackedVector2Array())
	var hw := str(road.get("hw", "road"))
	var half_w := _road_half_width(hw)
	var shoulder_w := half_w + 1.4
	var y_asphalt := 0.22
	var y_shoulder := 0.14

	var asphalt_mesh := _build_miter_ribbon(pts, half_w, y_asphalt, world_offset, streamer, 12.0)
	var mi := MeshInstance3D.new()
	mi.mesh = asphalt_mesh
	mi.material_override = _asphalt_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	var shoulder_mesh := _build_miter_ribbon(pts, shoulder_w, y_shoulder, world_offset, streamer, 12.0)
	var smi := MeshInstance3D.new()
	smi.mesh = shoulder_mesh
	smi.material_override = _shoulder_mat
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(smi)

	if _has_center_line(hw):
		var line_mesh := _build_miter_ribbon(pts, 0.16, y_asphalt + 0.03, world_offset, streamer, 8.0)
		var lmi := MeshInstance3D.new()
		lmi.mesh = line_mesh
		lmi.material_override = _line_mat
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lmi)

	return root

func _build_miter_ribbon(pts: PackedVector2Array, half_width: float, y_bias: float, world_offset: Vector2, streamer: Node, uv_period_m: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := pts.size()
	if count < 2:
		return st.commit()
	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	var v_coords: Array[float] = []
	var dist_acc := 0.0
	for i in range(count):
		if i > 0:
			dist_acc += pts[i].distance_to(pts[i - 1])
		var dir := Vector2.ZERO
		if i > 0:
			var prev_d := pts[i] - pts[i - 1]
			if prev_d.length_squared() > 0.001:
				dir += prev_d.normalized()
		if i < count - 1:
			var next_d := pts[i + 1] - pts[i]
			if next_d.length_squared() > 0.001:
				dir += next_d.normalized()
		if dir.length_squared() < 0.001:
			dir = Vector2.RIGHT
		else:
			dir = dir.normalized()
		var perp := Vector2(-dir.y, dir.x) * half_width
		var p := pts[i]
		var gy := _ground_height(streamer, p) + y_bias
		left_pts.append(Vector3(p.x + perp.x - world_offset.x, gy, -(p.y + perp.y - world_offset.y)))
		right_pts.append(Vector3(p.x - perp.x - world_offset.x, gy, -(p.y - perp.y - world_offset.y)))
		v_coords.append(dist_acc / uv_period_m)

	for i in range(count - 1):
		var l0 := left_pts[i]
		var r0 := right_pts[i]
		var l1 := left_pts[i + 1]
		var r1 := right_pts[i + 1]
		var v0 := v_coords[i]
		var v1 := v_coords[i + 1]
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v0))
		st.add_vertex(l0)
		st.set_uv(Vector2(1.0, v0))
		st.add_vertex(r0)
		st.set_uv(Vector2(0.0, v1))
		st.add_vertex(l1)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v1))
		st.add_vertex(l1)
		st.set_uv(Vector2(1.0, v0))
		st.add_vertex(r0)
		st.set_uv(Vector2(1.0, v1))
		st.add_vertex(r1)

	return st.commit()
