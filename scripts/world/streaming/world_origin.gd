class_name WorldOrigin
extends Node
## الجزء 2: نظام نقطة الأصل المتحركة (Floating Origin) لعالم 600×600 كم.
## يمنع اهتزاز الكاميرا والفيزياء في دقة 32-bit float على أندرويد.
## الموقع العام يُخزّن كـ (sector: Vector2i + local_pos: Vector3) حيث كل قطاع 2×2 كم.

signal origin_shifted(delta_sector: Vector2i, shift_meters: Vector3)
signal sector_changed(active_sector: Vector2i)

const WORLD_SIZE_KM := 600.0
const WORLD_HALF_KM := 300.0
const SECTOR_SIZE_M := 2000.0 # حجم القطاع الواحد = 2 × 2 كم
const SHIFT_THRESHOLD_M := 1000.0 # يُعاد تمركز العالم عند ابتعاد اللاعب بأكثر من 1 كم عن الأصل
const LOAD_RADIUS_SECTORS := 2 # تحميل القطاعات القريبة فقط لتوفير الذاكرة
const ACTIVE_SIM_RADIUS_M := 650.0 # إيقاف المحاكاة التفصيلية للبعيد

const AIRPORTS := [
	{"id": "amanat_alasimah", "name": "مطار صنعاء الدولي", "world_km": Vector2(0.0, 0.0)},
	{"id": "aden", "name": "مطار عدن الدولي", "world_km": Vector2(23.3, 224.4)},
	{"id": "hadramout", "name": "مطار سيئون الدولي", "world_km": Vector2(128.6, -52.2)},
	{"id": "socotra", "name": "مطار سقطرى", "world_km": Vector2(275.3, 237.6)},
]

const BOAT_ROUTES := [
	{"from": "hadramout", "to": "socotra", "name": "عبارة المكلا — سقطرى"},
	{"from": "mahrah", "to": "socotra", "name": "قارب الغيضة — سقطرى"},
]

var origin_sector := Vector2i.ZERO
var visited_cities: Dictionary = {"amanat_alasimah": true}
var autopilot_enabled := false
var _loaded_sectors: Dictionary = {}

## تحويل موقع محلي إلى موقع عام متفق عليه في الشبكة (LAN)
func local_to_global(local_pos: Vector3) -> Dictionary:
	var sx := origin_sector.x + int(floor(local_pos.x / SECTOR_SIZE_M))
	var sz := origin_sector.y + int(floor(local_pos.z / SECTOR_SIZE_M))
	var lx := fposmod(local_pos.x, SECTOR_SIZE_M)
	var lz := fposmod(local_pos.z, SECTOR_SIZE_M)
	return {"sector": Vector2i(sx, sz), "local": Vector3(lx, local_pos.y, lz)}

## تحويل موقع عام من الشبكة إلى موقع محلي داخل الجهاز الحالي
func global_to_local(global_data: Dictionary) -> Vector3:
	var sec: Vector2i = global_data.get("sector", Vector2i.ZERO)
	var loc: Vector3 = global_data.get("local", Vector3.ZERO)
	var dx := float(sec.x - origin_sector.x) * SECTOR_SIZE_M
	var dz := float(sec.y - origin_sector.y) * SECTOR_SIZE_M
	return Vector3(dx + loc.x, loc.y, dz + loc.z)

## إحداثيات الكيلومتر العالمية الحقيقية (600×600 كم)
func local_to_world_km(local_pos: Vector3) -> Vector2:
	var mx := float(origin_sector.x) * SECTOR_SIZE_M + local_pos.x
	var mz := float(origin_sector.y) * SECTOR_SIZE_M + local_pos.z
	return Vector2(mx / 1000.0, mz / 1000.0)

## فحص إعادة تمركز نقطة الأصل عند ابتعاد اللاعب
func update_focus(player_local_pos: Vector3) -> Vector3:
	var dx := 0
	var dz := 0
	if absf(player_local_pos.x) > SHIFT_THRESHOLD_M:
		dx = int(round(player_local_pos.x / SECTOR_SIZE_M))
	if absf(player_local_pos.z) > SHIFT_THRESHOLD_M:
		dz = int(round(player_local_pos.z / SECTOR_SIZE_M))
	if dx == 0 and dz == 0:
		return Vector3.ZERO
	var delta := Vector2i(dx, dz)
	origin_sector += delta
	var shift := Vector3(float(-dx) * SECTOR_SIZE_M, 0.0, float(-dz) * SECTOR_SIZE_M)
	_refresh_loaded_sectors()
	origin_shifted.emit(delta, shift)
	sector_changed.emit(origin_sector)
	return shift

## نموذج LAN عند تباعد اللاعبين:
## المضيف (Host) يظل مسؤولاً عن محاكاة القطاعات المشغولة فقط (الموجود فيها لاعب متصل)،
## بينما تُجمّد القطاعات الفارغة لتقليل الحمل على الهاتف المضيف.
func occupied_sectors(peer_global_positions: Array) -> Array:
	var out: Array = []
	for g in peer_global_positions:
		var sec: Vector2i = g.get("sector", Vector2i.ZERO)
		if not out.has(sec):
			out.append(sec)
	return out

func _refresh_loaded_sectors() -> void:
	var keep: Dictionary = {}
	for sx in range(origin_sector.x - LOAD_RADIUS_SECTORS, origin_sector.x + LOAD_RADIUS_SECTORS + 1):
		for sz in range(origin_sector.y - LOAD_RADIUS_SECTORS, origin_sector.y + LOAD_RADIUS_SECTORS + 1):
			var key := Vector2i(sx, sz)
			keep[key] = true
			if not _loaded_sectors.has(key):
				_loaded_sectors[key] = true
	for old_key in _loaded_sectors.keys():
		if not keep.has(old_key):
			_loaded_sectors.erase(old_key)

func should_simulate_entity(entity_local_pos: Vector3, player_local_pos: Vector3) -> bool:
	return entity_local_pos.distance_squared_to(player_local_pos) <= ACTIVE_SIM_RADIUS_M * ACTIVE_SIM_RADIUS_M

func mark_city_visited(gov_id: String) -> void:
	visited_cities[gov_id] = true

func can_fast_travel(gov_id: String) -> bool:
	return visited_cities.has(gov_id) or _is_airport_city(gov_id)

func _is_airport_city(gov_id: String) -> bool:
	for a in AIRPORTS:
		if str(a["id"]) == gov_id:
			return true
	return false

## تحويل إحداثي كيلومتر عالمي إلى (قطاع + إزاحة محلية) للسفر السريع أو المطار أو القارب
func world_km_to_global(world_km: Vector2) -> Dictionary:
	var mx := world_km.x * 1000.0
	var mz := world_km.y * 1000.0
	var sx := int(floor(mx / SECTOR_SIZE_M))
	var sz := int(floor(mz / SECTOR_SIZE_M))
	return {
		"sector": Vector2i(sx, sz),
		"local": Vector3(mx - float(sx) * SECTOR_SIZE_M, 0.0, mz - float(sz) * SECTOR_SIZE_M),
	}
