class_name YemenDistrictCatalog
extends RefCounted
## تحميل بيانات مراكز المديريات اليمنية من ملف مستقل مرخّص CC-BY-4.0.

const DATA_PATH := "res://data/geo/yemen_districts.json"
const GOVERNORATES_PATH := "res://data/geo/yemen_governorates.json"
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

static func find_by_name(query: String) -> Dictionary:
	var needle := query.strip_edges()
	if needle.is_empty():
		return {}
	for item in get_all():
		if str(item.get("name_ar", "")).contains(needle):
			return item
	return {}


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
	const NAMES := {
		"YE11": "إب", "YE12": "أبين", "YE13": "أمانة العاصمة",
		"YE14": "البيضاء", "YE15": "تعز", "YE16": "الجوف",
		"YE17": "حجة", "YE18": "الحديدة", "YE19": "حضرموت",
		"YE20": "ذمار", "YE21": "شبوة", "YE22": "صعدة",
		"YE23": "صنعاء", "YE24": "عدن", "YE25": "لحج",
		"YE26": "مأرب", "YE27": "المحويت", "YE28": "المهرة",
		"YE29": "عمران", "YE30": "الضالع", "YE31": "ريمة",
		"YE32": "سقطرى"
	}
	return str(NAMES.get(code, "محافظة غير محددة"))
