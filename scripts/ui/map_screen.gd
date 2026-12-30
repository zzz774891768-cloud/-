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
var _atlas_layers_loaded := false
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
	_info_title = UITheme.make_label("خريطة اليمن الكاملة (السواحل والطرق والمدن والقرى)", 17, UITheme.GOLD)
	iv.add_child(_info_title)
	_info_body = UITheme.make_label("ابحث عن أي مدينة أو قرية أو جزيرة أو معلم ثم اضغط «انتقل إلى هنا».", 14, UITheme.TEXT_MAIN)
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
		_national_atlas_mode = false
		_update_atlas_button()
		_center = _flat(player.global_position)
		_zoom = _fit_zoom() * 1.4
		_canvas.queue_redraw())
	_button(side, "مسح الوجهة", UITheme.SLATE, clear_waypoint)
	_atlas_toggle_button = _button(side, "فتح أطلس اليمن الإداري", UITheme.GOLD_DARK, _toggle_national_atlas)
	_district_search = LineEdit.new()
	_district_search.placeholder_text = "ابحث عن محافظة أو مديرية..."
	_district_search.custom_minimum_size = Vector2(214, 46)
	_district_search.text_submitted.connect(_search_district)
	side.add_child(_district_search)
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
	for c in GeoFeaturesCatalog.get_coastlines():
		var xy_pts: PackedVector2Array = c.get("xy_pts", PackedVector2Array())
		if xy_pts.size() < 2:
			continue
		var mapped := PackedVector2Array()
		for p in xy_pts:
			var ll := YemenGeoProjection.xy_to_lat_lon(p.x, p.y)
			mapped.append(DistrictCatalog.map_position({"lat": ll.x, "lon": ll.y}))
		_coastlines_2d.append(mapped)
	if FileAccess.file_exists(MAJOR_ROADS_PATH):
		var f := FileAccess.open(MAJOR_ROADS_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary and parsed.get("roads", []) is Array:
				for rd in parsed.get("roads", []):
					if not rd is Dictionary:
						continue
					var pts: Variant = rd.get("pts", [])
					if not pts is Array or pts.size() < 2:
						continue
					var line := PackedVector2Array()
					for p in pts:
						if p is Array and p.size() == 2:
							line.append(DistrictCatalog.map_position({"lat": float(p[0]), "lon": float(p[1])}))
					if line.size() >= 2:
						_major_roads_2d.append({"hw": str(rd.get("hw", "secondary")), "pts": line})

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
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.03, 0.08, 0.13, 1.0))
	var font := _canvas.get_theme_default_font()
	var title := "خريطة اليمن الشاملة — السواحل والطرق والمدن (22 محافظة • 335 مديرية • 266 مدينة وبلدة)"
	_canvas.draw_string_outline(font, Vector2(18, 34), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, Color.BLACK)
	_canvas.draw_string(font, Vector2(18, 34), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UITheme.GOLD)

	# 1. خطوط الساحل الحقيقية والبحار والجزر
	for cline in _coastlines_2d:
		var spts := PackedVector2Array()
		for p in cline:
			spts.append(_to_screen(p))
		if spts.size() >= 2:
			_canvas.draw_polyline(spts, Color(0.30, 0.80, 0.92, 0.92), 1.8, true)

	# 2. شبكة الطرق الرئيسية والثانوية
	for rd in _major_roads_2d:
		var hw := str(rd.get("hw", "secondary"))
		var spts := PackedVector2Array()
		for p in rd.get("pts", PackedVector2Array()):
			spts.append(_to_screen(p))
		if spts.size() >= 2:
			var col := Color(0.95, 0.68, 0.28, 0.72) if hw in ["motorway", "trunk"] else (Color(0.86, 0.82, 0.68, 0.56) if hw == "primary" else Color(0.66, 0.72, 0.74, 0.38))
			var w := 1.6 if hw in ["motorway", "trunk"] else 1.0
			_canvas.draw_polyline(spts, col, w, true)

	# 3. البراكين والعقبات الجبلية
	for v in GeoFeaturesCatalog.get_volcanoes():
		var vs := _to_screen(DistrictCatalog.map_position(v))
		if vs.x >= -8.0 and vs.y >= -8.0 and vs.x <= _canvas.size.x + 8.0 and vs.y <= _canvas.size.y + 8.0:
			_canvas.draw_circle(vs, 2.2, Color(0.96, 0.38, 0.22, 0.80))
	for mp in GeoFeaturesCatalog.get_mountain_passes():
		var ms := _to_screen(DistrictCatalog.map_position(mp))
		if ms.x >= -8.0 and ms.y >= -8.0 and ms.x <= _canvas.size.x + 8.0 and ms.y <= _canvas.size.y + 8.0:
			_canvas.draw_circle(ms, 2.0, Color(0.95, 0.86, 0.42, 0.82))

	# 4. المعالم البحرية والجزر
	for m in GeoFeaturesCatalog.get_marine():
		var ms := _to_screen(DistrictCatalog.map_position(m))
		if ms.x < -12.0 or ms.y < -12.0 or ms.x > _canvas.size.x + 12.0 or ms.y > _canvas.size.y + 12.0:
			continue
		_canvas.draw_circle(ms, 2.4, Color(0.35, 0.90, 1.0, 0.85))
		if _zoom >= _fit_zoom() * 3.5:
			_canvas.draw_string(font, ms + Vector2(5, -4), str(m.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.92, 1.0, 0.9))

	# 5. المدن والبلدات الرئيسية (266)
	for city in SettlementsCatalog.get_cities_and_towns():
		var cs := _to_screen(DistrictCatalog.map_position(city))
		if cs.x < -12.0 or cs.y < -12.0 or cs.x > _canvas.size.x + 12.0 or cs.y > _canvas.size.y + 12.0:
			continue
		var tier := int(city.get("tier", 2))
		_canvas.draw_circle(cs, 3.8 if tier == 1 else 2.5, Color(1.0, 0.94, 0.62))
		if tier == 1 or _zoom >= _fit_zoom() * 3.0:
			_canvas.draw_string_outline(font, cs + Vector2(5, -4), str(city.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 2, Color.BLACK)
			_canvas.draw_string(font, cs + Vector2(5, -4), str(city.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.96, 0.78))

	# 6. المحافظات الـ 22 ومراكز المديريات الـ 335
	for governorate in DistrictCatalog.get_governorates():
		var gp := DistrictCatalog.map_position(governorate)
		var gs := _to_screen(gp)
		if gs.x < -18.0 or gs.y < -18.0 or gs.x > _canvas.size.x + 18.0 or gs.y > _canvas.size.y + 18.0:
			continue
		var selected_gov := str(governorate.get("id", "")) == str(_selected_governorate.get("id", ""))
		_canvas.draw_circle(gs, 7.5 if selected_gov else 5.5, Color(1.0, 0.72, 0.22))
		_canvas.draw_arc(gs, 10.5, 0.0, TAU, 24, Color(1.0, 0.9, 0.62), 1.2, true)
		if selected_gov or _zoom >= _fit_zoom() * 1.6:
			var label := str(governorate.get("name_ar", ""))
			_canvas.draw_string_outline(font, gs + Vector2(8, 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color.BLACK)
			_canvas.draw_string(font, gs + Vector2(8, 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.89, 0.62))
	for district in DistrictCatalog.get_all():
		var p := DistrictCatalog.map_position(district)
		var screen := _to_screen(p)
		if screen.x < -12.0 or screen.y < -12.0 or screen.x > _canvas.size.x + 12.0 or screen.y > _canvas.size.y + 12.0:
			continue
		var is_selected := str(district.get("id", "")) == str(_selected_district.get("id", ""))
		var radius := 6.0 if is_selected else 2.6
		var tint := Color(1.0, 0.78, 0.27) if is_selected else Color(0.53, 0.80, 0.84, 0.80)
		_canvas.draw_circle(screen, radius, tint)
		if is_selected:
			_canvas.draw_arc(screen, 11.0, 0.0, TAU, 28, Color.WHITE, 1.8, true)
			_canvas.draw_string_outline(font, screen + Vector2(9, -9), str(district.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 3, Color.BLACK)
			_canvas.draw_string(font, screen + Vector2(9, -9), str(district.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		elif _zoom >= _fit_zoom() * 7.0:
			_canvas.draw_string(font, screen + Vector2(4, -5), str(district.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.86, 0.91, 0.90, 0.9))

	# إبراز النتيجة المختارة من البحث
	if not _selected_extra_place.is_empty():
		var es := _to_screen(DistrictCatalog.map_position(_selected_extra_place))
		_canvas.draw_arc(es, 12.0, 0.0, TAU, 28, Color(0.35, 1.0, 0.65), 2.2, true)
		_canvas.draw_string_outline(font, es + Vector2(10, -10), str(_selected_extra_place.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color.BLACK)
		_canvas.draw_string(font, es + Vector2(10, -10), str(_selected_extra_place.get("name_ar", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

	_canvas.draw_string(font, Vector2(18, _canvas.size.y - 18), "المصدر: OSM 2026-12-29 + Open Admin Data • السواحل والطرق والمدن والجزر والبراكين والعقبات", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.TEXT_MUTED)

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
	_national_atlas_mode = false
	_update_atlas_button()
	set_waypoint(target)
	_center = _flat(target)
	_zoom = maxf(_zoom, _fit_zoom() * 3.8)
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
		_zoom = clampf(_zoom, _fit_zoom(), _fit_zoom() * 18.0)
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
	set_waypoint(Vector3(w.x, 0, w.y))
	_canvas.queue_redraw()

func _fit_zoom() -> float:
	if _national_atlas_mode:
		return minf(_canvas.size.x / 1380.0, _canvas.size.y / 680.0)
	return minf(_canvas.size.x, _canvas.size.y) / (WORLD * 2.0 + 120.0)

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
	if _national_atlas_mode:
		_draw_national_atlas()
		return
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.05, 0.07, 0.11, 0.98))
	_world_rect(Vector2.ZERO, Vector2(WORLD, WORLD) * 2.0, Color(0.42, 0.36, 0.26))
	# قلب صنعاء
	_world_rect(Vector2.ZERO, Vector2(360, 360), Color(0.56, 0.48, 0.34))
	# جميع الطرق وخطوط السفر
	for r in RoadBuilder.ROADS:
		var mid: float = (r[2] + r[3]) * 0.5
		var length: float = r[3] - r[2]
		var north_south: bool = r[0] == 0
		var c: Vector2 = Vector2(r[1], mid) if north_south else Vector2(mid, r[1])
		var s: Vector2 = Vector2(maxf(r[4], 10.0), length) if north_south else Vector2(length, maxf(r[4], 10.0))
		_world_rect(c, s, Color(0.22, 0.24, 0.28) if r[4] >= 12.0 else Color(0.16, 0.18, 0.22))
	# مباني المدن الحقيقية
	for hall_node in get_tree().get_nodes_in_group("city_hall"):
		var owner_city := hall_node.get_meta("city") as City
		for at in owner_city.footprints():
			_world_rect(_flat(at), Vector2(14, 14), Color(0.86, 0.80, 0.68))
	# القرى
	for v in YemenWorld.VILLAGES:
		var vp := _to_screen(_flat(v["pos"]))
		_canvas.draw_circle(vp, 6.0, Color(0.32, 0.82, 0.46))
		_text(vp + Vector2(0, -10), str(v["name"]), 13, Color(0.75, 0.98, 0.80))
	# محطات البنزين
	for gs in YemenWorld.GAS_STATIONS:
		var gp := _to_screen(_flat(gs["pos"]))
		_canvas.draw_circle(gp, 6.5, Color(0.95, 0.30, 0.26))
	# جميع السيارات القابلة للركوب
	for car_node in get_tree().get_nodes_in_group("vehicles"):
		var car := car_node as Node3D
		if car != null:
			_canvas.draw_circle(_to_screen(_flat(car.global_position)), 3.2, Color(0.30, 0.72, 1.0))
	# أسماء المدن اليمنية
	_text(_to_screen(Vector2(0, -35)), "صنعاء (الوسطى)", 17, Color(1.0, 0.86, 0.40))
	for yc in YemenWorld.CITIES:
		var cp := _to_screen(_flat(yc["pos"]))
		_canvas.draw_circle(cp, 9.0, yc["tint"])
		_text(cp + Vector2(0, -14), str(yc["name"]), 16, Color.WHITE)
	# خط الوجهة واللاعب
	if player != null and is_instance_valid(player):
		var pp := _to_screen(_flat(player.global_position))
		if has_waypoint:
			var wp := _to_screen(_flat(waypoint))
			_canvas.draw_line(pp, wp, Color(0.2, 0.9, 1.0, 0.8), 2.5)
			_canvas.draw_circle(wp, 8.0, Color(0.2, 0.9, 1.0))
		_canvas.draw_circle(pp, 7.5, Color(1.0, 0.95, 0.20))

func _on_go_here_pressed() -> void:
	var bridge: Node = get_tree().get_first_node_in_group("yemen_world_bridge")
	if bridge != null and bridge.has_method("teleport_to_lat_lon"):
		bridge.call("teleport_to_lat_lon", _go_lat, _go_lon)
		close()

func _hud() -> Node:
	return get_tree().get_first_node_in_group("hud")
