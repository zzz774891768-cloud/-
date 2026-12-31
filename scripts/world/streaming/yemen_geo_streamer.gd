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
const BUILDINGS_LAYER := preload("res://scripts/world/streaming/yemen_buildings_layer.gd")
const POIS_LAYER := preload("res://scripts/world/streaming/yemen_pois_layer.gd")
const TRAFFIC_LAYER := preload("res://scripts/world/streaming/yemen_traffic_layer.gd")
const DATA_ROOT := "res://data/world"
const TILE_SIZE_M := 1000.0
const TERRAIN_TILE_SIZE_M := 10000.0
const TERRAIN_SAMPLES_REGIONAL := 334
const TERRAIN_SAMPLES_NATIONAL := 112
const TERRAIN_FINE_SAMPLES_REGIONAL := 34
const TERRAIN_FINE_SAMPLES_NATIONAL := 12
const LOAD_RADIUS := 1
const UNLOAD_RADIUS := 2
const REBASE_DISTANCE_M := 1800.0

var player: CharacterBody3D
var _world_offset := Vector2.ZERO
var _loaded: Dictionary = {} # Vector2i -> Node3D
var _height_cache: Dictionary = {} # tile key -> PackedFloat32Array
var _land_mask_cache: Dictionary = {} # terrain tile key -> PackedByteArray
var _load_queue: Array[Vector2i] = []
var _timer := 0.0
var _has_reported_initial := false
var _last_center_tile := Vector2i(999999, 999999)
var _additional_streaming_anchors: Array[Vector3] = []
var _last_stream_centers: Array[Vector2i] = []
var _source_tile_count := -1
var _loaded_features := 0
var _feature_counts: Dictionary = {}
var _env_layer: Node3D = null
var _roads_layer: Node3D = null
var _buildings_layer: Node3D = null
var _pois_layer: Node3D = null
var _traffic_layer: Node3D = null
var _terrain_samples := TERRAIN_SAMPLES_NATIONAL
var _terrain_fine_samples := TERRAIN_FINE_SAMPLES_NATIONAL
var _terrain_manifest_loaded := false
var _land_masks_required := false

func _ready() -> void:
	_load_terrain_manifest()

func _load_terrain_manifest() -> void:
	if _terrain_manifest_loaded:
		return
	_terrain_manifest_loaded = true
	var path := DATA_ROOT + "/terrain_manifest.json"
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_warning("فهرس تضاريس اليمن غير صالح؛ يستخدم عالم اللعب إعداد LOD الوطني الافتراضي.")
		return
	_land_masks_required = bool(parsed.get("land_mask_files", false))
	var samples := int(parsed.get("samples_per_side", 0))
	if samples == TERRAIN_SAMPLES_REGIONAL:
		_terrain_samples = TERRAIN_SAMPLES_REGIONAL
		_terrain_fine_samples = TERRAIN_FINE_SAMPLES_REGIONAL
	elif samples == TERRAIN_SAMPLES_NATIONAL:
		_terrain_samples = TERRAIN_SAMPLES_NATIONAL
		_terrain_fine_samples = TERRAIN_FINE_SAMPLES_NATIONAL
	else:
		push_warning("دقة DEM غير مدعومة: %d" % samples)


func set_initial_world_offset(offset: Vector2) -> void:
	# تُستخدم قيمة موحدة من إعداد المباراة؛ لا يُعاد ضبطها محلياً لكل جهاز.
	_world_offset = offset

func has_full_yemen_world_data() -> bool:
	var world_path := DATA_ROOT + "/world_manifest.json"
	var terrain_path := DATA_ROOT + "/terrain_manifest.json"
	if not FileAccess.file_exists(world_path) or not FileAccess.file_exists(terrain_path):
		return false
	var world_file := FileAccess.open(world_path, FileAccess.READ)
	var terrain_file := FileAccess.open(terrain_path, FileAccess.READ)
	if world_file == null or terrain_file == null:
		return false
	var world_data: Variant = JSON.parse_string(world_file.get_as_text())
	var terrain_data: Variant = JSON.parse_string(terrain_file.get_as_text())
	if not world_data is Dictionary or not terrain_data is Dictionary:
		return false
	var bbox: Variant = world_data.get("region_bbox_wgs84", null)
	if not bbox is Array or bbox.size() != 4:
		return false
	# west, south, east, north: حدود نطاق اليمن الوطني المعتمد في Workflow.
	if float(bbox[0]) > 41.51 or float(bbox[1]) > 11.51 or float(bbox[2]) < 54.99 or float(bbox[3]) < 19.49:
		return false
	if int(world_data.get("tile_count", 0)) < 100:
		return false
	if int(terrain_data.get("samples_per_side", 0)) != TERRAIN_SAMPLES_NATIONAL:
		return false
	if not bool(terrain_data.get("land_mask_files", false)):
		return false
	var terrain_records: Variant = terrain_data.get("records", null)
	if not terrain_records is Array or terrain_records.is_empty():
		return false
	return DISTRICTS.get_all().size() >= 330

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
	if _buildings_layer == null:
		_buildings_layer = BUILDINGS_LAYER.new()
		_buildings_layer.name = "YemenResidentialBuildingsLayer"
		add_child(_buildings_layer)
	if _pois_layer == null:
		_pois_layer = POIS_LAYER.new()
		_pois_layer.name = "YemenPoisLayer"
		add_child(_pois_layer)
	if _traffic_layer == null:
		_traffic_layer = TRAFFIC_LAYER.new()
		_traffic_layer.name = "YemenTrafficLayer"
		add_child(_traffic_layer)

func wait_until_initial_tiles_ready() -> void:
	# لا نفقد إشارة الجاهزية إذا لم توجد ملفات قرب نقطة البدء وأُطلقت الإشارة فورًا.
	while not _has_reported_initial and is_inside_tree():
		await get_tree().process_frame

func is_on_mapped_road(local_position: Vector3, extra_margin_m: float = 2.5) -> bool:
	if _roads_layer == null or not is_instance_valid(_roads_layer):
		return false
	if not _roads_layer.has_method("is_on_road_at_world_xy"):
		return false
	var world_xy := _world_offset + Vector2(local_position.x, -local_position.z)
	return bool(_roads_layer.call("is_on_road_at_world_xy", world_xy, extra_margin_m))

func get_world_offset() -> Vector2:
	return _world_offset

func set_additional_streaming_anchors(anchors: Array[Vector3]) -> void:
	# المضيف يحتاج تضاريس وتصادمات حول الأصدقاء البعيدين أيضاً؛ كل الأجهزة تستخدم الإحداثيات الوطنية نفسها.
	_additional_streaming_anchors.clear()
	for anchor in anchors:
		if is_finite(anchor.x) and is_finite(anchor.y) and is_finite(anchor.z):
			_additional_streaming_anchors.append(anchor)

func _get_stream_center_tiles() -> Array[Vector2i]:
	var centers: Array[Vector2i] = []
	var local_tile := PROJECTION.tile_for_xy(get_current_world_xy(), TILE_SIZE_M)
	centers.append(local_tile)
	for anchor in _additional_streaming_anchors:
		var world_xy := _world_offset + Vector2(anchor.x, -anchor.z)
		var tile := PROJECTION.tile_for_xy(world_xy, TILE_SIZE_M)
		if not centers.has(tile):
			centers.append(tile)
	# حد أعلى لحماية الأجهزة المضيفة الضعيفة في الغرف الكبيرة؛ اللاعب المحلي لا يُحذف من الأولوية.
	var anchor_limit := 3 if PerfOptimizer.is_low_end() else 11
	if centers.size() > anchor_limit + 1:
		centers.resize(anchor_limit + 1)
	return centers

func _tile_distance_to_centers(tile: Vector2i, centers: Array[Vector2i]) -> int:
	var best := 2147483647
	for center in centers:
		var dx := absi(tile.x - center.x)
		var dy := absi(tile.y - center.y)
		best = mini(best, dx * dx + dy * dy)
	return best

func get_current_world_xy() -> Vector2:
	if player == null:
		return Vector2.ZERO
	var tracked_position: Vector3 = player.global_position
	# عند القيادة تبقى شخصية اللاعب في مكانها الفيزيائي بينما تتحرك المركبة؛
	# لذلك يجب أن تتبع القطاعات المركبة حتى لا ينقطع الطريق أمام السائق.
	var vehicle_value: Variant = player.get("current_vehicle")
	if vehicle_value is Node3D and is_instance_valid(vehicle_value):
		tracked_position = (vehicle_value as Node3D).global_position
	return _world_offset + Vector2(tracked_position.x, -tracked_position.z)

func teleport_to_world_xy(world_xy: Vector2, height_offset: float = 12.0) -> void:
	if player == null:
		return
	var local_x := world_xy.x - _world_offset.x
	var local_north := world_xy.y - _world_offset.y
	player.global_position = Vector3(local_x, get_ground_height(world_xy) + height_offset, -local_north)
	_last_center_tile = Vector2i(999999, 999999)
	_last_stream_centers.clear()
	_update_streaming(true)
	if _env_layer != null and _env_layer.has_method("update_for_world_xy"):
		_env_layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)
	if _roads_layer != null and _roads_layer.has_method("update_for_world_xy"):
		_roads_layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)
	if _buildings_layer != null and _buildings_layer.has_method("update_for_world_xy"):
		_buildings_layer.call("update_for_world_xy", world_xy, _world_offset, self, 0.0, true)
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
	var tile := PROJECTION.tile_for_xy(world_xy, TILE_SIZE_M)
	if not _tile_file_exists(tile):
		return false
	return _is_land_at_world_xy(world_xy)

func _is_land_at_world_xy(world_xy: Vector2) -> bool:
	if not _land_masks_required:
		return true # توافق مع ملفات العوالم القديمة التي لا تحتوي قناع يابسة.
	var terrain_tile := Vector2i(floori(world_xy.x / TERRAIN_TILE_SIZE_M), floori(world_xy.y / TERRAIN_TILE_SIZE_M))
	var terrain_key := PROJECTION.tile_key(terrain_tile)
	if not _land_mask_cache.has(terrain_key):
		var path := DATA_ROOT + "/terrain/land_" + terrain_key + ".bin"
		if not FileAccess.file_exists(path):
			return false # عند اشتراط القناع، أي نقص بيانات يمنع الانتقال بدل إسقاط اللاعب فوق البحر.
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			return false
		var expected := _terrain_samples * _terrain_samples
		if file.get_length() != expected:
			push_warning("قناع اليابسة غير متوافق: " + path)
			return false
		_land_mask_cache[terrain_key] = file.get_buffer(expected)
	var mask: PackedByteArray = _land_mask_cache[terrain_key]
	var local := world_xy - Vector2(float(terrain_tile.x) * TERRAIN_TILE_SIZE_M, float(terrain_tile.y) * TERRAIN_TILE_SIZE_M)
	var column := clampi(floori(local.x / TERRAIN_TILE_SIZE_M * float(_terrain_samples)), 0, _terrain_samples - 1)
	var row := clampi(floori((1.0 - local.y / TERRAIN_TILE_SIZE_M) * float(_terrain_samples)), 0, _terrain_samples - 1)
	return mask[row * _terrain_samples + column] > 0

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
	if _buildings_layer != null and _buildings_layer.has_method("update_for_world_xy"):
		_buildings_layer.call("update_for_world_xy", get_current_world_xy(), _world_offset, self, delta, false)
	if _pois_layer != null and _pois_layer.has_method("update_for_world_xy"):
		_pois_layer.call("update_for_world_xy", get_current_world_xy(), _world_offset, self, delta, false)
	if _traffic_layer != null and _traffic_layer.has_method("update_for_world_xy"):
		_traffic_layer.call("update_for_world_xy", get_current_world_xy(), _world_offset, self, delta, false)
	_update_player_water_state(delta)

func _update_player_water_state(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var water_y := -9999.0
	if _env_layer != null and _env_layer.has_method("get_water_surface_at"):
		water_y = float(_env_layer.call("get_water_surface_at", player.global_position))
	# المحيط والبحر المفتوح: لا توجد أرضية تصادم في خلايا DEM الصفرية.
	# نعتمد قناع اليابسة لتحديد السباحة خارج مجاري المياه المحلية.
	if water_y <= -9000.0 and not _is_land_at_world_xy(get_current_world_xy()):
		water_y = -0.35
	if water_y > -9000.0 and player.global_position.y <= water_y + 0.35:
		player.global_position.y = lerpf(player.global_position.y, water_y - 0.12, minf(1.0, delta * 5.0))
		if player is CharacterBody3D:
			var body := player as CharacterBody3D
			if body.velocity.y < 0.0:
				body.velocity.y = 0.0
			body.set_meta("is_swimming", true)
	elif player is CharacterBody3D:
		(player as CharacterBody3D).set_meta("is_swimming", false)

func _update_streaming(force: bool) -> void:
	var centers := _get_stream_center_tiles()
	if not force and centers == _last_stream_centers:
		return
	_last_stream_centers = centers.duplicate()
	_last_center_tile = centers[0] if not centers.is_empty() else Vector2i(999999, 999999)
	var wanted: Dictionary = {}
	for center in centers:
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
				wanted[center + Vector2i(dx, dz)] = true
	_load_queue.clear()
	for tile_variant in wanted.keys():
		var tile: Vector2i = tile_variant
		if not _loaded.has(tile) and _tile_file_exists(tile):
			_load_queue.append(tile)
	_load_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _tile_distance_to_centers(a, centers) < _tile_distance_to_centers(b, centers)
	)
	for tile_variant in _loaded.keys():
		var tile: Vector2i = tile_variant
		var keep := false
		for center in centers:
			if maxi(absi(tile.x - center.x), absi(tile.y - center.y)) <= UNLOAD_RADIUS:
				keep = true
				break
		if not keep:
			var old_node: Node = _loaded[tile]
			if is_instance_valid(old_node):
				old_node.queue_free()
			_loaded.erase(tile)
			var old_count := int(_feature_counts.get(tile, 0))
			_loaded_features = maxi(0, _loaded_features - old_count)
			_feature_counts.erase(tile)
			_height_cache.erase(PROJECTION.tile_key(tile))
			_land_mask_cache.erase(_terrain_key_for_tile(tile))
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
	var feature_count: int = roads.size() + (data.get("waterways", []) as Array).size() + buildings.size() + land_areas.size()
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
	var result: Dictionary = {"roads": [], "waterways": [], "buildings": [], "land_areas": [], "pois": [], "boundaries": []}
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary and int(parsed.get("schema_version", 0)) in [1, 2]:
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
	var expected_bytes := _terrain_samples * _terrain_samples * 2
	if file.get_length() != expected_bytes:
		push_warning("ملف DEM غير متوافق مع تنسيق 10 كم uint16: " + path)
		return PackedFloat32Array()
	var bytes := file.get_buffer(expected_bytes)
	var coarse := PackedFloat32Array()
	coarse.resize(_terrain_samples * _terrain_samples)
	for index in range(coarse.size()):
		coarse[index] = float(bytes.decode_u16(index * 2)) * 0.1 - 500.0
	var terrain_tile_x := floori(float(tile.x) / 10.0)
	var terrain_tile_z := floori(float(tile.y) / 10.0)
	var sub_x := tile.x - terrain_tile_x * 10
	var sub_z := tile.y - terrain_tile_z * 10
	var fine := PackedFloat32Array()
	fine.resize(_terrain_fine_samples * _terrain_fine_samples)
	var coarse_step := TERRAIN_TILE_SIZE_M / float(_terrain_samples - 1)
	for row in range(_terrain_fine_samples):
		var north_m := float(sub_z * 1000) + (1.0 - float(row) / float(_terrain_fine_samples - 1)) * TILE_SIZE_M
		var fy := clampf((TERRAIN_TILE_SIZE_M - north_m) / coarse_step, 0.0, float(_terrain_samples - 1))
		var y0 := clampi(floori(fy), 0, _terrain_samples - 1)
		var y1 := mini(y0 + 1, _terrain_samples - 1)
		var ty := fy - float(y0)
		for column in range(_terrain_fine_samples):
			var east_m := float(sub_x * 1000) + float(column) / float(_terrain_fine_samples - 1) * TILE_SIZE_M
			var fx := clampf(east_m / coarse_step, 0.0, float(_terrain_samples - 1))
			var x0 := clampi(floori(fx), 0, _terrain_samples - 1)
			var x1 := mini(x0 + 1, _terrain_samples - 1)
			var tx := fx - float(x0)
			var top := lerpf(coarse[y0 * _terrain_samples + x0], coarse[y0 * _terrain_samples + x1], tx)
			var bottom := lerpf(coarse[y1 * _terrain_samples + x0], coarse[y1 * _terrain_samples + x1], tx)
			fine[row * _terrain_fine_samples + column] = lerpf(top, bottom, ty)
	return fine

func _rebase_if_needed() -> void:
	# عالم اليمن الوطني يستخدم أصل إسقاط ثابتًا في اللعب الفردي والجماعي.
	# إعادة التمركز المحلي ستفصل المركبات والطلقات واللاعبين عن إحداثياتها
	# المشتركة، لذلك نحتفظ بإطار الإحداثيات نفسه طوال المباراة.
	return

func get_loaded_tile_count() -> int:
	return _loaded.size()
