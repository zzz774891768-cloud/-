class_name YemenGeoFeaturesCatalog
extends RefCounted
## فهرس المعالم البحرية والساحلية والجزر والبراكين والعقبات والأودية والقمم الجبلية في اليمن.
## يقرأ ملفات JSON النظيفة تحت res://data/geo/ مرة واحدة ويوفر بحثاً واستعلاماً مكانياً عبر YemenGeoProjection.

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")

const MARINE_PATH := "res://data/geo/yemen_marine.json"
const COASTLINES_PATH := "res://data/geo/yemen_coastlines.json"
const TERRAIN_PATH := "res://data/geo/yemen_terrain_features.json"

const LAT_MIN := 11.5
const LAT_MAX := 19.5
const LON_MIN := 41.5
const LON_MAX := 55.0

static var _loaded := false
static var _marine: Array[Dictionary] = []
static var _coastlines: Array[Dictionary] = []
static var _volcanoes: Array[Dictionary] = []
static var _passes: Array[Dictionary] = []
static var _wadis: Array[Dictionary] = []
static var _peaks: Array[Dictionary] = []
static var _dams: Array[Dictionary] = []

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_marine = _load_point_list(MARINE_PATH, "features", "marine")
	_coastlines = _load_polyline_list(COASTLINES_PATH, "coastlines")
	_load_terrain()

static func _valid_lat_lon(lat: float, lon: float) -> bool:
	return is_finite(lat) and is_finite(lon) and lat >= LAT_MIN and lat <= LAT_MAX and lon >= LON_MIN and lon <= LON_MAX

static func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("YemenGeoFeaturesCatalog: الملف غير موجود: " + path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("YemenGeoFeaturesCatalog: تعذر فتح الملف: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", 0)) != 1:
		push_warning("YemenGeoFeaturesCatalog: صيغة غير صالحة في: " + path)
		return {}
	return parsed

static func _load_point_list(path: String, array_key: String, default_kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var data := _load_json_dict(path)
	if data.is_empty():
		return result
	var raw: Variant = data.get(array_key, [])
	if not raw is Array:
		return result
	var seen: Dictionary = {}
	for entry in raw:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var id := str(item.get("id", ""))
		var lat := float(item.get("lat", 999.0))
		var lon := float(item.get("lon", 999.0))
		if id.is_empty() or seen.has(id) or not _valid_lat_lon(lat, lon):
			continue
		seen[id] = true
		var copy: Dictionary = item.duplicate()
		if not copy.has("kind"):
			copy["kind"] = default_kind
		var xy := PROJECTION.lat_lon_to_xy(lat, lon)
		copy["x"] = xy.x
		copy["y"] = xy.y
		result.append(copy)
	return result

static func _load_polyline_list(path: String, array_key: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var data := _load_json_dict(path)
	if data.is_empty():
		return result
	var raw: Variant = data.get(array_key, [])
	if not raw is Array:
		return result
	var seen: Dictionary = {}
	for entry in raw:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var id := str(item.get("id", ""))
		var pts_raw: Variant = item.get("pts", [])
		if id.is_empty() or seen.has(id) or not pts_raw is Array or pts_raw.size() < 2:
			continue
		var min_x := 1e18
		var max_x := -1e18
		var min_y := 1e18
		var max_y := -1e18
		var xy_pts := PackedVector2Array()
		var valid := true
		for p in pts_raw:
			if not p is Array or p.size() != 2:
				valid = false
				break
			var plat := float(p[0])
			var plon := float(p[1])
			if not _valid_lat_lon(plat, plon):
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
		seen[id] = true
		result.append({
			"id": id,
			"name_ar": str(item.get("name_ar", "")),
			"kind": str(item.get("kind", "coastline")),
			"length_km": float(item.get("length_km", 0.0)),
			"gov_id": str(item.get("gov_id", "")),
			"xy_pts": xy_pts,
			"min_x": min_x,
			"max_x": max_x,
			"min_y": min_y,
			"max_y": max_y,
		})
	return result

static func _load_terrain() -> void:
	var data := _load_json_dict(TERRAIN_PATH)
	if data.is_empty():
		return
	_volcanoes = _sanitize_points_from_array(data.get("volcanoes", []), "volcano")
	_passes = _sanitize_points_from_array(data.get("mountain_passes", []), "mountain_pass")
	_peaks = _sanitize_points_from_array(data.get("peaks", []), "peak")
	_dams = _sanitize_points_from_array(data.get("dams", []), "dam")
	_wadis = _sanitize_polylines_from_array(data.get("wadis", []), "wadi")

static func _sanitize_points_from_array(raw: Variant, kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not raw is Array:
		return result
	var seen: Dictionary = {}
	for entry in raw:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var id := str(item.get("id", ""))
		var lat := float(item.get("lat", 999.0))
		var lon := float(item.get("lon", 999.0))
		if id.is_empty() or seen.has(id) or not _valid_lat_lon(lat, lon):
			continue
		seen[id] = true
		var copy: Dictionary = item.duplicate()
		copy["kind"] = kind
		var xy := PROJECTION.lat_lon_to_xy(lat, lon)
		copy["x"] = xy.x
		copy["y"] = xy.y
		result.append(copy)
	return result

static func _sanitize_polylines_from_array(raw: Variant, default_kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not raw is Array:
		return result
	var seen: Dictionary = {}
	for entry in raw:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var id := str(item.get("id", ""))
		var pts_raw: Variant = item.get("pts", [])
		if id.is_empty() or seen.has(id) or not pts_raw is Array or pts_raw.size() < 2:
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
			if not _valid_lat_lon(plat, plon):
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
		seen[id] = true
		var mid := xy_pts[xy_pts.size() / 2]
		result.append({
			"id": id,
			"name_ar": str(item.get("name_ar", "")),
			"kind": str(item.get("kind", default_kind)),
			"lat": float(item.get("lat", 0.0)),
			"lon": float(item.get("lon", 0.0)),
			"x": mid.x,
			"y": mid.y,
			"length_km": float(item.get("length_km", 0.0)),
			"gov_id": str(item.get("gov_id", "")),
			"xy_pts": xy_pts,
			"min_x": min_x,
			"max_x": max_x,
			"min_y": min_y,
			"max_y": max_y,
		})
	return result

static func get_marine() -> Array[Dictionary]:
	_ensure_loaded()
	return _marine

static func get_coastlines() -> Array[Dictionary]:
	_ensure_loaded()
	return _coastlines

static func get_volcanoes() -> Array[Dictionary]:
	_ensure_loaded()
	return _volcanoes

static func get_mountain_passes() -> Array[Dictionary]:
	_ensure_loaded()
	return _passes

static func get_wadis() -> Array[Dictionary]:
	_ensure_loaded()
	return _wadis

static func get_peaks() -> Array[Dictionary]:
	_ensure_loaded()
	return _peaks

static func get_dams() -> Array[Dictionary]:
	_ensure_loaded()
	return _dams

static func get_counts() -> Dictionary:
	_ensure_loaded()
	return {
		"marine": _marine.size(),
		"coastlines": _coastlines.size(),
		"volcanoes": _volcanoes.size(),
		"mountain_passes": _passes.size(),
		"wadis": _wadis.size(),
		"peaks": _peaks.size(),
		"dams": _dams.size(),
	}

static func _aabb_intersects(item: Dictionary, cx: float, cy: float, r: float) -> bool:
	return float(item.get("max_x", 0.0)) >= cx - r and float(item.get("min_x", 0.0)) <= cx + r and float(item.get("max_y", 0.0)) >= cy - r and float(item.get("min_y", 0.0)) <= cy + r

static func get_features_near(world_xy: Vector2, radius_m: float, include_peaks: bool = false) -> Dictionary:
	_ensure_loaded()
	var r2 := radius_m * radius_m
	var marine_near: Array[Dictionary] = []
	var coastlines_near: Array[Dictionary] = []
	var volcanoes_near: Array[Dictionary] = []
	var passes_near: Array[Dictionary] = []
	var wadis_near: Array[Dictionary] = []
	var peaks_near: Array[Dictionary] = []
	var dams_near: Array[Dictionary] = []
	for m in _marine:
		if Vector2(float(m["x"]) - world_xy.x, float(m["y"]) - world_xy.y).length_squared() <= r2:
			marine_near.append(m)
	for c in _coastlines:
		if _aabb_intersects(c, world_xy.x, world_xy.y, radius_m):
			coastlines_near.append(c)
	for v in _volcanoes:
		if Vector2(float(v["x"]) - world_xy.x, float(v["y"]) - world_xy.y).length_squared() <= r2:
			volcanoes_near.append(v)
	for p in _passes:
		if Vector2(float(p["x"]) - world_xy.x, float(p["y"]) - world_xy.y).length_squared() <= r2:
			passes_near.append(p)
	for w in _wadis:
		if _aabb_intersects(w, world_xy.x, world_xy.y, radius_m):
			wadis_near.append(w)
	if include_peaks:
		for pk in _peaks:
			if Vector2(float(pk["x"]) - world_xy.x, float(pk["y"]) - world_xy.y).length_squared() <= r2:
				peaks_near.append(pk)
	for dam in _dams:
		if Vector2(float(dam["x"]) - world_xy.x, float(dam["y"]) - world_xy.y).length_squared() <= r2:
			dams_near.append(dam)
	return {
		"marine": marine_near,
		"coastlines": coastlines_near,
		"volcanoes": volcanoes_near,
		"mountain_passes": passes_near,
		"wadis": wadis_near,
		"peaks": peaks_near,
		"dams": dams_near,
	}

static func find_by_name(query: String) -> Dictionary:
	_ensure_loaded()
	var needle := query.strip_edges().to_lower()
	if needle.is_empty():
		return {}
	var groups: Array = [_marine, _volcanoes, _passes, _wadis, _peaks, _dams]
	var partial: Dictionary = {}
	for group in groups:
		for item in group:
			var nm := str(item.get("name_ar", "")).strip_edges().to_lower()
			if nm == needle:
				return item
			if partial.is_empty() and nm.contains(needle):
				partial = item
	return partial

static func get_all_explorable(include_peaks: bool = false) -> Array[Dictionary]:
	_ensure_loaded()
	var out: Array[Dictionary] = []
	out.append_array(_marine)
	out.append_array(_volcanoes)
	out.append_array(_passes)
	out.append_array(_wadis)
	out.append_array(_dams)
	if include_peaks:
		out.append_array(_peaks)
	return out
