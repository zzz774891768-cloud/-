class_name MapScreen
extends CanvasLayer
## خريطة القطاع المحلي داخل اللعبة (4.4×4.4 كم) مع فهرس مرجعي للمحافظات:
## اضغط على الرادار لفتحها، المس لتحديد وجهة، اسحب للتحريك، قرّب بإصبعين، واطّلع على عادات كل مدينة وقرية.

const WORLD := 2200.0
const TAP_SLOP := 16.0
const ProvinceCatalog := preload("res://scripts/world/place_catalog.gd")
const DistrictCatalog := preload("res://scripts/world/district_catalog.gd")
const GeoFeaturesCatalog := preload("res://scripts/world/streaming/yemen_geo_features_catalog.gd")
const SettlementsCatalog := preload("res://scripts/world/streaming/yemen_settlements_catalog.gd")
const PoisCatalog := preload("res://scripts/world/streaming/yemen_pois_catalog.gd")
const MAJOR_ROADS_PATH := "res://data/geo/yemen_roads_major.json"
const ROAD_INDEX_PATH := "res://data/geo/yemen_roads_index.json"
const ROAD_TILE_INDEX_PATH := "res://data/geo/yemen_roads_map_index.json"
const ROAD_TILE_DIR := "res://data/geo/roads_map/"
const LAND_OUTLINE_PATH := "res://data/geo/yemen_land_outline.json"
const HYDROGRAPHY_PATH := "res://data/geo/yemen_hydrography.json"
const ROAD_DETAIL_ZOOM_FACTOR := 2.6
const ROAD_CURVE_ZOOM_FACTOR := 6.0
const SETTLEMENT_ZOOM_FACTOR := 3.8

var player: PlayerController
var has_waypoint := false
var waypoint := Vector3.ZERO

var _root: Control
var _canvas: Control
var _open_button: Button
var _beacon: MeshInstance3D
var _info_panel: PanelContainer
var _info_title: Label
var _info_body: Label
var _center := Vector2.ZERO
var _zoom := 1.0
var _touches: Dictionary = {}
var _press_pos := Vector2.ZERO
var _moved := false
var _paused_by_me := false
var _national_atlas_mode := true
var _selected_district: Dictionary = {}
var _selected_governorate: Dictionary = {}
var _district_search: LineEdit
var _atlas_toggle_button: Button
var _major_roads_loaded := false
var _major_roads_2d: Array = []
var _coastlines_2d: Array = []
var _land_polygons_2d: Array = []
var _wadis_2d: Array = []
var _hydro_waterways_2d: Array = []
var _hydro_water_areas_2d: Array = []
var _hydro_dams: Array = []
var _road_index: Array = []
var _road_index_loaded := false
var _road_cache: Dictionary = {}
var _road_cache_order: Array[String] = []
var _road_tile_index: Array = []
var _road_tile_index_loaded := false
var _road_tile_cache: Dictionary = {}
var _road_tile_cache_order: Array[String] = []
var _atlas_layers_loaded := false
var _show_roads := true
var _show_curves := true
var _show_villages := true
var _show_water := true
var _show_terrain := true
var _selected_extra_place: Dictionary = {}
var _go_here_button: Button
var _go_lat: float = 15.3694
var _go_lon: float = 44.1910

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("map_screen")

	# زر شفاف فوق الرادار لفتح الخريطة الكاملة
	_open_button = Button.new()
	_open_button.position = Vector2(10, 10)
	_open_button.size = Vector2(106, 106)
	_open_button.flat = true
	_open_button.focus_mode = Control.FOCUS_NONE
	_open_button.pressed.connect(open)
	add_child(_open_button)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)

	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.draw.connect(_draw_map)
	_root.add_child(_canvas)

	# لوحة معلومات المدينة/القرية المختارة داخل الخريطة (أسفل اليسار)
	_info_panel = PanelContainer.new()
	_info_panel.anchor_left = 0.0
	_info_panel.anchor_top = 1.0
	_info_panel.anchor_bottom = 1.0
	_info_panel.offset_left = 14.0
	_info_panel.offset_right = 380.0
	_info_panel.offset_top = -148.0
	_info_panel.offset_bottom = -14.0
	_info_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.08, 0.10, 0.14, 0.94), UITheme.GOLD, 14, 2, 12, 10))
	_root.add_child(_info_panel)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 4)
	_info_panel.add_child(iv)
	_info_title = UITheme.make_label("خريطة اليمن الكاملة وسقطرى (الأرض والبحار والطرق والقرى والسدود)", 17, UITheme.GOLD)
	iv.add_child(_info_title)
	_info_body = UITheme.make_label("ابحث عن أي مدينة أو قرية أو جزيرة أو بركان أو سد أو معلم ثم اضغط «انتقل إلى هنا».", 14, UITheme.TEXT_MAIN)
	_info_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(_info_body)
	_go_here_button = _button(iv, "انتقل إلى هنا (داخل المعركة)", Color(0.16, 0.56, 0.34), _on_go_here_pressed)
	_go_here_button.visible = false

	# قائمة جانبية قابلة للتمرير باللمس لجميع المدن والقرى وأدوات الخريطة
	var side_panel := PanelContainer.new()
	side_panel.anchor_left = 1.0
	side_panel.anchor_right = 1.0
	side_panel.anchor_top = 0.0
	side_panel.anchor_bottom = 1.0
	side_panel.offset_left = -256.0
	side_panel.offset_right = -10.0
	side_panel.offset_top = 10.0
	side_panel.offset_bottom = -10.0
	side_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.07, 0.09, 0.13, 0.92), Color(1, 1, 1, 0.18), 14, 1, 8, 8))
	_root.add_child(side_panel)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_panel.add_child(scroll)

	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	scroll.add_child(side)

	_button(side, "إغلاق الخريطة", UITheme.CRIMSON, close)
	_button(side, "تكبير +", UITheme.SLATE, func(): _set_zoom(_zoom * 1.45))
	_button(side, "تصغير −", UITheme.SLATE, func(): _set_zoom(_zoom / 1.45))
	_button(side, "موقعي", UITheme.SLATE, func():
		var bridge: Node = get_tree().get_first_node_in_group("yemen_world_bridge")
		var wxy := Vector2.ZERO
		if bridge != null and bridge.has_method("get_current_world_xy"):
			wxy = bridge.call("get_current_world_xy")
		var ll: Vector2 = YemenGeoProjection.xy_to_lat_lon(wxy.x, wxy.y)
		_center = DistrictCatalog.map_position({"lat": ll.x, "lon": ll.y})
		_zoom = maxf(_fit_zoom() * 3.5, _fit_zoom())
		_canvas.queue_redraw())
	_button(side, "مسح الوجهة", UITheme.SLATE, clear_waypoint)
	_district_search = LineEdit.new()
	_district_search.placeholder_text = "ابحث عن محافظة أو مديرية أو قرية أو سد..."
	_district_search.custom_minimum_size = Vector2(214, 46)
	_district_search.text_submitted.connect(_search_district)
	side.add_child(_district_search)
	side.add_child(UITheme.make_label("طبقات الخريطة الوطنية", 14, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_add_layer_toggle(side, "شبكة الطرق", true, func(enabled: bool):
		_show_roads = enabled
		_canvas.queue_redraw()
	)
	_add_layer_toggle(side, "المنعطفات الحادة", true, func(enabled: bool):
		_show_curves = enabled
		_canvas.queue_redraw()
	)
	_add_layer_toggle(side, "البحار والأودية والسدود", true, func(enabled: bool):
		_show_water = enabled
		_canvas.queue_redraw()
	)
	_add_layer_toggle(side, "الجبال والبراكين", true, func(enabled: bool):
		_show_terrain = enabled
		_canvas.queue_redraw()
	)
	_add_layer_toggle(side, "المدن والقرى", true, func(enabled: bool):
		_show_villages = enabled
		_canvas.queue_redraw()
	)
	_button(side, "صنعاء (المركز)", UITheme.GOLD_DARK, func():
		_focus_place("صنعاء (العاصمة الوسطى)", "البلدة القديمة والأسواق والمباني السكنية والتجارية المفتوحة (الدور الأول والثاني).", Vector3.ZERO))

	side.add_child(UITheme.make_label("المدن اليمنية", 15, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	for yc in YemenWorld.CITIES:
		var cpos: Vector3 = yc["pos"]
		var cname := str(yc["name"])
		var cdesc := "%s — %s" % [str(yc.get("greeting", "")), str(yc.get("custom", ""))]
		_button(side, cname, UITheme.BLUE, func(): _focus_place(cname, cdesc, cpos))

	side.add_child(UITheme.make_label("قرى خط السفر", 15, Color(0.45, 0.90, 0.56), HORIZONTAL_ALIGNMENT_CENTER))
	for v in YemenWorld.VILLAGES:
		var vpos: Vector3 = v["pos"]
		var vname := str(v["name"])
		var vdesc := "%s — %s" % [str(v.get("region", "")), str(v.get("custom", ""))]
		_button(side, vname, Color(0.18, 0.42, 0.28), func(): _focus_place(vname, vdesc, vpos))

	side.add_child(UITheme.make_label("فهرس المحافظات اليمنية (مرجعي)", 15, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	side.add_child(UITheme.make_label("الأسماء والسمات لا تعني أن المحافظة محمّلة كمنطقة لعب بعد.", 12, UITheme.TEXT_MUTED))
	for province in ProvinceCatalog.get_all_provinces():
		_add_province_button(side, province)


func _toggle_national_atlas() -> void:
	_national_atlas_mode = not _national_atlas_mode
	_update_atlas_button()
	_selected_district.clear()
	_selected_governorate.clear()
	if _national_atlas_mode:
		_center = Vector2(25.0, 10.0)
		_zoom = _fit_zoom()
		_info_title.text = "أطلس اليمن الإداري — 335 مديرية"
		_info_body.text = "النقاط تمثل مراكز مديريات إدارية. ليست حدودًا رسمية ولا شبكة شوارع أو مواقع كل القرى. ابحث بالاسم أو المس نقطة."
	else:
		_center = _flat(player.global_position) if player != null else Vector2.ZERO
		_zoom = _fit_zoom() * 1.4
		_info_title.text = "خريطة القطاع المحلي — 4.4 × 4.4 كم"
		_info_body.text = "عادت الخريطة إلى القطاع القابل للعب الحالي. أطلس اليمن طبقة مرجعية منفصلة."
	_canvas.queue_redraw()

func _update_atlas_button() -> void:
	if _atlas_toggle_button != null:
		_atlas_toggle_button.text = "العودة لخريطة القطاع المحلي" if _national_atlas_mode else "فتح أطلس اليمن الإداري"

func _search_district(query: String) -> void:
	var district := DistrictCatalog.find_by_name(query)
	if not district.is_empty():
		_national_atlas_mode = true
		_update_atlas_button()
		_selected_district = district
		_selected_governorate.clear()
		_center = DistrictCatalog.map_position(district)
		_zoom = maxf(_fit_zoom() * 3.2, _fit_zoom())
		_show_district(district)
		return
	var governorate := DistrictCatalog.find_governorate_by_name(query)
	if not governorate.is_empty():
		_national_atlas_mode = true
		_update_atlas_button()
		_selected_governorate = governorate
		_selected_district.clear()
		_center = DistrictCatalog.map_position(governorate)
		_zoom = maxf(_fit_zoom() * 2.4, _fit_zoom())
		_show_governorate(governorate)
		return
	var city := SettlementsCatalog.find_by_name(query, true)
	if not city.is_empty():
		_focus_atlas_point(city, "مدينة / بلدة")
		return
	var feat := GeoFeaturesCatalog.find_by_name(query)
	if not feat.is_empty():
		_focus_atlas_point(feat, str(feat.get("kind", "معلم جغرافي")))
		return
	var poi := PoisCatalog.find_by_name(query)
	if not poi.is_empty():
		_focus_atlas_point(poi, str(poi.get("cat", "خدمة / معلم")))
		return
	_info_title.text = "لم يتم العثور على المكان"
	_info_body.text = "جرّب اسم المحافظة أو المديرية كما يظهر في البيانات الإدارية."
	_canvas.queue_redraw()

func _show_district(district: Dictionary) -> void:
	_go_lat = float(district.get("lat", 15.3694))
	_go_lon = float(district.get("lon", 44.1910))
	if _go_here_button != null:
		_go_here_button.visible = true
	_selected_governorate.clear()
	var gov := DistrictCatalog.governorate_name(str(district.get("governorate_id", "")))
	_info_title.text = str(district.get("name_ar", "مديرية")) + " — " + gov
	_info_body.text = "الإحداثية المرجعية: %.5f, %.5f\nالمعرّف الإداري: %s\nالمصدر: Open Admin Data\nهذه نقطة مركز المديرية فقط، وليست حدودها أو تمثيلًا لشوارعها." % [
		float(district.get("lat", 0.0)),
		float(district.get("lon", 0.0)),
		str(district.get("id", ""))
	]
	_canvas.queue_redraw()

func _show_governorate(governorate: Dictionary) -> void:
	_go_lat = float(governorate.get("lat", 15.3694))
	_go_lon = float(governorate.get("lon", 44.1910))
	if _go_here_button != null:
		_go_here_button.visible = true
	_selected_district.clear()
	_info_title.text = str(governorate.get("name_ar", "محافظة")) + " — مركز المحافظة"
	_info_body.text = "الإحداثية المرجعية: %.5f, %.5f\nعدد المديريات في المصدر: %d\nالمصدر: Open Admin Data\nالنقطة تمثل مركزًا إداريًا مرجعيًا وليست حدود المحافظة." % [
		float(governorate.get("lat", 0.0)),
		float(governorate.get("lon", 0.0)),
		int(governorate.get("district_count", 0))
	]
	_canvas.queue_redraw()

func _ensure_atlas_layers() -> void:
	if _atlas_layers_loaded:
		return
	_atlas_layers_loaded = true

	# Dissolved ADM2 polygons provide a true country/island silhouette;
	# generated by import_yemen_admin_boundaries.py during the GitHub build.
	if FileAccess.file_exists(LAND_OUTLINE_PATH):
		var land_file := FileAccess.open(LAND_OUTLINE_PATH, FileAccess.READ)
		if land_file != null:
			var land_data: Variant = JSON.parse_string(land_file.get_as_text())
			if land_data is Dictionary and land_data.get("polygons", []) is Array:
				for polygon in land_data.get("polygons", []):
					if not polygon is Dictionary or not polygon.get("points", []) is Array:
						continue
					var mapped := PackedVector2Array()
					for point in polygon.get("points", []):
						if point is Array and point.size() == 2:
							mapped.append(DistrictCatalog.map_position({"lat": float(point[0]), "lon": float(point[1])}))
					if mapped.size() >= 3:
						_land_polygons_2d.append(mapped)

	for c in GeoFeaturesCatalog.get_coastlines():
		var xy_pts: PackedVector2Array = c.get("xy_pts", PackedVector2Array())
		if xy_pts.size() < 2:
			continue
		var mapped := PackedVector2Array()
		for point in xy_pts:
			var ll := YemenGeoProjection.xy_to_lat_lon(point.x, point.y)
			mapped.append(DistrictCatalog.map_position({"lat": ll.x, "lon": ll.y}))
		_coastlines_2d.append({"points": mapped, "bounds": _map_points_bounds(mapped)})

	# Wadis and mapped rivers are shown on the national map, not just in 3D sectors.
	for waterway in GeoFeaturesCatalog.get_wadis():
		var points: PackedVector2Array = waterway.get("xy_pts", PackedVector2Array())
		if points.size() < 2:
			continue
		var mapped := PackedVector2Array()
		for point in points:
			var ll := YemenGeoProjection.xy_to_lat_lon(point.x, point.y)
			mapped.append(DistrictCatalog.map_position({"lat": ll.x, "lon": ll.y}))
		_wadis_2d.append({"name": str(waterway.get("name_ar", "")), "kind": str(waterway.get("kind", "wadi")), "points": mapped, "bounds": _map_points_bounds(mapped)})

	# Nationwide detailed hydrography is exported from the same PBF used for gameplay.
	if FileAccess.file_exists(HYDROGRAPHY_PATH):
		var hydro_file := FileAccess.open(HYDROGRAPHY_PATH, FileAccess.READ)
		if hydro_file != null:
			var hydro_data: Variant = JSON.parse_string(hydro_file.get_as_text())
			if hydro_data is Dictionary:
				for waterway in hydro_data.get("waterways", []):
					var line := _map_points_from_lat_lon(waterway.get("points", []))
					if line.size() >= 2:
						_hydro_waterways_2d.append({"name": str(waterway.get("name_ar", "")), "kind": str(waterway.get("kind", "river")), "points": line, "bounds": _map_points_bounds(line)})
				for area in hydro_data.get("water_areas", []):
					var polygon := _map_points_from_lat_lon(area.get("points", []))
					if polygon.size() >= 3:
						_hydro_water_areas_2d.append({"name": str(area.get("name_ar", "")), "kind": str(area.get("water_kind", "water")), "points": polygon, "bounds": _map_points_bounds(polygon)})
				for dam in hydro_data.get("dams", []):
					if dam is Dictionary:
						_hydro_dams.append(dam)

	if FileAccess.file_exists(MAJOR_ROADS_PATH):
		var f := FileAccess.open(MAJOR_ROADS_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary and parsed.get("roads", []) is Array:
				for road in parsed.get("roads", []):
					if not road is Dictionary:
						continue
					var line := _map_points_from_lat_lon(road.get("pts", []))
					if line.size() >= 2:
						_major_roads_2d.append({"hw": str(road.get("hw", "secondary")), "name": str(road.get("name_ar", "")), "pts": line, "bounds": _map_points_bounds(line)})

	_load_road_index()
	_load_road_tile_index()

func _map_points_from_lat_lon(raw_points: Variant) -> PackedVector2Array:
	var output := PackedVector2Array()
	if not raw_points is Array:
		return output
	for point in raw_points:
		if point is Array and point.size() == 2:
			output.append(DistrictCatalog.map_position({"lat": float(point[0]), "lon": float(point[1])}))
	return output

func _map_points_bounds(points: PackedVector2Array) -> Dictionary:
	if points.is_empty():
		return {}
	var bounds := {
		"min_x": 1.0e20,
		"max_x": -1.0e20,
		"min_y": 1.0e20,
		"max_y": -1.0e20,
	}
	for point in points:
		bounds["min_x"] = minf(float(bounds["min_x"]), point.x)
		bounds["max_x"] = maxf(float(bounds["max_x"]), point.x)
		bounds["min_y"] = minf(float(bounds["min_y"]), point.y)
		bounds["max_y"] = maxf(float(bounds["max_y"]), point.y)
	return bounds

func _map_bounds_visible(bounds: Dictionary) -> bool:
	if bounds.is_empty():
		return false
	var view := (_canvas.size * 0.5 + Vector2(180.0, 180.0)) / maxf(_zoom, 0.0001)
	var left := _center.x - view.x
	var right := _center.x + view.x
	var top := _center.y - view.y
	var bottom := _center.y + view.y
	return not (float(bounds.get("max_x", -1.0e20)) < left or float(bounds.get("min_x", 1.0e20)) > right or float(bounds.get("max_y", -1.0e20)) < top or float(bounds.get("min_y", 1.0e20)) > bottom)

func _load_road_index() -> void:
	if _road_index_loaded:
		return
	_road_index_loaded = true
	if not FileAccess.file_exists(ROAD_INDEX_PATH):
		return
	var file := FileAccess.open(ROAD_INDEX_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and parsed.get("files", []) is Array:
		_road_index = parsed.get("files", [])

func _load_road_tile_index() -> void:
	if _road_tile_index_loaded:
		return
	_road_tile_index_loaded = true
	if not FileAccess.file_exists(ROAD_TILE_INDEX_PATH):
		return
	var file := FileAccess.open(ROAD_TILE_INDEX_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and parsed.get("tiles", []) is Array:
		_road_tile_index = parsed.get("tiles", [])

func _visible_road_tiles() -> Array[String]:
	var result: Array[String] = []
	if _road_tile_index.is_empty():
		return result
	var bounds := _view_geo_bounds()
	for record in _road_tile_index:
		if not record is Dictionary:
			continue
		if float(record.get("max_lat", -90.0)) < float(bounds["min_lat"]) or float(record.get("min_lat", 90.0)) > float(bounds["max_lat"]):
			continue
		if float(record.get("max_lon", -180.0)) < float(bounds["min_lon"]) or float(record.get("min_lon", 180.0)) > float(bounds["max_lon"]):
			continue
		var tile_id := str(record.get("tile_id", ""))
		if not tile_id.is_empty():
			result.append(tile_id)
	return result

func _load_detail_road_tile(tile_id: String) -> void:
	if tile_id.is_empty() or _road_tile_cache.has(tile_id):
		return
	var path := ROAD_TILE_DIR + tile_id + ".json"
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not parsed.get("roads", []) is Array:
		return
	var prepared: Array[Dictionary] = []
	for road in parsed.get("roads", []):
		if not road is Dictionary:
			continue
		var points := _map_points_from_lat_lon(road.get("points", []))
		if points.size() < 2:
			continue
		var min_x := 1.0e20
		var max_x := -1.0e20
		var min_y := 1.0e20
		var max_y := -1.0e20
		for point in points:
			min_x = minf(min_x, point.x)
			max_x = maxf(max_x, point.x)
			min_y = minf(min_y, point.y)
			max_y = maxf(max_y, point.y)
		prepared.append({
			"id": str(road.get("id", "")),
			"hw": str(road.get("hw", "road")),
			"name": str(road.get("name_ar", "")),
			"points": points,
			"min_x": min_x,
			"max_x": max_x,
			"min_y": min_y,
			"max_y": max_y,
		})
	_road_tile_cache[tile_id] = prepared
	_road_tile_cache_order.erase(tile_id)
	_road_tile_cache_order.append(tile_id)
	var cache_cap := 12 if PerfOptimizer.is_low_end() else 40
	while _road_tile_cache_order.size() > cache_cap:
		var oldest: String = _road_tile_cache_order.pop_front()
		_road_tile_cache.erase(oldest)

func _draw_all_detail_map_roads() -> void:
	var low_end := PerfOptimizer.is_low_end()
	var zoom_factor := 4.2 if low_end else ROAD_DETAIL_ZOOM_FACTOR
	if _zoom < _fit_zoom() * zoom_factor:
		return
	var visible_tiles := _visible_road_tiles()
	var visible_cap := 12 if low_end else 40
	if visible_tiles.size() > visible_cap:
		visible_tiles.resize(visible_cap)
	for tile_id in visible_tiles:
		_load_detail_road_tile(tile_id)
	var view := (_canvas.size * 0.5 + Vector2(180.0, 180.0)) / maxf(_zoom, 0.0001)
	var left := _center.x - view.x
	var right := _center.x + view.x
	var top := _center.y - view.y
	var bottom := _center.y + view.y
	var show_curves := _show_curves and _zoom >= _fit_zoom() * ROAD_CURVE_ZOOM_FACTOR
	for tile_id in visible_tiles:
		if not _road_tile_cache.has(tile_id):
			continue
		for road in _road_tile_cache[tile_id]:
			if float(road["max_x"]) < left or float(road["min_x"]) > right or float(road["max_y"]) < top or float(road["min_y"]) > bottom:
				continue
			var points: PackedVector2Array = road["points"]
			var screen_points := PackedVector2Array()
			for point in points:
				screen_points.append(_to_screen(point))
			var highway := str(road.get("hw", "road"))
			var road_color := Color(0.98, 0.72, 0.30, 0.82) if highway in ["motorway", "trunk"] else (Color(0.88, 0.86, 0.74, 0.70) if highway in ["primary", "secondary"] else Color(0.67, 0.77, 0.79, 0.52))
			_canvas.draw_polyline(screen_points, road_color, 1.1 if highway in ["motorway", "trunk", "primary"] else 0.75, true)
			if show_curves and points.size() >= 3:
				for point_index in range(1, points.size() - 1):
					var incoming := points[point_index] - points[point_index - 1]
					var outgoing := points[point_index + 1] - points[point_index]
					if incoming.length() < 0.012 or outgoing.length() < 0.012:
						continue
					var deflection := absf(rad_to_deg(incoming.normalized().angle_to(outgoing.normalized())))
					if deflection >= 48.0:
						var curve_position := _to_screen(points[point_index])
						_canvas.draw_circle(curve_position, 2.4 if deflection >= 105.0 else 1.5, Color(1.0, 0.30, 0.16, 0.90) if deflection >= 105.0 else Color(1.0, 0.77, 0.24, 0.82))

func _view_geo_bounds() -> Dictionary:
	var half := (_canvas.size * 0.5 + Vector2(180.0, 180.0)) / maxf(_zoom, 0.0001)
	var min_x := _center.x - half.x
	var max_x := _center.x + half.x
	var min_y := _center.y - half.y
	var max_y := _center.y + half.y
	return {
		"min_lon": 48.1 + min_x / 107.0,
		"max_lon": 48.1 + max_x / 107.0,
		"min_lat": 15.3 - max_y / 111.0,
		"max_lat": 15.3 - min_y / 111.0,
	}

func _visible_road_governorates() -> Array[String]:
	var result: Array[String] = []
	if _road_index.is_empty():
		return result
	var bounds := _view_geo_bounds()
	for record in _road_index:
		if not record is Dictionary:
			continue
		if float(record.get("max_lat", -90.0)) < float(bounds["min_lat"]) or float(record.get("min_lat", 90.0)) > float(bounds["max_lat"]):
			continue
		if float(record.get("max_lon", -180.0)) < float(bounds["min_lon"]) or float(record.get("min_lon", 180.0)) > float(bounds["max_lon"]):
			continue
		result.append(str(record.get("gov_id", "")))
	return result

func _load_detail_roads(gov_id: String) -> void:
	if gov_id.is_empty() or _road_cache.has(gov_id):
		return
	var path := "res://data/geo/roads/" + gov_id + ".json"
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not parsed.get("roads", []) is Array:
		return
	var prepared: Array[Dictionary] = []
	for road in parsed.get("roads", []):
		if not road is Dictionary:
			continue
		var points := _map_points_from_lat_lon(road.get("pts", []))
		if points.size() < 2:
			continue
		var min_x := 1.0e20
		var max_x := -1.0e20
		var min_y := 1.0e20
		var max_y := -1.0e20
		for point in points:
			min_x = minf(min_x, point.x)
			max_x = maxf(max_x, point.x)
			min_y = minf(min_y, point.y)
			max_y = maxf(max_y, point.y)
		prepared.append({"hw": str(road.get("hw", "road")), "name": str(road.get("name_ar", "")),
			"points": points, "sharp": int(road.get("sharp", 0)), "hairpins": int(road.get("hairpins", 0)),
			"min_x": min_x, "max_x": max_x, "min_y": min_y, "max_y": max_y})
	_road_cache[gov_id] = prepared
	_road_cache_order.erase(gov_id)
	_road_cache_order.append(gov_id)
	var cap := 3 if PerfOptimizer.is_low_end() else 6
	while _road_cache_order.size() > cap:
		var oldest: String = _road_cache_order.pop_front()
		_road_cache.erase(oldest)

func _draw_detail_roads() -> Array[String]:
	var visible_ids: Array[String] = []
	if not _show_roads:
		return visible_ids
	if not _road_tile_index.is_empty():
		_draw_all_detail_map_roads()
		if _zoom >= _fit_zoom() * (4.2 if PerfOptimizer.is_low_end() else ROAD_DETAIL_ZOOM_FACTOR):
			return _visible_road_governorates()
		return visible_ids
	if _zoom < _fit_zoom() * (ROAD_DETAIL_ZOOM_FACTOR * (1.45 if PerfOptimizer.is_low_end() else 1.0)):
		return visible_ids
	visible_ids = _visible_road_governorates()
	var cap := 2 if PerfOptimizer.is_low_end() else 6
	if visible_ids.size() > cap:
		visible_ids.resize(cap)
	for gov_id in visible_ids:
		_load_detail_roads(gov_id)
	var view := (_canvas.size * 0.5 + Vector2(180.0, 180.0)) / maxf(_zoom, 0.0001)
	var left := _center.x - view.x
	var right := _center.x + view.x
	var top := _center.y - view.y
	var bottom := _center.y + view.y
	var show_curves := _show_curves and _zoom >= _fit_zoom() * ROAD_CURVE_ZOOM_FACTOR
	for gov_id in visible_ids:
		if not _road_cache.has(gov_id):
			continue
		for road in _road_cache[gov_id]:
			if float(road["max_x"]) < left or float(road["min_x"]) > right or float(road["max_y"]) < top or float(road["min_y"]) > bottom:
				continue
			var points: PackedVector2Array = road["points"]
			var screen_points := PackedVector2Array()
			for point in points:
				screen_points.append(_to_screen(point))
			var highway := str(road.get("hw", "road"))
			var road_color := Color(0.95, 0.70, 0.30, 0.72) if highway in ["motorway", "trunk"] else (Color(0.83, 0.84, 0.78, 0.60) if highway in ["primary", "secondary"] else Color(0.62, 0.73, 0.75, 0.40))
			_canvas.draw_polyline(screen_points, road_color, 1.0 if highway in ["motorway", "trunk", "primary"] else 0.7, true)
			if show_curves and points.size() >= 3:
				for point_index in range(1, points.size() - 1):
					var incoming := points[point_index] - points[point_index - 1]
					var outgoing := points[point_index + 1] - points[point_index]
					if incoming.length() < 0.012 or outgoing.length() < 0.012:
						continue
					var deflection := absf(rad_to_deg(incoming.normalized().angle_to(outgoing.normalized())))
					if deflection >= 48.0:
						var curve_position := _to_screen(points[point_index])
						_canvas.draw_circle(curve_position, 2.4 if deflection >= 105.0 else 1.5, Color(1.0, 0.30, 0.16, 0.90) if deflection >= 105.0 else Color(1.0, 0.77, 0.24, 0.82))
	return visible_ids

func _draw_settlement_details(visible_ids: Array[String]) -> void:
	if not _show_villages or _zoom < _fit_zoom() * SETTLEMENT_ZOOM_FACTOR:
		return
	var cap := 2 if PerfOptimizer.is_low_end() else 4
	var shown := 0
	for gov_id in visible_ids:
		if shown >= cap:
			break
		var entries := SettlementsCatalog.get_settlements_in_governorate(gov_id)
		for place in entries:
			var map_position := DistrictCatalog.map_position(place)
			var screen := _to_screen(map_position)
			if screen.x < -5.0 or screen.y < -5.0 or screen.x > _canvas.size.x + 5.0 or screen.y > _canvas.size.y + 5.0:
				continue
			var tier := int(place.get("tier", 5))
			_canvas.draw_circle(screen, 1.4 if tier >= 4 else 2.0, Color(0.72, 0.92, 0.74, 0.72))
			if _zoom >= _fit_zoom() * 7.5 and tier <= 3:
				_canvas.draw_string(_canvas.get_theme_default_font(), screen + Vector2(3, -3), str(place.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.82, 0.94, 0.82, 0.88))
		shown += 1


func _focus_atlas_point(item: Dictionary, kind_label: String) -> void:
	_go_lat = float(item.get("lat", 15.3694))
	_go_lon = float(item.get("lon", 44.1910))
	if _go_here_button != null:
		_go_here_button.visible = true
	_national_atlas_mode = true
	_update_atlas_button()
	_selected_district.clear()
	_selected_governorate.clear()
	_selected_extra_place = item
	_center = DistrictCatalog.map_position(item)
	_zoom = maxf(_fit_zoom() * 4.0, _fit_zoom())
	var nm := str(item.get("name_ar", kind_label))
	_info_title.text = nm + " — " + kind_label
	_info_body.text = "الإحداثية الحقيقية: %.5f, %.5f\nمعرّف الموقع: %s" % [
		float(item.get("lat", 0.0)),
		float(item.get("lon", 0.0)),
		str(item.get("id", ""))
	]
	_canvas.queue_redraw()

func _draw_national_atlas() -> void:
	_ensure_atlas_layers()
	# Sea is a distinct blue base; mapped ADM2 polygons fill mainland and islands.
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.025, 0.18, 0.28, 1.0))
	for land in _land_polygons_2d:
		var screen_points := PackedVector2Array()
		for point in land:
			screen_points.append(_to_screen(point))
		if screen_points.size() >= 3:
			_canvas.draw_colored_polygon(screen_points, Color(0.16, 0.29, 0.22, 1.0))
			var outline := screen_points.duplicate()
			outline.append(screen_points[0])
			_canvas.draw_polyline(outline, Color(0.45, 0.79, 0.63, 0.90), 1.35, true)

	var font := _canvas.get_theme_default_font()
	var title := "الأطلس الوطني لليمن وسقطرى — 22 محافظة • 335 مديرية • 78,328 تجمعاً مسمى"
	_canvas.draw_string_outline(font, Vector2(18, 34), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, Color.BLACK)
	_canvas.draw_string(font, Vector2(18, 34), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UITheme.GOLD)

	# Coastlines, bays and islands.
	for coastline in _coastlines_2d:
		if not _map_bounds_visible(coastline.get("bounds", {})):
			continue
		var screen_line := PackedVector2Array()
		for point in coastline.get("points", PackedVector2Array()):
			screen_line.append(_to_screen(point))
		if screen_line.size() >= 2:
			_canvas.draw_polyline(screen_line, Color(0.35, 0.85, 0.96, 0.96), 1.7, true)

	if _show_water:
		for area in _hydro_water_areas_2d:
			if not _map_bounds_visible(area.get("bounds", {})):
				continue
			var polygon: PackedVector2Array = area.get("points", PackedVector2Array())
			var screen_polygon := PackedVector2Array()
			for point in polygon:
				screen_polygon.append(_to_screen(point))
			if screen_polygon.size() >= 3:
				_canvas.draw_colored_polygon(screen_polygon, Color(0.20, 0.62, 0.82, 0.88))
		for waterway in _wadis_2d:
			if not _map_bounds_visible(waterway.get("bounds", {})):
				continue
			var line: PackedVector2Array = waterway.get("points", PackedVector2Array())
			if line.size() < 2:
				continue
			var screen_line := PackedVector2Array()
			for point in line:
				screen_line.append(_to_screen(point))
			_canvas.draw_polyline(screen_line, Color(0.20, 0.65, 0.84, 0.64), 1.0, true)
		for waterway in _hydro_waterways_2d:
			if not _map_bounds_visible(waterway.get("bounds", {})):
				continue
			var line: PackedVector2Array = waterway.get("points", PackedVector2Array())
			if line.size() < 2:
				continue
			var screen_line := PackedVector2Array()
			for point in line:
				screen_line.append(_to_screen(point))
			_canvas.draw_polyline(screen_line, Color(0.17, 0.60, 0.82, 0.72), 1.0, true)
		for label in [
			{"name": "البحر الأحمر", "lat": 15.2, "lon": 42.2},
			{"name": "خليج عدن", "lat": 12.1, "lon": 46.1},
			{"name": "بحر العرب", "lat": 14.1, "lon": 51.0},
			{"name": "باب المندب", "lat": 12.62, "lon": 43.35},
		]:
			var sea_pos := _to_screen(DistrictCatalog.map_position(label))
			if sea_pos.x > -150.0 and sea_pos.y > -35.0 and sea_pos.x < _canvas.size.x + 150.0 and sea_pos.y < _canvas.size.y + 35.0:
				_canvas.draw_string(font, sea_pos, str(label["name"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 13 if _zoom <= _fit_zoom() * 2.0 else 11, Color(0.63, 0.86, 0.94, 0.88))

	# Major roads remain visible at national zoom; all province roads are loaded on demand when zoomed.
	if _show_roads:
		for road in _major_roads_2d:
			if not _map_bounds_visible(road.get("bounds", {})):
				continue
			var line: PackedVector2Array = road.get("pts", PackedVector2Array())
			var screen_line := PackedVector2Array()
			for point in line:
				screen_line.append(_to_screen(point))
			if screen_line.size() >= 2:
				var highway := str(road.get("hw", "secondary"))
				var color := Color(0.96, 0.70, 0.29, 0.85) if highway in ["motorway", "trunk"] else (Color(0.87, 0.85, 0.72, 0.66) if highway == "primary" else Color(0.68, 0.75, 0.78, 0.38))
				_canvas.draw_polyline(screen_line, color, 1.5 if highway in ["motorway", "trunk"] else 0.9, true)

	# Volcanoes, mountain passes, peaks and marine landmarks.
	if _show_terrain:
		for volcano in GeoFeaturesCatalog.get_volcanoes():
			var pos := _to_screen(DistrictCatalog.map_position(volcano))
			if pos.x >= -8.0 and pos.y >= -8.0 and pos.x <= _canvas.size.x + 8.0 and pos.y <= _canvas.size.y + 8.0:
				_canvas.draw_circle(pos, 2.5, Color(1.0, 0.30, 0.16, 0.94))
		for pass_item in GeoFeaturesCatalog.get_mountain_passes():
			var pos := _to_screen(DistrictCatalog.map_position(pass_item))
			if pos.x >= -8.0 and pos.y >= -8.0 and pos.x <= _canvas.size.x + 8.0 and pos.y <= _canvas.size.y + 8.0:
				_canvas.draw_circle(pos, 2.0, Color(0.98, 0.84, 0.34, 0.88))
		if _zoom >= _fit_zoom() * 2.3:
			for peak in GeoFeaturesCatalog.get_peaks():
				var pos := _to_screen(DistrictCatalog.map_position(peak))
				if pos.x >= -4.0 and pos.y >= -4.0 and pos.x <= _canvas.size.x + 4.0 and pos.y <= _canvas.size.y + 4.0:
					_canvas.draw_circle(pos, 1.2, Color(0.78, 0.83, 0.73, 0.68))

	if _show_water:
		for marine in GeoFeaturesCatalog.get_marine():
			var pos := _to_screen(DistrictCatalog.map_position(marine))
			if pos.x < -10.0 or pos.y < -10.0 or pos.x > _canvas.size.x + 10.0 or pos.y > _canvas.size.y + 10.0:
				continue
			_canvas.draw_circle(pos, 2.0, Color(0.34, 0.89, 1.0, 0.88))
			if _zoom >= _fit_zoom() * 3.5 and not str(marine.get("name_ar", "")).is_empty():
				_canvas.draw_string(font, pos + Vector2(5, -4), str(marine.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.63, 0.91, 1.0, 0.9))
		for dam in GeoFeaturesCatalog.get_dams():
			var pos := _to_screen(DistrictCatalog.map_position(dam))
			if pos.x < -12.0 or pos.y < -12.0 or pos.x > _canvas.size.x + 12.0 or pos.y > _canvas.size.y + 12.0:
				continue
			_canvas.draw_circle(pos, 5.0, Color(0.18, 0.93, 0.91, 1.0))
			_canvas.draw_arc(pos, 8.0, 0.0, TAU, 24, Color.WHITE, 1.3, true)
			_canvas.draw_string_outline(font, pos + Vector2(9, -8), str(dam.get("name_ar", "سد")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 2, Color.BLACK)
			_canvas.draw_string(font, pos + Vector2(9, -8), str(dam.get("name_ar", "سد")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.70, 1.0, 0.96))
		for dam in _hydro_dams:
			var dam_line := _map_points_from_lat_lon(dam.get("points", []))
			if dam_line.size() >= 2:
				var dam_screen_line := PackedVector2Array()
				for point in dam_line:
					dam_screen_line.append(_to_screen(point))
				_canvas.draw_polyline(dam_screen_line, Color(0.22, 0.95, 0.85, 0.96), 2.2, true)
			var pos := _to_screen(DistrictCatalog.map_position(dam))
			if pos.x >= -12.0 and pos.y >= -12.0 and pos.x <= _canvas.size.x + 12.0 and pos.y <= _canvas.size.y + 12.0:
				_canvas.draw_circle(pos, 4.0, Color(0.22, 0.95, 0.85, 0.92))

	# Cities, administrative centers and detailed settlements.
	for city in SettlementsCatalog.get_cities_and_towns():
		var pos := _to_screen(DistrictCatalog.map_position(city))
		if pos.x < -12.0 or pos.y < -12.0 or pos.x > _canvas.size.x + 12.0 or pos.y > _canvas.size.y + 12.0:
			continue
		var tier := int(city.get("tier", 2))
		_canvas.draw_circle(pos, 3.8 if tier == 1 else 2.5, Color(1.0, 0.94, 0.62))
		if tier == 1 or _zoom >= _fit_zoom() * 3.0:
			_canvas.draw_string_outline(font, pos + Vector2(5, -4), str(city.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 2, Color.BLACK)
			_canvas.draw_string(font, pos + Vector2(5, -4), str(city.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.96, 0.78))

	for governorate in DistrictCatalog.get_governorates():
		var pos := _to_screen(DistrictCatalog.map_position(governorate))
		if pos.x < -18.0 or pos.y < -18.0 or pos.x > _canvas.size.x + 18.0 or pos.y > _canvas.size.y + 18.0:
			continue
		var selected := str(governorate.get("id", "")) == str(_selected_governorate.get("id", ""))
		_canvas.draw_circle(pos, 7.0 if selected else 5.5, Color(1.0, 0.72, 0.22))
		_canvas.draw_arc(pos, 10.5, 0.0, TAU, 24, Color(1.0, 0.9, 0.62), 1.2, true)
		if selected or _zoom >= _fit_zoom() * 1.6:
			var label := str(governorate.get("name_ar", ""))
			_canvas.draw_string_outline(font, pos + Vector2(8, 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color.BLACK)
			_canvas.draw_string(font, pos + Vector2(8, 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.89, 0.62))
	for district in DistrictCatalog.get_all():
		var pos := _to_screen(DistrictCatalog.map_position(district))
		if pos.x < -12.0 or pos.y < -12.0 or pos.x > _canvas.size.x + 12.0 or pos.y > _canvas.size.y + 12.0:
			continue
		var selected := str(district.get("id", "")) == str(_selected_district.get("id", ""))
		_canvas.draw_circle(pos, 6.0 if selected else 2.6, Color(1.0, 0.78, 0.27) if selected else Color(0.53, 0.80, 0.84, 0.80))
		if selected:
			_canvas.draw_arc(pos, 11.0, 0.0, TAU, 28, Color.WHITE, 1.8, true)
			_canvas.draw_string_outline(font, pos + Vector2(9, -9), str(district.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 3, Color.BLACK)
			_canvas.draw_string(font, pos + Vector2(9, -9), str(district.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		elif _zoom >= _fit_zoom() * 7.0:
			_canvas.draw_string(font, pos + Vector2(4, -5), str(district.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.86, 0.91, 0.90, 0.9))

	var visible_road_ids := _draw_detail_roads()
	_draw_settlement_details(visible_road_ids)

	if not _selected_extra_place.is_empty():
		var selected_pos := _to_screen(DistrictCatalog.map_position(_selected_extra_place))
		_canvas.draw_arc(selected_pos, 12.0, 0.0, TAU, 28, Color(0.35, 1.0, 0.65), 2.2, true)
		_canvas.draw_string_outline(font, selected_pos + Vector2(10, -10), str(_selected_extra_place.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color.BLACK)
		_canvas.draw_string(font, selected_pos + Vector2(10, -10), str(_selected_extra_place.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

	var footer := "شبكة الطرق المسجلة في OSM تُحمّل حسب المنطقة عند التقريب • علامات الانحناء هندسية وليست تقرير مخاطر ميداني • 78,328 تجمعاً مسمى"
	_canvas.draw_string(font, Vector2(18, _canvas.size.y - 18), footer, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.90, 0.91, 0.90))


func _add_province_button(parent: Node, province: Dictionary) -> void:
	var item := province.duplicate(true)
	_button(parent, str(item.get("name", "محافظة")), Color(0.25, 0.31, 0.40), Callable(self, "_show_province").bind(item))

func _show_province(province: Dictionary) -> void:
	var settlements: Array = province.get("settlements", [])
	var settlement_names := PackedStringArray()
	for settlement in settlements:
		settlement_names.append(str(settlement))
	var lat_value = province.get("lat", null)
	var lon_value = province.get("lon", null)
	var coordinate_note := "إحداثية المركز غير مثبتة في هذا الفهرس."
	if lat_value != null and lon_value != null:
		coordinate_note = "إحداثية مرجعية: %.5f, %.5f" % [float(lat_value), float(lon_value)]
	_info_title.text = str(province.get("name", "المحافظة")) + " — بيانات مرجعية"
	_info_body.text = "المركز: %s\nالتضاريس: %s\nالطراز: %s\nالبلدات المسجلة: %s\n%s\nهذه البيانات لا تنقل اللاعب ولا تنشئ قطاعًا جغرافيًا بعد." % [str(province.get("capital", "غير محدد")), str(province.get("terrain", "غير محدد")), str(province.get("architecture", "غير محدد")), "، ".join(settlement_names), coordinate_note]
	_canvas.queue_redraw()

func _focus_place(title: String, body: String, target: Vector3) -> void:
	var target_ll: Vector2 = YemenGeoProjection.xy_to_lat_lon(target.x, -target.z)
	_go_lat = target_ll.x
	_go_lon = target_ll.y
	if _go_here_button != null:
		_go_here_button.visible = true
	_center = DistrictCatalog.map_position({"lat": _go_lat, "lon": _go_lon})
	_zoom = maxf(_fit_zoom() * 3.5, _fit_zoom())
	_info_title.text = title
	_info_body.text = body
	_canvas.queue_redraw()

func _button(parent: Node, text: String, color: Color, action: Callable) -> Button:
	var b := TapButton.new()
	b.text = text
	b.custom_minimum_size = Vector2(214, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 17)
	UITheme.style_button(b, color, Color(1, 1, 1, 0.28), 12, 1)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _add_layer_toggle(parent: Node, label_text: String, initial: bool, changed: Callable) -> void:
	var toggle := CheckButton.new()
	toggle.text = label_text
	toggle.button_pressed = initial
	toggle.custom_minimum_size = Vector2(214, 38)
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.add_theme_font_size_override("font_size", 14)
	toggle.toggled.connect(changed)
	parent.add_child(toggle)

func is_open() -> bool:
	return _root.visible

func open() -> void:
	if is_open() or get_tree().paused or player.is_dead:
		return
	var hud := _hud()
	if hud:
		hud.call("release_touches")
	_root.visible = true
	_open_button.visible = false
	add_to_group("map_open")
	_touches.clear()
	if not _national_atlas_mode:
		_center = _flat(player.global_position)
		_zoom = _fit_zoom() * 1.4
	else:
		_zoom = clampf(_zoom, _fit_zoom(), _fit_zoom() * 24.0)
		if _center == Vector2.ZERO:
			_center = Vector2(25.0, 10.0)
	_canvas.queue_redraw()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not GameState.is_multiplayer:
		get_tree().paused = true
		_paused_by_me = true

func close() -> void:
	if not is_open():
		return
	_root.visible = false
	remove_from_group("map_open")
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false

func set_waypoint(pos: Vector3) -> void:
	waypoint = Vector3(clampf(pos.x, -WORLD + 5.0, WORLD - 5.0), 0.0, clampf(pos.z, -WORLD + 5.0, WORLD - 5.0))
	has_waypoint = true
	if _beacon == null:
		_beacon = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.7
		cyl.bottom_radius = 0.7
		cyl.height = 90.0
		_beacon.mesh = cyl
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.9, 1.0, 0.4)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beacon.material_override = m
		_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(_beacon)
	_beacon.global_position = waypoint + Vector3(0, 45.0, 0)
	_beacon.visible = true

func clear_waypoint() -> void:
	has_waypoint = false
	if _beacon:
		_beacon.visible = false
	_canvas.queue_redraw()

func _process(_delta: float) -> void:
	var other_pause := get_tree().paused and not is_open()
	_open_button.visible = not is_open() and not other_pause
	if has_waypoint and not get_tree().paused and _flat(player.global_position).distance_to(_flat(waypoint)) < 12.0:
		clear_waypoint()
		GameState.show_toast("وصلت إلى وجهتك")

func _unhandled_input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_O or event.physical_keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_open():
		close.call_deferred()

func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press_pos = event.position
				_moved = false
			else:
				_moved = true
		elif _touches.has(event.index):
			_touches.erase(event.index)
			if _touches.is_empty() and not _moved:
				_tap(event.position)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var old: Vector2 = _touches[event.index]
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var keys := _touches.keys()
			var other: Vector2 = _touches[keys[0] if keys[0] != event.index else keys[1]]
			var before := old.distance_to(other)
			if before > 10.0:
				_set_zoom(_zoom * event.position.distance_to(other) / before)
		else:
			_pan(event.position, event.relative)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					_press_pos = event.position
					_moved = false
				elif not _moved:
					_tap(event.position)
			elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_set_zoom(_zoom * 1.25)
			elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_set_zoom(_zoom / 1.25)
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_pan(event.position, event.relative)

func _pan(pos: Vector2, relative: Vector2) -> void:
	if pos.distance_to(_press_pos) > TAP_SLOP:
		_moved = true
	if _moved:
		if _national_atlas_mode:
			_center = (_center - relative / _zoom).clamp(Vector2(-720.0, -430.0), Vector2(720.0, 430.0))
		else:
			_center = (_center - relative / _zoom).clamp(Vector2(-WORLD, -WORLD), Vector2(WORLD, WORLD))
		_canvas.queue_redraw()

func _tap(pos: Vector2) -> void:
	var w := _center + (pos - _canvas.size * 0.5) / _zoom
	if _national_atlas_mode:
		var best_governorate: Dictionary = {}
		var governorate_distance := 15.0
		for governorate in DistrictCatalog.get_governorates():
			var gd := w.distance_to(DistrictCatalog.map_position(governorate)) * _zoom
			if gd < governorate_distance:
				governorate_distance = gd
				best_governorate = governorate
		if not best_governorate.is_empty():
			_selected_district.clear()
			_selected_governorate = best_governorate
			_show_governorate(best_governorate)
			return
		var best: Dictionary = {}
		var best_distance := 22.0 / maxf(_zoom, 0.0001)
		for district in DistrictCatalog.get_all():
			var d := w.distance_to(DistrictCatalog.map_position(district))
			if d < best_distance:
				best_distance = d
				best = district
		if not best.is_empty():
			_selected_governorate.clear()
			_selected_district = best
			_show_district(best)
			return
		var tapped_lat := 15.3 - w.y / 111.0
		var tapped_lon := 48.1 + w.x / 107.0
		var world_xy := YemenGeoProjection.lat_lon_to_xy(tapped_lat, tapped_lon)
		var nearby_places := SettlementsCatalog.get_settlements_near(world_xy, maxf(1400.0, 22000.0 / maxf(_zoom / maxf(_fit_zoom(), 0.001), 0.1)), 5, 1)
		if not nearby_places.is_empty():
			_focus_atlas_point(nearby_places[0], "مدينة / قرية / تجمع سكاني")
			return
		var nearest_feature: Dictionary = {}
		var nearest_distance := 24.0 / maxf(_zoom, 0.0001)
		for feature in GeoFeaturesCatalog.get_all_explorable(true):
			var distance := w.distance_to(DistrictCatalog.map_position(feature))
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_feature = feature
		if not nearest_feature.is_empty():
			_focus_atlas_point(nearest_feature, str(nearest_feature.get("kind", "معلم جغرافي")))
			return
		return
	set_waypoint(Vector3(w.x, 0, w.y))
	_canvas.queue_redraw()

func _fit_zoom() -> float:
	return minf(_canvas.size.x / 1380.0, _canvas.size.y / 680.0)

func _set_zoom(value: float) -> void:
	_zoom = clampf(value, _fit_zoom(), _fit_zoom() * 18.0)
	_canvas.queue_redraw()

func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _to_screen(w: Vector2) -> Vector2:
	return _canvas.size * 0.5 + (w - _center) * _zoom

func _world_rect(center: Vector2, size: Vector2, color: Color) -> void:
	_canvas.draw_rect(Rect2(_to_screen(center - size * 0.5), size * _zoom), color)

func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font := _canvas.get_theme_default_font()
	var pos := at - Vector2(150, 0)
	_canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 300, size, 5, Color.BLACK)
	_canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 300, size, color)

func _draw_map() -> void:
	_draw_national_atlas()
	# رسم جميع السيارات القابلة للركوب والشاصات وموقع اللاعب الفعلي والوجهة على نفس الخريطة
	var bridge: Node = get_tree().get_first_node_in_group("yemen_world_bridge")
	var world_xy := Vector2.ZERO
	if bridge != null and bridge.has_method("get_current_world_xy"):
		world_xy = bridge.call("get_current_world_xy")
	var player_ll: Vector2 = YemenGeoProjection.xy_to_lat_lon(world_xy.x, world_xy.y)
	var player_map_pos: Vector2 = DistrictCatalog.map_position({"lat": player_ll.x, "lon": player_ll.y})
	var pp: Vector2 = _to_screen(player_map_pos)
	if has_waypoint:
		var wp: Vector2 = _to_screen(DistrictCatalog.map_position({"lat": _go_lat, "lon": _go_lon}))
		_canvas.draw_line(pp, wp, Color(0.20, 0.92, 1.0, 0.85), 2.4)
		_canvas.draw_circle(wp, 7.0, Color(0.20, 0.92, 1.0))
	_canvas.draw_circle(pp, 7.5, Color(1.0, 0.95, 0.20))
	_canvas.draw_arc(pp, 11.5, 0.0, TAU, 24, Color.WHITE, 1.5, true)
	for car_node in get_tree().get_nodes_in_group("vehicles"):
		var car: Node3D = car_node as Node3D
		if car != null and is_instance_valid(car) and player != null and is_instance_valid(player):
			var rel: Vector3 = car.global_position - player.global_position
			var cxy: Vector2 = world_xy + Vector2(rel.x, -rel.z)
			var cll: Vector2 = YemenGeoProjection.xy_to_lat_lon(cxy.x, cxy.y)
			var cp: Vector2 = _to_screen(DistrictCatalog.map_position({"lat": cll.x, "lon": cll.y}))
			_canvas.draw_circle(cp, 3.0, Color(0.32, 0.78, 1.0))

func _on_go_here_pressed() -> void:
	var bridge: Node = get_tree().get_first_node_in_group("yemen_world_bridge")
	if bridge != null and bridge.has_method("teleport_to_lat_lon"):
		bridge.call("teleport_to_lat_lon", _go_lat, _go_lon)
		close()

func _hud() -> Node:
	return get_tree().get_first_node_in_group("hud")
