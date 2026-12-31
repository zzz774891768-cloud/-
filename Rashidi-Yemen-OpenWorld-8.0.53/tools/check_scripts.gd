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
	_check_place_registry()
	_check_sector_coordinates()
	_check_district_catalog()
	_check_osm_settlement_index()
	_check_geo_features_catalog()
	_check_settlements_and_roads_catalog()
	_check_pois_and_interiors()
	_check_yemeni_characters_and_traffic()
	_check_buildings_and_bridge()
	if _failed.is_empty():
		print("CHECK OK: %d scripts | 22 governorates | 335 districts" % _count)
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


func _check_place_registry() -> void:
	var registry_script = load("res://data/places/yemen_registry.gd")
	if registry_script == null:
		_failed.append("YemenRegistry: تعذر تحميل واجهة التوافق")
		return
	var provinces: Array = registry_script.get_all()
	if provinces.size() != 22:
		_failed.append("YemenRegistry: expected get_data() for 22 places, got %d" % provinces.size())
		return
	var ids: Dictionary = {}
	for province in provinces:
		var province_id := str(province.get("id", ""))
		if province_id.is_empty() or ids.has(province_id):
			_failed.append("YemenRegistry: empty or duplicate place id: " + province_id)
			return
		ids[province_id] = true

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


func _check_district_catalog() -> void:
	var catalog_script = load("res://scripts/world/district_catalog.gd")
	if catalog_script == null:
		_failed.append("DistrictCatalog: تعذر تحميل الفهرس")
		return
	var districts: Array = catalog_script.get_all()
	if districts.size() != 335:
		_failed.append("DistrictCatalog: المتوقع 335 مديرية، الموجود %d" % districts.size())
		return
	var seen: Dictionary = {}
	for district in districts:
		var district_id := str(district.get("id", ""))
		var lat := float(district.get("lat", 999.0))
		var lon := float(district.get("lon", 999.0))
		if district_id.is_empty() or seen.has(district_id):
			_failed.append("DistrictCatalog: معرّف فارغ أو مكرر: " + district_id)
			return
		if lat < 11.0 or lat > 19.5 or lon < 41.0 or lon > 56.0:
			_failed.append("DistrictCatalog: إحداثية خارج النطاق: " + district_id)
			return
		seen[district_id] = true
	var governorates: Array = catalog_script.get_governorates()
	if governorates.size() != 22:
		_failed.append("DistrictCatalog: المتوقع 22 مركز محافظة، الموجود %d" % governorates.size())
		return
	var governorate_ids: Dictionary = {}
	var actual_counts: Dictionary = {}
	for governorate in governorates:
		var governorate_id := str(governorate.get("id", ""))
		var gov_lat := float(governorate.get("lat", 999.0))
		var gov_lon := float(governorate.get("lon", 999.0))
		if governorate_id.is_empty() or governorate_ids.has(governorate_id) or str(governorate.get("name_ar", "")).is_empty():
			_failed.append("DistrictCatalog: معرّف أو اسم محافظة فارغ/مكرر: " + governorate_id)
			return
		if gov_lat < 11.0 or gov_lat > 19.5 or gov_lon < 41.0 or gov_lon > 56.0:
			_failed.append("DistrictCatalog: إحداثية مركز محافظة خارج نطاق اليمن: " + governorate_id)
			return
		governorate_ids[governorate_id] = true
		actual_counts[governorate_id] = 0
	for district in districts:
		var owner_id := str(district.get("governorate_id", ""))
		if not governorate_ids.has(owner_id):
			_failed.append("DistrictCatalog: مديرية مرتبطة بمحافظة غير معروفة: " + str(district.get("id", "")))
			return
		actual_counts[owner_id] = int(actual_counts.get(owner_id, 0)) + 1
	for governorate in governorates:
		var gov_id := str(governorate.get("id", ""))
		var expected := int(governorate.get("district_count", -1))
		var actual := int(actual_counts.get(gov_id, 0))
		if expected != actual:
			_failed.append("DistrictCatalog: عدد مديريات %s لا يطابق المصدر (%d/%d)" % [str(governorate.get("name_ar", gov_id)), actual, expected])
			return


func _check_osm_settlement_index() -> void:
	var index_path := "res://data/world/place_index.json"
	if not FileAccess.file_exists(index_path):
		return # بيانات OSM لم تُستورد بعد؛ ليست مطلوبة لفحص ملفات المشروع الخام.
	var catalog_script = load("res://scripts/world/streaming/yemen_place_catalog.gd")
	if catalog_script == null:
		_failed.append("YemenPlaceCatalog: تعذر تحميل مفهرس المستوطنات")
		return
	var places: Array = catalog_script.get_all()
	var file := FileAccess.open(index_path, FileAccess.READ)
	if file == null:
		_failed.append("YemenPlaceCatalog: تعذر فتح place_index.json")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or places.size() != int(parsed.get("count", -1)):
		_failed.append("YemenPlaceCatalog: عدد المستوطنات لا يطابق فهرس OSM")


func _check_geo_features_catalog() -> void:
	var cat_script = load("res://scripts/world/streaming/yemen_geo_features_catalog.gd")
	if cat_script == null:
		_failed.append("YemenGeoFeaturesCatalog: تعذر تحميل فهرس البحار والتضاريس")
		return
	var counts: Dictionary = cat_script.get_counts()
	if int(counts.get("marine", 0)) < 150:
		_failed.append("YemenGeoFeaturesCatalog: عدد المعالم البحرية أقل من المتوقع: %d" % int(counts.get("marine", 0)))
	if int(counts.get("coastlines", 0)) < 800:
		_failed.append("YemenGeoFeaturesCatalog: عدد خطوط الساحل أقل من المتوقع: %d" % int(counts.get("coastlines", 0)))
	if int(counts.get("volcanoes", 0)) < 160:
		_failed.append("YemenGeoFeaturesCatalog: عدد البراكين أقل من المتوقع: %d" % int(counts.get("volcanoes", 0)))
	if int(counts.get("mountain_passes", 0)) < 90:
		_failed.append("YemenGeoFeaturesCatalog: عدد العقبات أقل من المتوقع: %d" % int(counts.get("mountain_passes", 0)))
	if int(counts.get("wadis", 0)) < 750:
		_failed.append("YemenGeoFeaturesCatalog: عدد الأودية أقل من المتوقع: %d" % int(counts.get("wadis", 0)))
	if int(counts.get("peaks", 0)) < 3000:
		_failed.append("YemenGeoFeaturesCatalog: عدد القمم أقل من المتوقع: %d" % int(counts.get("peaks", 0)))


func _check_settlements_and_roads_catalog() -> void:
	var s_cat = load("res://scripts/world/streaming/yemen_settlements_catalog.gd")
	if s_cat == null:
		_failed.append("YemenSettlementsCatalog: تعذر تحميل فهرس المدن والقرى")
		return
	var cities: Array = s_cat.get_cities_and_towns()
	if cities.size() < 250:
		_failed.append("YemenSettlementsCatalog: عدد المدن والبلدات أقل من المتوقع: %d" % cities.size())
	var r_layer = load("res://scripts/world/streaming/yemen_roads_layer.gd")
	if r_layer == null:
		_failed.append("YemenRoadsLayer: تعذر تحميل طبقة الطرق الإسفلتية")


func _check_pois_and_interiors() -> void:
	var p_cat = load("res://scripts/world/streaming/yemen_pois_catalog.gd")
	if p_cat == null:
		_failed.append("YemenPoisCatalog: تعذر تحميل فهرس المعالم والخدمات")
		return
	var counts: Dictionary = p_cat.get_counts()
	if int(counts.get("fuel", 0)) < 1000 or int(counts.get("health", 0)) < 3000 or int(counts.get("mosques", 0)) < 2000:
		_failed.append("YemenPoisCatalog: أعداد المعالم أقل من المتوقع: " + str(counts))
	for sp in [
		"res://scripts/world/window_controller.gd",
		"res://scripts/world/streaming/yemen_enterable_poi_builder.gd",
		"res://scripts/world/streaming/yemen_pois_layer.gd",
	]:
		if load(sp) == null:
			_failed.append("تعذر تحميل سكربت المباني التفاعلية: " + sp)


func _check_yemeni_characters_and_traffic() -> void:
	for glb in [
		"res://assets/models/people/yemeni_man_young.glb",
		"res://assets/models/people/yemeni_man_elder.glb",
		"res://assets/models/people/yemeni_vendor.glb",
		"res://assets/models/people/yemeni_police.glb",
		"res://assets/models/people/yemeni_woman_abaya.glb",
	]:
		if not FileAccess.file_exists(glb):
			_failed.append("ملف شخصية يمنية مفقود: " + glb)
	if load("res://scripts/world/streaming/yemen_traffic_layer.gd") == null:
		_failed.append("YemenTrafficLayer: تعذر تحميل طبقة حركة المرور")


func _check_buildings_and_bridge() -> void:
	if not FileAccess.file_exists("res://data/geo/buildings/index.json"):
		_failed.append("ملف فهرس البيوت السكنية مفقود: res://data/geo/buildings/index.json")
	for sp in [
		"res://scripts/world/streaming/yemen_buildings_layer.gd",
		"res://scripts/world/streaming/yemen_game_world_bridge.gd",
	]:
		if load(sp) == null:
			_failed.append("تعذر تحميل سكربت عالم اليمن الرئيسي: " + sp)
