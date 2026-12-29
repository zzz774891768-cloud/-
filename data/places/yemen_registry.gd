extends RefCounted
## واجهة توافق للمستودعات القديمة التي كانت تحاول قراءة YemenRegistry.DATA.
## النسخة الحالية تعتمد get_data() في كل ملف محافظة؛ لا تعرّف DATA مكررة أو قديمة.

const PLACE_DIRECTORY := "res://data/places"
static var _cache: Array[Dictionary] = []
static var _loaded := false

static func get_all() -> Array[Dictionary]:
	if _loaded:
		return _cache
	_loaded = true
	var files := DirAccess.get_files_at(PLACE_DIRECTORY)
	files.sort()
	for file_name in files:
		if not file_name.ends_with(".gd") or file_name == "yemen_registry.gd":
			continue
		var script_path := PLACE_DIRECTORY + "/" + file_name
		var provider_script := load(script_path) as Script
		if provider_script == null:
			push_warning("تعذر تحميل ملف المحافظة: " + script_path)
			continue
		var provider: Object = provider_script.new()
		if not provider.has_method("get_data"):
			continue
		var value: Variant = provider.call("get_data")
		if value is Dictionary and not str(value.get("id", "")).is_empty():
			_cache.append(value)
	return _cache

static func get_data() -> Dictionary:
	return {"schema_version": 1, "provinces": get_all()}

static func get_by_id(province_id: String) -> Dictionary:
	for province in get_all():
		if str(province.get("id", "")) == province_id:
			return province.duplicate(true)
	return {}
