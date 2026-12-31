class_name YemenDistrictCatalog
extends RefCounted
## تحميل بيانات مراكز المديريات اليمنية من ملف مستقل مرخّص CC-BY-4.0.

const DATA_PATH := "res://data/geo/yemen_districts.json"
const GOVERNORATES_PATH := "res://data/geo/yemen_governorates.json"
const SEARCH_ALIASES := {
	"YE1809": ["الضحي", "الضحى", "مديرية الضحي", "مديرية الضحى", "ad dahi", "ad-dahi", "al dahi"],
	"YE1810": ["باجل", "مديرية باجل", "bajil"],
	"YE1823": ["الحالي", "مديرية الحالي"],
	"YE1821": ["الحوك", "مديرية الحوك"],
	"YE1822": ["الميناء", "مديرية الميناء"],
	"YE3103": ["الجبين", "الجبين ريمة", "al jabin", "al-jabin"],
	"YE3101": ["بلاد الطعام", "bilad at taam"],
	"YE3102": ["السلفية", "as salafiyah"],
	"YE3104": ["مزهر", "mazhar"],
	"YE3105": ["كسمة", "كسمه", "kusmah"],
	"YE3106": ["الجعفرية", "الجعفريه", "al jafariyah"]
}
const GOVERNORATE_NAMES := {
	"YE11": "إب", "YE12": "أبين", "YE13": "أمانة العاصمة",
	"YE14": "البيضاء", "YE15": "تعز", "YE16": "الجوف",
	"YE17": "حجة", "YE18": "الحديدة", "YE19": "حضرموت",
	"YE20": "ذمار", "YE21": "شبوة", "YE22": "صعدة",
	"YE23": "صنعاء", "YE24": "عدن", "YE25": "لحج",
	"YE26": "مأرب", "YE27": "المحويت", "YE28": "المهرة",
	"YE29": "عمران", "YE30": "الضالع", "YE31": "ريمة",
	"YE32": "سقطرى"
}
static var _cached: Array[Dictionary] = []
static var _loaded := false
static var _governorates: Array[Dictionary] = []
static var _governorates_loaded := false

static func get_all() -> Array[Dictionary]:
	if _loaded:
		return _cached
	_loaded = true
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("تعذر فتح بيانات المديريات: " + DATA_PATH)
		return _cached
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("صيغة ملف المديريات غير صحيحة.")
		return _cached
	var entries: Variant = parsed.get("districts", [])
	if not entries is Array:
		return _cached
	var seen: Dictionary = {}
	for value in entries:
		if not value is Dictionary:
			continue
		var item: Dictionary = value
		var id := str(item.get("id", ""))
		var lat := float(item.get("lat", 999.0))
		var lon := float(item.get("lon", 999.0))
		if id.is_empty() or seen.has(id) or absf(lat) > 90.0 or absf(lon) > 180.0:
			continue
		if str(item.get("name_ar", "")).is_empty():
			continue
		seen[id] = true
		_cached.append(item)
	if _cached.size() != int(parsed.get("count", _cached.size())):
		push_warning("عدد المديريات المحمّلة يختلف عن العدد المسجل في الملف.")
	return _cached

static func _normalize_name(value: String) -> String:
	var normalized := value.strip_edges().to_lower()
	for pair in [["أ", "ا"], ["إ", "ا"], ["آ", "ا"], ["ى", "ي"], ["ة", "ه"], ["ـ", ""]]:
		normalized = normalized.replace(str(pair[0]), str(pair[1]))
	while normalized.contains("  "):
		normalized = normalized.replace("  ", " ")
	return normalized

static func find_by_name(query: String) -> Dictionary:
	var needle := _normalize_name(query)
	if needle.is_empty():
		return {}

	for item in get_all():
		var district_id := str(item.get("id", ""))
		var names := [str(item.get("name_ar", "")), str(item.get("name_en", ""))]
		for alias in SEARCH_ALIASES.get(district_id, []):
			names.append(str(alias))
		for candidate in names:
			var normalized_candidate := _normalize_name(candidate)
			if normalized_candidate == needle or (needle.length() >= 4 and normalized_candidate.contains(needle)):
				return item
	return {}

static func find_nearest_to_coordinates(latitude: float, longitude: float) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := 1.0e30
	var lat_scale := cos(deg_to_rad(latitude))
	for item in get_all():
		var district_lat := float(item.get("lat", 0.0))
		var district_lon := float(item.get("lon", 0.0))
		var dx := (district_lon - longitude) * lat_scale
		var dy := district_lat - latitude
		var distance := dx * dx + dy * dy
		if distance < best_distance:
			best_distance = distance
			best = item
	return best.duplicate(true)


static func get_governorates() -> Array[Dictionary]:
	if _governorates_loaded:
		return _governorates
	_governorates_loaded = true
	var file := FileAccess.open(GOVERNORATES_PATH, FileAccess.READ)
	if file == null:
		push_error("تعذر فتح بيانات المحافظات: " + GOVERNORATES_PATH)
		return _governorates
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return _governorates
	var entries: Variant = parsed.get("governorates", [])
	if not entries is Array:
		return _governorates
	for value in entries:
		if not value is Dictionary:
			continue
		var item: Dictionary = value
		var lat := float(item.get("lat", 999.0))
		var lon := float(item.get("lon", 999.0))
		if str(item.get("id", "")).is_empty() or absf(lat) > 90.0 or absf(lon) > 180.0:
			continue
		_governorates.append(item)
	if _governorates.size() != int(parsed.get("count", _governorates.size())):
		push_warning("عدد المحافظات المحمّلة يختلف عن العدد المسجل.")
	return _governorates

static func find_governorate_by_name(query: String) -> Dictionary:
	var needle := query.strip_edges()
	if needle.is_empty():
		return {}
	for item in get_governorates():
		if str(item.get("name_ar", "")).contains(needle):
			return item
	return {}

static func find_by_id(district_id: String) -> Dictionary:
	for item in get_all():
		if str(item.get("id", "")) == district_id:
			return item
	return {}

static func map_position(item: Dictionary) -> Vector2:
	# إسقاط محلي تقريبي مناسب لعرض اليمن، وليس إسقاطًا مساحيًا للمسح الهندسي.
	var lat := float(item.get("lat", 15.3))
	var lon := float(item.get("lon", 48.1))
	return Vector2((lon - 48.1) * 107.0, (15.3 - lat) * 111.0)

static func governorate_name(code: String) -> String:
	return str(GOVERNORATE_NAMES.get(code, "محافظة غير محددة"))
