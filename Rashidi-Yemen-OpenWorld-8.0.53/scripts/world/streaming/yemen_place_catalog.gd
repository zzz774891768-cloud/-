class_name YemenPlaceCatalog
extends RefCounted
## فهرس المستوطنات المسماة من OpenStreetMap؛ لا يخترع أسماء قرى غير مرسومة في المصدر.

const DATA_PATH := "res://data/world/place_index.json"
static var _loaded := false
static var _places: Array[Dictionary] = []

static func get_all() -> Array[Dictionary]:
	if _loaded:
		return _places
	_loaded = true
	if not FileAccess.file_exists(DATA_PATH):
		return _places
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		return _places
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", 0)) != 1:
		push_warning("فهرس الأماكن المستورد غير صالح؛ تجاهلته.")
		return _places
	var entries: Variant = parsed.get("places", [])
	if not entries is Array:
		return _places
	var seen: Dictionary = {}
	for value in entries:
		if not value is Dictionary:
			continue
		var item: Dictionary = value
		var id := str(item.get("id", ""))
		var name := str(item.get("name", "")).strip_edges()
		var lat := float(item.get("lat", 999.0))
		var lon := float(item.get("lon", 999.0))
		if id.is_empty() or name.is_empty() or seen.has(id):
			continue
		if lat < 11.0 or lat > 19.0 or lon < 41.0 or lon > 56.0:
			continue
		seen[id] = true
		_places.append(item)
	return _places

static func find_by_name(query: String) -> Dictionary:
	var needle := query.strip_edges().to_lower()
	if needle.is_empty():
		return {}
	var contains_match: Dictionary = {}
	for item in get_all():
		var name := str(item.get("name", "")).strip_edges().to_lower()
		if name == needle:
			return item
		if contains_match.is_empty() and (name.begins_with(needle) or name.contains(needle)):
			contains_match = item
	return contains_match
