class_name YemenBuildingsLayer
extends Node3D
## طبقة البيوت السكنية الحقيقية في اليمن (444,653 مبنى من yemen-261229.osm.pbf).
## تُقرأ من ملفات ثنائية خفيفة (float32 lat/lon) لكل محافظة وتُرسم عبر MultiMeshInstance3D
## بنداء رسم واحد (1 Draw Call) للحفاظ على سرعة الهواتف الضعيفة.

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
const SETTLEMENTS := preload("res://scripts/world/streaming/yemen_settlements_catalog.gd")

const BLDG_DIR := "res://data/geo/buildings/"
const REBUILD_MOVE_THRESHOLD_M := 140.0
const UPDATE_INTERVAL_LOW := 0.90
const UPDATE_INTERVAL_HIGH := 0.50

var _cache: Dictionary = {} # gov_id -> PackedVector2Array (world xy)
var _order: Array[String] = []
var _last_center_xy := Vector2(1e12, 1e12)
var _timer := 0.0
var _mmi: MultiMeshInstance3D
var _mm: MultiMesh
var _active_count := 0

const PALETTE := [
	Color(0.84, 0.76, 0.64),
	Color(0.76, 0.66, 0.52),
	Color(0.70, 0.56, 0.42),
	Color(0.88, 0.84, 0.76),
	Color(0.66, 0.58, 0.48),
]

func _ready() -> void:
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "ResidentialMultiMesh"
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.90
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	box.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mm.instance_count = 0
	_mmi.multimesh = _mm
	add_child(_mmi)

func get_active_count() -> int:
	return _active_count

func apply_origin_shift(shift: Vector3) -> void:
	if _mmi != null and is_instance_valid(_mmi):
		_mmi.position -= shift

func _get_buildings_for_gov(gov_id: String) -> PackedVector2Array:
	if gov_id.is_empty():
		return PackedVector2Array()
	if _cache.has(gov_id):
		_touch_lru(gov_id)
		return _cache[gov_id]
	var path: String = BLDG_DIR + gov_id + ".bin"
	var out := PackedVector2Array()
	if not FileAccess.file_exists(path):
		return out
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return out
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	var count: int = bytes.size() / 8
	out.resize(count)
	for i in range(count):
		var off: int = i * 8
		var lat: float = bytes.decode_float(off)
		var lon: float = bytes.decode_float(off + 4)
		out[i] = PROJECTION.lat_lon_to_xy(lat, lon)
	_cache[gov_id] = out
	_touch_lru(gov_id)
	var cap: int = 2 if PerfOptimizer.is_low_end() else 3
	while _order.size() > cap:
		var oldest: String = str(_order.pop_front())
		_cache.erase(oldest)
	return out

func _touch_lru(gov_id: String) -> void:
	_order.erase(gov_id)
	_order.append(gov_id)

func update_for_world_xy(world_xy: Vector2, world_offset: Vector2, streamer: Node, delta: float, force: bool = false) -> void:
	if _mm == null:
		return
	_timer -= delta
	if not force and _timer > 0.0:
		return
	var low: bool = PerfOptimizer.is_low_end()
	_timer = UPDATE_INTERVAL_LOW if low else UPDATE_INTERVAL_HIGH
	if not force and world_xy.distance_to(_last_center_xy) < REBUILD_MOVE_THRESHOLD_M:
		return
	_last_center_xy = world_xy
	_mmi.position = Vector3.ZERO

	var radius: float = 480.0 if low else 780.0
	var r2: float = radius * radius
	var max_inst: int = 800 if low else 2000

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for gid in SETTLEMENTS.get_nearest_governorate_ids(world_xy, 2):
		var pts: PackedVector2Array = _get_buildings_for_gov(gid)
		for i in range(pts.size()):
			var p: Vector2 = pts[i]
			var dx: float = p.x - world_xy.x
			var dy: float = p.y - world_xy.y
			if dx * dx + dy * dy > r2:
				continue
			var gy: float = 0.0
			if streamer != null and streamer.has_method("get_ground_height"):
				gy = float(streamer.call("get_ground_height", p))
			var h: int = absi(int(p.x * 0.73 + p.y * 1.19))
			var bw: float = 5.5 + float(h % 7) * 0.9
			var bd: float = 5.5 + float((h / 7) % 7) * 0.9
			var bh: float = 3.8 + float((h / 49) % 4) * 3.1
			var yaw: float = float(h % 4) * (PI * 0.5)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(bw, bh, bd))
			var pos := Vector3(p.x - world_offset.x, gy + bh * 0.5, -(p.y - world_offset.y))
			transforms.append(Transform3D(basis, pos))
			var col: Color = PALETTE[h % PALETTE.size()]
			colors.append(col)
			if transforms.size() >= max_inst:
				break
		if transforms.size() >= max_inst:
			break

	_mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		_mm.set_instance_transform(idx, transforms[idx])
		_mm.set_instance_color(idx, colors[idx])
	_active_count = transforms.size()
