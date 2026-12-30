class_name YemenGeoStreamer
extends Node3D
## تحميل قطاعات البيانات الجغرافية حول اللاعب وتفريغ البعيد منها مع إعادة تمركز الأصل.

signal initial_tiles_ready
signal tile_status_changed(message: String)

const TILE_BUILDER := preload("res://scripts/world/streaming/yemen_geo_tile_builder.gd")
const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
const DISTRICTS := preload("res://scripts/world/district_catalog.gd")
const ENV_LAYER := preload("res://scripts/world/streaming/yemen_geo_environment_layer.gd")
const ROADS_LAYER := preload("res://scripts/world/streaming/yemen_roads_layer.gd")
const POIS_LAYER := preload("res://scripts/world/streaming/yemen_pois_layer.gd")
const TRAFFIC_LAYER := preload("res://scripts/world/streaming/yemen_traffic_layer.gd")
const DATA_ROOT := "res://data/world"
const TILE_SIZE_M := 1000.0
const TERRAIN_TILE_SIZE_M := 10000.0
const TERRAIN_SAMPLES := 334
const TERRAIN_FINE_SAMPLES := 34
const LOAD_RADIUS := 1
const UNLOAD_RADIUS := 2
const REBASE_DISTANCE_M := 1800.0

var player: CharacterBody3D
var _world_offset := Vector2.ZERO
var _loaded: Dictionary = {} # Vector2i -> Node3D
var _height_cache: Dictionary = {} # tile key -> PackedFloat32Array
var _load_queue: Array[Vector2i] = []
var _timer := 0.0
var _has_reported_initial := false
var _last_center_tile := Vector2i(999999, 999999)
var _source_tile_count := -1
var _loaded_features := 0
var _feature_counts: Dictionary = {}
var _env_layer: Node3D = null
var _roads_layer: Node3D = null
var _pois_layer: Node3D = null
var _traffic_layer: Node3D = null

func configure(target_player: CharacterBody3D) -> void:
	player = target_player
	if _env_layer == null:
		_env_layer = ENV_LAYER.new()
		_env_layer.name = "YemenGeoEnvironmentLayer"
		add_child(_env_layer)
	if _roads_layer == null:
		_roads_layer = ROADS_LAYER.new()
		_roads_layer.name = "YemenRoadsLayer"
		add_child(_roads_layer)
	if _pois_layer == null:
		_pois_layer = POIS_LAYER.new()
		_pois_layer.name = "YemenPoisLayer"
		add_child(_pois_layer)
	if _traffic_layer == null:
		_traffic_layer = TRAFFIC_LAYER.new()
		_traffic_layer.name = "YemenTrafficLayer"
		add_child(_traffic_layer)

func get_world_offset() -> Vector2:
	return _world_offset

func get_current_world_xy() -> Vector2:
	if player == null:
		return Vector2.ZERO
	return _world_offset + Vector2(player.position.x, -player.position.z)

func teleport_to_world_xy(world_xy: Vector2, height_offset: float = 12.0) -> void:
	if player == null:
		return
	var local_x := world_xy.x - _world_offset.x
	var local_north := world_xy.y - _world_offset.y
	player.global_position = Vector3(local_x, get_ground_height(world_xy) + height_offset, -local_north)
	_last_center_tile = Vector2i(999999, 999999)
	_update_streaming(true)
	if _env_layer != null and _env_layer.has_method("update_for_world_xy"):
		_env_layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)
	if _roads_layer != null and _roads_layer.has_method("update_for_world_xy"):
		_roads_layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)
	if _pois_layer != null and _pois_layer.has_method("update_for_world_xy"):
		_pois_layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)
	if _traffic_layer != null and _traffic_layer.has_method("update_for_world_xy"):
		_traffic_layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)

func get_ground_height(world_xy: Vector2) -> float:
	var tile := PROJECTION.tile_for_xy(world_xy, TILE_SIZE_M)
	var key := PROJECTION.tile_key(tile)
	if not _height_cache.has(key):
		var loaded := _read_height_file(tile)
		if loaded.is_empty():
			return 0.0
		_height_cache[key] = loaded
	var heights: PackedFloat32Array = _height_cache[key]
	var count := int(sqrt(float(heights.size())))
	if count < 2:
		return 0.0
	var local := world_xy - Vector2(float(tile.x) * TILE_SIZE_M, float(tile.y) * TILE_SIZE_M)
	var ix := clampi(roundi(local.x / TILE_SIZE_M * float(count - 1)), 0, count - 1)
	var row := clampi(roundi((1.0 - local.y / TILE_SIZE_M) * float(count - 1)), 0, count - 1)
	return heights[row * count + ix]

func has_world_data() -> bool:
	var manifest_path := DATA_ROOT + "/world_manifest.json"
	if FileAccess.file_exists(manifest_path):
		return true
	var tile_dir := DirAccess.open(DATA_ROOT + "/tiles")
	if tile_dir != null and not tile_dir.get_files().is_empty():
		return true
	var terrain_dir := DirAccess.open(DATA_ROOT + "/terrain")
	return terrain_dir != null and not terrain_dir.get_files().is_empty()

func has_terrain_data() -> bool:
	var terrain_dir := DirAccess.open(DATA_ROOT + "/terrain")
	return terrain_dir != null and not terrain_dir.get_files().is_empty()

func has_sector_data_at_world_xy(world_xy: Vector2) -> bool:
	return _tile_file_exists(PROJECTION.tile_for_xy(world_xy, TILE_SIZE_M))

func _process(delta: float) -> void:
	if player == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.35 if PerfOptimizer.is_low_end() else 0.20
		_update_streaming(false)
	_rebase_if_needed()
	_load_one_queued_tile()
	if _env_layer != null and _env_layer.has_method("update_for_world_xy"):
		_env_layer.call("update_for_world_xy", get_current_world_xy(), _world_offset, self, delta, false)
	if _roads_layer != null and _roads_layer.has_method("update_for_world_xy"):
		_roads_layer.call("update_for_world_xy", get_current_world_xy(), _world_offset, self, delta, false)
	if _pois_layer != null and _pois_layer.has_method("update_for_world_xy"):
		_pois_layer.call("update_for_world_xy", get_current_world_xy(), _world_offset, self, delta, false)
	if _traffic_layer != null and _traffic_layer.has_method("update_for_world_xy"):
		_traffic_layer.call("update_for_world_xy", get_current_world_xy(), _world_offset, self, delta, false)

func _update_streaming(force: bool) -> void:
	var world_xy := get_current_world_xy()
	var center := PROJECTION.tile_for_xy(world_xy, TILE_SIZE_M)
	if not force and center == _last_center_tile:
		return
	_last_center_tile = center
	_load_queue.clear()
	for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var tile := center + Vector2i(dx, dz)
			if not _loaded.has(tile) and _tile_file_exists(tile):
				_load_queue.append(tile)
	for tile_variant in _loaded.keys():
		var tile: Vector2i = tile_variant
		if maxi(absi(tile.x - center.x), absi(tile.y - center.y)) > UNLOAD_RADIUS:
			var old_node: Node = _loaded[tile]
			if is_instance_valid(old_node):
				old_node.queue_free()
			_loaded.erase(tile)
			var old_count := int(_feature_counts.get(tile, 0))
			_loaded_features = maxi(0, _loaded_features - old_count)
			_feature_counts.erase(tile)
			_height_cache.erase(PROJECTION.tile_key(tile))
	if _load_queue.is_empty() and not _has_reported_initial:
		_has_reported_initial = true
		initial_tiles_ready.emit()
		if not has_world_data():
			tile_status_changed.emit("لم تُستورد بيانات الطرق والمباني والتضاريس بعد.")
		else:
			tile_status_changed.emit("لا توجد بيانات منشورة قرب هذه الإحداثية حتى الآن.")

func _tile_file_exists(tile: Vector2i) -> bool:
	var key := PROJECTION.tile_key(tile)
	if FileAccess.file_exists(DATA_ROOT + "/tiles/" + key + ".json") or FileAccess.file_exists(DATA_ROOT + "/terrain/" + _terrain_key_for_tile(tile) + ".bin") or FileAccess.file_exists(DATA_ROOT + "/boundaries/" + key + ".json"):
		return true
	# يضمن ظهور علامة المركز الإداري حتى إن كانت بلاطة المركز فقيرة ببيانات OSM.
	var tile_origin := Vector2(float(tile.x) * TILE_SIZE_M, float(tile.y) * TILE_SIZE_M)
	for district in DISTRICTS.get_all():
		var center_xy := PROJECTION.lat_lon_to_xy(float(district.get("lat", 0.0)), float(district.get("lon", 0.0)))
		if center_xy.x >= tile_origin.x and center_xy.x < tile_origin.x + TILE_SIZE_M and center_xy.y >= tile_origin.y and center_xy.y < tile_origin.y + TILE_SIZE_M:
			return true
	return false

func _load_one_queued_tile() -> void:
	if _load_queue.is_empty():
		if not _has_reported_initial:
			_has_reported_initial = true
			initial_tiles_ready.emit()
		return
	var tile: Vector2i = _load_queue.pop_front()
	if _loaded.has(tile):
		return
	var key := PROJECTION.tile_key(tile)
	var data: Dictionary = _read_tile_json(tile)
	var heights := _read_height_file(tile)
	if not heights.is_empty():
		_height_cache[key] = heights
	var tile_node := TILE_BUILDER.build_tile(self, data, key, TILE_SIZE_M, heights)
	var tile_origin := Vector2(float(tile.x) * TILE_SIZE_M, float(tile.y) * TILE_SIZE_M) - _world_offset
	tile_node.position = Vector3(tile_origin.x, 0.0, -tile_origin.y)
	_loaded[tile] = tile_node
	var roads: Array = data.get("roads", [])
	var buildings: Array = data.get("buildings", [])
	var land_areas: Array = data.get("land_areas", [])
	var feature_count := roads.size() + buildings.size() + land_areas.size()
	_feature_counts[tile] = feature_count
	_loaded_features += feature_count
	tile_status_changed.emit("قطاعات محمّلة: %d  |  عناصر طرق ومبانٍ نشطة: %d" % [_loaded.size(), _loaded_features])
	if heights.is_empty():
		tile_status_changed.emit("تنبيه: القطاع %s لا يغطيه DEM؛ يستخدم أرضية مؤقتة غير واقعية." % key)
	if _load_queue.is_empty() and not _has_reported_initial:
		_has_reported_initial = true
		initial_tiles_ready.emit()

func _read_tile_json(tile: Vector2i) -> Dictionary:
	var key := PROJECTION.tile_key(tile)
	var path := DATA_ROOT + "/tiles/" + key + ".json"
	var result: Dictionary = {"roads": [], "buildings": [], "land_areas": [], "pois": [], "boundaries": []}
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary and int(parsed.get("schema_version", 0)) == 1:
				result = parsed
			else:
				push_warning("قطاع OSM غير صالح: " + path)
	var boundary_path := DATA_ROOT + "/boundaries/" + key + ".json"
	if FileAccess.file_exists(boundary_path):
		var boundary_file := FileAccess.open(boundary_path, FileAccess.READ)
		if boundary_file != null:
			var boundary_data: Variant = JSON.parse_string(boundary_file.get_as_text())
			if boundary_data is Dictionary and int(boundary_data.get("schema_version", 0)) == 1:
				result["boundaries"] = boundary_data.get("boundaries", [])
	var tile_min_x := float(tile.x) * TILE_SIZE_M
	var tile_min_y := float(tile.y) * TILE_SIZE_M
	var centers: Array[Dictionary] = []
	for district in DISTRICTS.get_all():
		var center_xy := PROJECTION.lat_lon_to_xy(float(district.get("lat", 0.0)), float(district.get("lon", 0.0)))
		if center_xy.x >= tile_min_x and center_xy.x < tile_min_x + TILE_SIZE_M and center_xy.y >= tile_min_y and center_xy.y < tile_min_y + TILE_SIZE_M:
			centers.append({
				"id": str(district.get("id", "")),
				"name": str(district.get("name_ar", "")),
				"governorate": DISTRICTS.governorate_name(str(district.get("governorate_id", ""))),
				"x": center_xy.x - tile_min_x,
				"y": center_xy.y - tile_min_y
			})
	result["district_centers"] = centers
	return result

func _terrain_key_for_tile(tile: Vector2i) -> String:
	var terrain_tile := Vector2i(floori(float(tile.x) * TILE_SIZE_M / TERRAIN_TILE_SIZE_M), floori(float(tile.y) * TILE_SIZE_M / TERRAIN_TILE_SIZE_M))
	return PROJECTION.tile_key(terrain_tile)

func _read_height_file(tile: Vector2i) -> PackedFloat32Array:
	# يقرأ بلاطة DEM 10×10 كم مرمّزة كقيم uint16 بدقة 0.1م، ثم يستخرج شبكة قطاع لعب 1×1 كم.
	var terrain_key := _terrain_key_for_tile(tile)
	var path := DATA_ROOT + "/terrain/" + terrain_key + ".bin"
	if not FileAccess.file_exists(path):
		return PackedFloat32Array()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedFloat32Array()
	var expected_bytes := TERRAIN_SAMPLES * TERRAIN_SAMPLES * 2
	if file.get_length() != expected_bytes:
		push_warning("ملف DEM غير متوافق مع تنسيق 10 كم uint16: " + path)
		return PackedFloat32Array()
	var bytes := file.get_buffer(expected_bytes)
	var coarse := PackedFloat32Array()
	coarse.resize(TERRAIN_SAMPLES * TERRAIN_SAMPLES)
	for index in range(coarse.size()):
		coarse[index] = float(bytes.decode_u16(index * 2)) * 0.1 - 500.0
	var terrain_tile_x := floori(float(tile.x) / 10.0)
	var terrain_tile_z := floori(float(tile.y) / 10.0)
	var sub_x := tile.x - terrain_tile_x * 10
	var sub_z := tile.y - terrain_tile_z * 10
	var fine := PackedFloat32Array()
	fine.resize(TERRAIN_FINE_SAMPLES * TERRAIN_FINE_SAMPLES)
	var coarse_step := TERRAIN_TILE_SIZE_M / float(TERRAIN_SAMPLES - 1)
	for row in range(TERRAIN_FINE_SAMPLES):
		var north_m := float(sub_z * 1000) + (1.0 - float(row) / float(TERRAIN_FINE_SAMPLES - 1)) * TILE_SIZE_M
		var fy := clampf((TERRAIN_TILE_SIZE_M - north_m) / coarse_step, 0.0, float(TERRAIN_SAMPLES - 1))
		var y0 := clampi(floori(fy), 0, TERRAIN_SAMPLES - 1)
		var y1 := mini(y0 + 1, TERRAIN_SAMPLES - 1)
		var ty := fy - float(y0)
		for column in range(TERRAIN_FINE_SAMPLES):
			var east_m := float(sub_x * 1000) + float(column) / float(TERRAIN_FINE_SAMPLES - 1) * TILE_SIZE_M
			var fx := clampf(east_m / coarse_step, 0.0, float(TERRAIN_SAMPLES - 1))
			var x0 := clampi(floori(fx), 0, TERRAIN_SAMPLES - 1)
			var x1 := mini(x0 + 1, TERRAIN_SAMPLES - 1)
			var tx := fx - float(x0)
			var top := lerpf(coarse[y0 * TERRAIN_SAMPLES + x0], coarse[y0 * TERRAIN_SAMPLES + x1], tx)
			var bottom := lerpf(coarse[y1 * TERRAIN_SAMPLES + x0], coarse[y1 * TERRAIN_SAMPLES + x1], tx)
			fine[row * TERRAIN_FINE_SAMPLES + column] = lerpf(top, bottom, ty)
	return fine

func _rebase_if_needed() -> void:
	if absf(player.position.x) < REBASE_DISTANCE_M and absf(player.position.z) < REBASE_DISTANCE_M:
		return
	var shift_x := snappedf(player.position.x, TILE_SIZE_M)
	var shift_z := snappedf(player.position.z, TILE_SIZE_M)
	if absf(shift_x) < 1.0 and absf(shift_z) < 1.0:
		return
	_world_offset += Vector2(shift_x, -shift_z)
	player.position -= Vector3(shift_x, 0.0, shift_z)
	for tile_node_value in _loaded.values():
		var tile_node := tile_node_value as Node3D
		if is_instance_valid(tile_node):
			tile_node.position -= Vector3(shift_x, 0.0, shift_z)
	if _env_layer != null and _env_layer.has_method("apply_origin_shift"):
		_env_layer.call("apply_origin_shift", Vector3(shift_x, 0.0, shift_z))
	if _roads_layer != null and _roads_layer.has_method("apply_origin_shift"):
		_roads_layer.call("apply_origin_shift", Vector3(shift_x, 0.0, shift_z))
	if _pois_layer != null and _pois_layer.has_method("apply_origin_shift"):
		_pois_layer.call("apply_origin_shift", Vector3(shift_x, 0.0, shift_z))
	if _traffic_layer != null and _traffic_layer.has_method("apply_origin_shift"):
		_traffic_layer.call("apply_origin_shift", Vector3(shift_x, 0.0, shift_z))
	_last_center_tile = Vector2i(999999, 999999)
	_update_streaming(true)

func get_loaded_tile_count() -> int:
	return _loaded.size()
