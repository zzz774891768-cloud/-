class_name YemenPoisCatalog
extends RefCounted
## فهرس المعالم والخدمات الحيوية في اليمن (8,841 موقعاً مسجلاً):
## محطات الوقود، المساجد، المستشفيات والعيادات، المدارس والجامعات، الأسواق الشعبية، المواقع التاريخية، المطاعم والمقاهي.

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")

const POI_FILES := {
	"fuel": "res://data/geo/pois/fuel.json",
	"mosques": "res://data/geo/pois/mosques.json",
	"health": "res://data/geo/pois/health.json",
	"schools": "res://data/geo/pois/schools.json",
	"markets": "res://data/geo/pois/markets.json",
	"historic": "res://data/geo/pois/historic.json",
	"food": "res://data/geo/pois/food.json",
}

const LAT_MIN := 11.5
const LAT_MAX := 19.5
const LON_MIN := 41.5
const LON_MAX := 55.0

static var _loaded_cats: Dictionary = {} # category -> Array[Dictionary]

static func get_category(cat: String) -> Array[Dictionary]:
	if not POI_FILES.has(cat):
		return []
	if _loaded_cats.has(cat):
		return _loaded_cats[cat]
	var path: String = str(POI_FILES[cat])
	var result: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		_loaded_cats[cat] = result
		return result
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_loaded_cats[cat] = result
		return result
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", 0)) != 1:
		_loaded_cats[cat] = result
		return result
	var raw: Variant = parsed.get("items", [])
	if not raw is Array:
		_loaded_cats[cat] = result
		return result
	var seen: Dictionary = {}
	for entry in raw:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var id := str(item.get("id", ""))
		var lat := float(item.get("lat", 999.0))
		var lon := float(item.get("lon", 999.0))
		if id.is_empty() or seen.has(id) or not is_finite(lat) or not is_finite(lon):
			continue
		if lat < LAT_MIN or lat > LAT_MAX or lon < LON_MIN or lon > LON_MAX:
			continue
		seen[id] = true
		var copy: Dictionary = item.duplicate()
		copy["cat"] = cat
		var xy := PROJECTION.lat_lon_to_xy(lat, lon)
		copy["x"] = xy.x
		copy["y"] = xy.y
		result.append(copy)
	_loaded_cats[cat] = result
	return result

static func get_counts() -> Dictionary:
	var counts: Dictionary = {}
	for cat_var in POI_FILES.keys():
		var cat := str(cat_var)
		counts[cat] = get_category(cat).size()
	return counts

static func get_pois_near(world_xy: Vector2, radius_m: float, categories: Array = [], max_results: int = 24) -> Array[Dictionary]:
	var cats: Array = categories if not categories.is_empty() else POI_FILES.keys()
	var r2 := radius_m * radius_m
	var found: Array[Dictionary] = []
	for cat_var in cats:
		var cat := str(cat_var)
		for item in get_category(cat):
			var d2 := Vector2(float(item["x"]) - world_xy.x, float(item["y"]) - world_xy.y).length_squared()
			if d2 <= r2:
				var copy: Dictionary = item.duplicate()
				copy["dist_m"] = sqrt(d2)
				found.append(copy)
	found.sort_custom(func(a, b): return float(a.get("dist_m", 0.0)) < float(b.get("dist_m", 0.0)))
	if found.size() > max_results:
		found.resize(max_results)
	return found

static func find_by_name(query: String) -> Dictionary:
	var needle := query.strip_edges().to_lower()
	if needle.is_empty():
		return {}
	var partial: Dictionary = {}
	for cat_var in POI_FILES.keys():
		var cat := str(cat_var)
		for item in get_category(cat):
			var nm := str(item.get("name_ar", "")).strip_edges().to_lower()
			if nm == needle:
				return item
			if partial.is_empty() and nm.contains(needle):
				partial = item
	return partial
