class_name YemenSettlementsCatalog
extends RefCounted
## فهرس المدن والقرى والتجمعات السكانية في اليمن (22 محافظة، 78,328 موقعاً مسمى).
## يحمّل المدن والبلدات الرئيسية (266) فوراً، ويحمّل ملفات القرى لكل محافظة عند الحاجة فقط (Lazy Loading)
## لحماية ذاكرة الهواتف الضعيفة مع دعم الإحداثيات الحقيقية 1:1 عبر YemenGeoProjection.

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
const DISTRICTS := preload("res://scripts/world/district_catalog.gd")

const CITIES_PATH := "res://data/geo/yemen_cities_towns.json"
const SETTLEMENTS_DIR := "res://data/geo/settlements/"
const LAT_MIN := 11.5
const LAT_MAX := 19.5
const LON_MIN := 41.5
const LON_MAX := 55.0

static var _cities_loaded := false
static var _cities: Array[Dictionary] = []
static var _gov_cache: Dictionary = {} # gov_id -> Array[Dictionary]
static var _gov_order: Array[String] = [] # للـ LRU cache

static func _valid_lat_lon(lat: float, lon: float) -> bool:
	return is_finite(lat) and is_finite(lon) and lat >= LAT_MIN and lat <= LAT_MAX and lon >= LON_MIN and lon <= LON_MAX

static func _load_cities() -> void:
	if _cities_loaded:
		return
	_cities_loaded = true
	if not FileAccess.file_exists(CITIES_PATH):
		push_warning("YemenSettlementsCatalog: الملف غير موجود: " + CITIES_PATH)
		return
	var file := FileAccess.open(CITIES_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", 0)) != 1:
		return
	_cities = _parse_places(parsed.get("places", []))

static func _parse_places(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		return out
	var seen: Dictionary = {}
	for entry in raw:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var id := str(item.get("id", ""))
		var nm := str(item.get("name_ar", "")).strip_edges()
		var lat := float(item.get("lat", 999.0))
		var lon := float(item.get("lon", 999.0))
		if id.is_empty() or nm.is_empty() or seen.has(id) or not _valid_lat_lon(lat, lon):
			continue
		seen[id] = true
		var copy: Dictionary = item.duplicate()
		var xy := PROJECTION.lat_lon_to_xy(lat, lon)
		copy["x"] = xy.x
		copy["y"] = xy.y
		out.append(copy)
	return out

static func get_cities_and_towns() -> Array[Dictionary]:
	_load_cities()
	return _cities

static func get_settlements_in_governorate(gov_id: String) -> Array[Dictionary]:
	if gov_id.is_empty():
		return []
	if _gov_cache.has(gov_id):
		_touch_lru(gov_id)
		return _gov_cache[gov_id]
	var path := SETTLEMENTS_DIR + gov_id + ".json"
	if not FileAccess.file_exists(path):
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", 0)) != 1:
		return []
	var places := _parse_places(parsed.get("places", []))
	_gov_cache[gov_id] = places
	_touch_lru(gov_id)
	_evict_if_needed()
	return places

static func _touch_lru(gov_id: String) -> void:
	_gov_order.erase(gov_id)
	_gov_order.append(gov_id)

static func _evict_if_needed() -> void:
	var cap := 3 if PerfOptimizer.is_low_end() else 6
	while _gov_order.size() > cap:
		var oldest: String = str(_gov_order.pop_front())
		_gov_cache.erase(oldest)

static func get_nearest_governorate_ids(world_xy: Vector2, max_count: int = 2) -> Array[String]:
	var pairs: Array = []
	for gov in DISTRICTS.get_governorates():
		var gxy := PROJECTION.lat_lon_to_xy(float(gov.get("lat", 0.0)), float(gov.get("lon", 0.0)))
		var d2 := (gxy - world_xy).length_squared()
		pairs.append([d2, str(gov.get("id", ""))])
	pairs.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var out: Array[String] = []
	for i in range(mini(max_count, pairs.size())):
		var gid := str(pairs[i][1])
		if not gid.is_empty():
			out.append(gid)
	return out

static func get_settlements_near(world_xy: Vector2, radius_m: float, max_tier: int = 5, max_results: int = 60) -> Array[Dictionary]:
	_load_cities()
	var r2 := radius_m * radius_m
	var seen: Dictionary = {}
	var results: Array[Dictionary] = []
	# المدن والبلدات الرئيسية أولاً (تعمل حتى عبر حدود المحافظات)
	for city in _cities:
		if int(city.get("tier", 2)) > max_tier:
			continue
		var d2 := Vector2(float(city["x"]) - world_xy.x, float(city["y"]) - world_xy.y).length_squared()
		if d2 <= r2:
			seen[str(city.get("id", ""))] = true
			var c := city.duplicate()
			c["dist_m"] = sqrt(d2)
			results.append(c)
	# ثم القرى والتجمعات من أقرب محافظتين لضمان عدم اختفاء قرى الحدود
	if max_tier >= 3:
		for gid in get_nearest_governorate_ids(world_xy, 2):
			for item in get_settlements_in_governorate(gid):
				var id := str(item.get("id", ""))
				if seen.has(id) or int(item.get("tier", 5)) > max_tier:
					continue
				var d2 := Vector2(float(item["x"]) - world_xy.x, float(item["y"]) - world_xy.y).length_squared()
				if d2 <= r2:
					seen[id] = true
					var s := item.duplicate()
					s["dist_m"] = sqrt(d2)
					results.append(s)
	results.sort_custom(func(a, b):
		var ta := int(a.get("tier", 5))
		var tb := int(b.get("tier", 5))
		if ta != tb:
			return ta < tb
		return float(a.get("dist_m", 0.0)) < float(b.get("dist_m", 0.0))
	)
	if results.size() > max_results:
		results.resize(max_results)
	return results

static func find_by_name(query: String, include_loaded_villages: bool = true) -> Dictionary:
	_load_cities()
	var needle := query.strip_edges().to_lower()
	if needle.is_empty():
		return {}
	var partial: Dictionary = {}
	for city in _cities:
		var nm := str(city.get("name_ar", "")).strip_edges().to_lower()
		if nm == needle:
			return city
		if partial.is_empty() and nm.contains(needle):
			partial = city
	if include_loaded_villages:
		for gid in _gov_cache.keys():
			for item in _gov_cache[gid]:
				var nm := str(item.get("name_ar", "")).strip_edges().to_lower()
				if nm == needle:
					return item
				if partial.is_empty() and nm.contains(needle):
					partial = item
	return partial

static func get_loaded_governorate_count() -> int:
	return _gov_cache.size()
