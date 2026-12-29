extends Node
## يحمّل كل ملفات GDScript ويفشل إن وُجد خطأ ترجمة.
## من المحرر: افتح tools/check.tscn واضغط F6.

var _failed: Array[String] = []
var _count: int = 0

func _ready() -> void:
	_scan("res://scripts")
	_scan("res://tools")
	_scan("res://data/places")
	_check_place_catalog()
	_check_sector_coordinates()
	if _failed.is_empty():
		print("CHECK OK: %d scripts" % _count)
		get_tree().quit(0)
	else:
		for path in _failed:
			printerr("CHECK FAILED: " + path)
		get_tree().quit(1)

func _scan(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_scan(folder + "/" + sub)
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".gd"):
			continue
		_count += 1
		var path: String = folder + "/" + file
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			_failed.append(path)

func _check_place_catalog() -> void:
	var catalog_script = load("res://scripts/world/place_catalog.gd")
	if catalog_script == null:
		_failed.append("res://scripts/world/place_catalog.gd (تعذر التحميل)")
		return
	var places: Array = catalog_script.get_all_provinces()
	if places.size() != 22:
		_failed.append("PlaceCatalog: المتوقع 22 محافظة، الموجود %d" % places.size())
		return
	var seen := {}
	for place in places:
		var place_id := str(place.get("id", ""))
		if place_id.is_empty() or seen.has(place_id) or str(place.get("name", "")).is_empty():
			_failed.append("PlaceCatalog: معرّف مكرر أو اسم فارغ: " + place_id)
		seen[place_id] = true

func _check_sector_coordinates() -> void:
	var sector_script = load("res://scripts/world/streaming/world_sector_coordinates.gd")
	if sector_script == null:
		_failed.append("res://scripts/world/streaming/world_sector_coordinates.gd (تعذر التحميل)")
		return
	var encoded: Dictionary = sector_script.encode(Vector2i(0, 0), Vector3(2300.0, 5.0, -2300.0))
	var decoded: Dictionary = sector_script.decode(encoded)
	if decoded.is_empty() or decoded["sector"] != Vector2i(1, -1):
		_failed.append("WorldSectorCoordinates: فشل اختبار عبور حدود القطاع")
		return
	var relative: Vector3 = sector_script.relative_position(Vector2i.ZERO, Vector3.ZERO, decoded["sector"], decoded["local"])
	if relative.distance_to(Vector3(2300.0, 5.0, -2300.0)) > 0.01:
		_failed.append("WorldSectorCoordinates: فشل استعادة الموضع العام")
