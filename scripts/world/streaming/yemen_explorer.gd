extends Node3D
## وضع استكشاف جغرافي منفصل عن القتال المحلي وLAN. يعتمد على قطاعات OSM وDEM المستوردة.

const PROJECTION := preload("res://scripts/world/streaming/yemen_geo_projection.gd")
const DISTRICTS := preload("res://scripts/world/district_catalog.gd")
const OSM_PLACES := preload("res://scripts/world/streaming/yemen_place_catalog.gd")

var _player: YemenExplorerPlayer
var _streamer: YemenGeoStreamer
var _status_label: Label
var _coords_label: Label
var _search_input: LineEdit
var _empty_data_panel: PanelContainer
var _ui_layer: CanvasLayer
var _ocean_surface: MeshInstance3D
var _update_timer := 0.0
const SANAA_CITY_LAT := 15.3694
const SANAA_CITY_LON := 44.1910

func _ready() -> void:
	_build_environment()
	_build_ocean_surface()
	_player = YemenExplorerPlayer.new()
	_player.position = Vector3(0.0, 3.0, 0.0)
	add_child(_player)
	_streamer = YemenGeoStreamer.new()
	_streamer.configure(_player)
	_streamer.tile_status_changed.connect(_on_tile_status)
	_streamer.initial_tiles_ready.connect(_on_initial_tiles_ready)
	add_child(_streamer)
	_build_ui()
	if not _streamer.has_world_data():
		_ocean_surface.visible = false
		_show_import_notice()
	else:
		_ocean_surface.visible = _streamer.has_terrain_data()
		var start_candidates: Array[Dictionary] = [
			{"lat": SANAA_CITY_LAT, "lon": SANAA_CITY_LON, "name": "صنعاء القديمة"},
			{"lat": 14.798, "lon": 42.955, "name": "مدينة الحديدة"},
			{"lat": 15.21467, "lon": 43.06974, "name": "بلدة الضحي"},
			{"lat": 15.041, "lon": 43.183, "name": "باجل"},
			{"lat": 14.691, "lon": 43.617, "name": "الجبين — ريمة"}
		]
		var started := false
		for candidate in start_candidates:
			var start_xy := PROJECTION.lat_lon_to_xy(float(candidate["lat"]), float(candidate["lon"]))
			if _streamer.has_sector_data_at_world_xy(start_xy):
				_streamer.teleport_to_world_xy(start_xy, 18.0)
				_status_label.text = "البدء من %s — تُحمّل شبكة الطرق والمباني والقرى المتاحة في المصدر." % str(candidate["name"])
				started = true
				break
		if not started:
			_ocean_surface.visible = false
			_add_empty_world_platform()
			_show_coverage_notice("ملفات العالم موجودة، لكن لا توجد بيانات مستوردة حول صنعاء أو الحديدة أو الضحي أو باجل أو الجبين. لم أنقلك إلى منطقة بلا بيانات جغرافية.")

func _process(delta: float) -> void:
	if _player != null and _ui_layer != null and not has_meta("crowd"):
		set_meta("crowd", true)
		_build_crowd_and_car_button()
	_update_timer -= delta
	if _update_timer > 0.0:
		return
	_update_timer = 0.25
	if _ocean_surface != null and _player != null:
		_ocean_surface.position.x = _player.position.x
		_ocean_surface.position.z = _player.position.z
	if _streamer == null or _coords_label == null:
		return
	var world_xy := _streamer.get_current_world_xy()
	var ll := PROJECTION.xy_to_lat_lon(world_xy.x, world_xy.y)
	var nearest := DISTRICTS.find_nearest_to_coordinates(ll.x, ll.y)
	var nearest_name := str(nearest.get("name_ar", "غير محدد"))
	var governorate_name := DISTRICTS.governorate_name(str(nearest.get("governorate_id", "")))
	_coords_label.text = "%.4f, %.4f | أقرب مركز مسجل: %s — %s | قطاعات %d" % [ll.x, ll.y, nearest_name, governorate_name, _streamer.get_loaded_tile_count()]

func _build_environment() -> void:
	var environment := Environment.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.40, 0.74)
	sky_material.sky_horizon_color = Color(0.84, 0.82, 0.76)
	sky_material.ground_horizon_color = Color(0.56, 0.47, 0.36)
	sky_material.ground_bottom_color = Color(0.23, 0.21, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.82, 0.81, 0.77)
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.73, 0.77, 0.78)
	environment.fog_density = 0.0007
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.83)
	sun.light_energy = 1.25
	sun.shadow_enabled = not PerfOptimizer.is_low_end()
	add_child(sun)

func _build_ocean_surface() -> void:
	# سطح البحر عند منسوب الصفر؛ لا يدّعي وجود تضاريس لقاع البحر.
	var ocean := MeshInstance3D.new()
	ocean.name = "SeaLevel_Surface_NotBathymetry"
	var plane := PlaneMesh.new()
	plane.size = Vector2(200000.0, 200000.0)
	ocean.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.025, 0.16, 0.25)
	material.roughness = 0.22
	material.metallic = 0.12
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ocean.material_override = material
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)
	_ocean_surface = ocean

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	_ui_layer = layer
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(root)

	var top := PanelContainer.new()
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.offset_left = 12.0
	top.offset_right = -12.0
	top.offset_top = 10.0
	top.offset_bottom = 122.0
	top.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.04, 0.07, 0.10, 0.93), UITheme.GOLD, 12, 1, 10, 8))
	root.add_child(top)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	top.add_child(rows)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	rows.add_child(head)
	var back := _button("رجوع", UITheme.CRIMSON)
	back.custom_minimum_size = Vector2(92, 44)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	head.add_child(back)
	var title := UITheme.make_label("استكشاف اليمن الجغرافي ثلاثي الأبعاد", 18, UITheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_coords_label = UITheme.make_label("الإحداثيات: صنعاء", 12, UITheme.TEXT_MAIN)
	head.add_child(_coords_label)
	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 8)
	rows.add_child(search_row)
	_search_input = LineEdit.new()
	_search_input.placeholder_text = "ابحث عن محافظة أو مديرية أو قرية مسجلة في OSM…"
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.custom_minimum_size.y = 42
	_search_input.text_submitted.connect(_search_location)
	search_row.add_child(_search_input)
	var search_button := _button("انتقال", UITheme.GOLD_DARK)
	search_button.custom_minimum_size = Vector2(92, 42)
	search_button.pressed.connect(func(): _search_location(_search_input.text))
	search_row.add_child(search_button)

	var status_panel := PanelContainer.new()
	status_panel.anchor_left = 0.0
	status_panel.anchor_right = 1.0
	status_panel.anchor_top = 0.0
	status_panel.offset_left = 12.0
	status_panel.offset_right = -12.0
	status_panel.offset_top = 130.0
	status_panel.offset_bottom = 174.0
	status_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.04, 0.06, 0.08, 0.82), Color(1, 1, 1, 0.10), 8, 1, 8, 4))
	root.add_child(status_panel)
	_status_label = UITheme.make_label("جارٍ تجهيز البيانات الجغرافية…", 12, UITheme.TEXT_MAIN)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_panel.add_child(_status_label)
	var attribution := UITheme.make_label("© OpenStreetMap contributors — بيانات الخرائط وفق ODbL 1.0", 9, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	attribution.anchor_left = 1.0
	attribution.anchor_right = 1.0
	attribution.anchor_top = 1.0
	attribution.anchor_bottom = 1.0
	attribution.offset_left = -310.0
	attribution.offset_right = -12.0
	attribution.offset_top = -88.0
	attribution.offset_bottom = -70.0
	root.add_child(attribution)

	var quick_scroll := ScrollContainer.new()
	quick_scroll.anchor_left = 0.0
	quick_scroll.anchor_right = 1.0
	quick_scroll.anchor_top = 1.0
	quick_scroll.anchor_bottom = 1.0
	quick_scroll.offset_left = 12.0
	quick_scroll.offset_right = -12.0
	quick_scroll.offset_top = -64.0
	quick_scroll.offset_bottom = -12.0
	quick_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	quick_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(quick_scroll)
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 7)
	quick_scroll.add_child(quick)
	var sanaa := _button("صنعاء", UITheme.GOLD)
	sanaa.custom_minimum_size.x = 112.0
	sanaa.pressed.connect(func(): _teleport_to_coordinates(SANAA_CITY_LAT, SANAA_CITY_LON, "صنعاء القديمة"))
	quick.add_child(sanaa)
	var hodeidah := _button("الحديدة", UITheme.BLUE)
	hodeidah.custom_minimum_size.x = 112.0
	hodeidah.pressed.connect(func(): _teleport_to_coordinates(14.798, 42.955, "مدينة الحديدة"))
	quick.add_child(hodeidah)
	var ad_dahi := _button("الضحي", UITheme.BLUE)
	ad_dahi.custom_minimum_size.x = 112.0
	ad_dahi.pressed.connect(func(): _teleport_to_coordinates(15.21467, 43.06974, "بلدة الضحي"))
	quick.add_child(ad_dahi)
	var bajil := _button("باجل", UITheme.BLUE)
	bajil.custom_minimum_size.x = 112.0
	bajil.pressed.connect(func(): _teleport_to_coordinates(15.041, 43.183, "باجل"))
	quick.add_child(bajil)
	var raymah := _button("الجبين — ريمة", UITheme.BLUE)
	raymah.custom_minimum_size.x = 130.0
	raymah.pressed.connect(func(): _teleport_to_place("YE3103"))
	quick.add_child(raymah)
	var extra_spots: Array[Dictionary] = [
		{"label": "باب اليمن", "lat": 15.3510, "lon": 44.2146, "name": "باب اليمن — صنعاء القديمة", "color": UITheme.GOLD_DARK},
		{"label": "سوق الملح", "lat": 15.3535, "lon": 44.2122, "name": "سوق الملح — صنعاء القديمة", "color": UITheme.GOLD_DARK},
		{"label": "الجامع الكبير", "lat": 15.3536, "lon": 44.2116, "name": "الجامع الكبير — صنعاء", "color": UITheme.GOLD_DARK},
		{"label": "شارع الزبيري", "lat": 15.3490, "lon": 44.1980, "name": "شارع الزبيري — صنعاء", "color": UITheme.GOLD_DARK},
		{"label": "شارع حدة", "lat": 15.3240, "lon": 44.1850, "name": "شارع حدة — صنعاء", "color": UITheme.GOLD_DARK},
		{"label": "عمران", "lat": 15.6594, "lon": 43.9439, "name": "مدينة عمران", "color": UITheme.SLATE},
		{"label": "حجة", "lat": 15.6943, "lon": 43.6058, "name": "مدينة حجة", "color": UITheme.SLATE},
		{"label": "صعدة", "lat": 16.9402, "lon": 43.7639, "name": "مدينة صعدة", "color": UITheme.SLATE},
		{"label": "ذمار", "lat": 14.5427, "lon": 44.4051, "name": "مدينة ذمار", "color": UITheme.SLATE},
		{"label": "إب", "lat": 13.9667, "lon": 44.1833, "name": "مدينة إب", "color": UITheme.SLATE},
		{"label": "تعز", "lat": 13.5789, "lon": 44.0219, "name": "مدينة تعز", "color": UITheme.SLATE},
		{"label": "عدن", "lat": 12.7855, "lon": 45.0187, "name": "مدينة عدن", "color": UITheme.SLATE},
		{"label": "مأرب", "lat": 15.4620, "lon": 45.3258, "name": "مدينة مأرب", "color": UITheme.SLATE},
		{"label": "المكلا", "lat": 14.5425, "lon": 49.1242, "name": "مدينة المكلا — حضرموت", "color": UITheme.SLATE},
	]
	for spot in extra_spots:
		var sbtn := _button(str(spot["label"]), spot["color"] as Color)
		sbtn.custom_minimum_size.x = 118.0
		var slat := float(spot["lat"])
		var slon := float(spot["lon"])
		var sname := str(spot["name"])
		sbtn.pressed.connect(func(): _teleport_to_coordinates(slat, slon, sname))
		quick.add_child(sbtn)

	var move_panel := PanelContainer.new()
	move_panel.anchor_left = 0.0
	move_panel.anchor_top = 1.0
	move_panel.anchor_bottom = 1.0
	move_panel.offset_left = 12.0
	move_panel.offset_top = -248.0
	move_panel.offset_bottom = -72.0
	move_panel.custom_minimum_size = Vector2(170, 174)
	move_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.03, 0.05, 0.08, 0.7), Color(1, 1, 1, 0.16), 12, 1, 6, 6))
	root.add_child(move_panel)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	move_panel.add_child(grid)
	_add_spacer_cell(grid)
	_add_hold_button(grid, "▲", "forward")
	_add_spacer_cell(grid)
	_add_hold_button(grid, "◀", "left")
	_add_hold_button(grid, "▼", "back")
	_add_hold_button(grid, "▶", "right")
	var sprint := _button("ركض", UITheme.GOLD_DARK)
	sprint.custom_minimum_size = Vector2(150, 44)
	sprint.button_down.connect(func(): _player.set_sprinting(true))
	sprint.button_up.connect(func(): _player.set_sprinting(false))
	grid.add_child(sprint)

func _button(caption: String, color: Color) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(78, 46)
	button.add_theme_font_size_override("font_size", 14)
	UITheme.style_button(button, color, Color(1, 1, 1, 0.16), 8, 1)
	return button

func _add_spacer_cell(grid: GridContainer) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(42, 42)
	grid.add_child(spacer)

func _add_hold_button(grid: GridContainer, caption: String, direction: String) -> void:
	var button := _button(caption, UITheme.SLATE)
	button.custom_minimum_size = Vector2(48, 48)
	button.button_down.connect(_player.set_move_button.bind(direction, true))
	button.button_up.connect(_player.set_move_button.bind(direction, false))
	grid.add_child(button)

func _build_crowd_and_car_button() -> void:
	var crowd = preload("res://scripts/world/streaming/yemen_crowd.gd").new()
	crowd.player = _player
	add_child(crowd)
	var button := _button("اركب / انزل", UITheme.SLATE)
	_ui_layer.add_child(button)
	button.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	button.position += Vector2(-150, 0)
	button.custom_minimum_size = Vector2(130, 56)
	button.pressed.connect(_player.toggle_car)

func _show_import_notice() -> void:
	var layer := _ui_layer
	if layer == null:
		return
	_add_empty_world_platform()
	_empty_data_panel = PanelContainer.new()
	_empty_data_panel.anchor_left = 0.18
	_empty_data_panel.anchor_right = 0.82
	_empty_data_panel.anchor_top = 0.34
	_empty_data_panel.anchor_bottom = 0.70
	_empty_data_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.07, 0.08, 0.10, 0.96), UITheme.GOLD, 14, 2, 14, 12))
	layer.add_child(_empty_data_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_empty_data_panel.add_child(box)
	box.add_child(UITheme.make_label("بيانات اليمن ثلاثية الأبعاد غير مستوردة", 19, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var description := UITheme.make_label("المشروع يحتوي الآن على محرك القطاعات، لكنه يحتاج ملفات OSM للطرق والمباني وملفات Copernicus DEM للارتفاعات. شغّل أدوات الاستيراد المرفقة على كمبيوتر ثم أعد فتح اللعبة. لن نعرض شوارع أو منازل متخيلة على أنها تصوير حقيقي.", 14, UITheme.TEXT_MAIN)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(description)
	box.add_child(UITheme.make_label("نقطة البداية: صنعاء القديمة — 15.3694°N, 44.1910°E", 12, UITheme.TEXT_MUTED))

func _show_coverage_notice(message: String) -> void:
	if _ui_layer == null:
		return
	_empty_data_panel = PanelContainer.new()
	_empty_data_panel.anchor_left = 0.18
	_empty_data_panel.anchor_right = 0.82
	_empty_data_panel.anchor_top = 0.34
	_empty_data_panel.anchor_bottom = 0.66
	_empty_data_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.07, 0.08, 0.10, 0.96), UITheme.GOLD, 14, 2, 14, 12))
	_ui_layer.add_child(_empty_data_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_empty_data_panel.add_child(box)
	box.add_child(UITheme.make_label("لا توجد تغطية جغرافية في نقطة البداية", 18, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var label := UITheme.make_label(message, 14, UITheme.TEXT_MAIN)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label)

func _add_empty_world_platform() -> void:
	# منصة اختبار محايدة فقط؛ لا تمثل تضاريس صنعاء أو أي منطقة يمنية.
	var body := StaticBody3D.new()
	body.name = "WaitingPlatform_NotGeographicTerrain"
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(220.0, 1.0, 220.0)
	shape_node.shape = shape
	shape_node.position.y = -0.5
	body.add_child(shape_node)
	var mesh_node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	mesh_node.mesh = mesh
	mesh_node.position.y = -0.5
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.24, 0.25, 0.25)
	mesh_node.material_override = material
	body.add_child(mesh_node)
	add_child(body)

func _on_tile_status(message: String) -> void:
	if _status_label != null:
		_status_label.text = message

func _on_initial_tiles_ready() -> void:
	if _streamer != null and _streamer.has_world_data():
		var world_xy := _streamer.get_current_world_xy()
		var height := _streamer.get_ground_height(world_xy)
		_player.global_position.y = height + 2.0
		if _empty_data_panel != null:
			_empty_data_panel.queue_free()
			_empty_data_panel = null

func _search_location(query: String) -> void:
	var normalized := query.strip_edges().to_lower()
	if normalized in ["صنعاء", "مدينة صنعاء", "صنعاء القديمة", "العاصمة", "sanaa", "sana'a", "san'a"]:
		_teleport_to_coordinates(SANAA_CITY_LAT, SANAA_CITY_LON, "صنعاء القديمة")
		return
	if normalized in ["باب اليمن", "bab al-yemen", "bab al yemen"]:
		_teleport_to_coordinates(15.3510, 44.2146, "باب اليمن — صنعاء القديمة")
		return
	if normalized in ["سوق الملح", "souq al milh", "suq al-milh"]:
		_teleport_to_coordinates(15.3535, 44.2122, "سوق الملح — صنعاء القديمة")
		return
	if normalized in ["الجامع الكبير", "great mosque"]:
		_teleport_to_coordinates(15.3536, 44.2116, "الجامع الكبير — صنعاء")
		return
	if normalized in ["سوق حجر", "حجر", "hajar"]:
		_teleport_to_coordinates(15.3550, 44.2050, "منطقة حجر — صنعاء")
		return
	if normalized in ["شارع الزبيري", "الزبيري", "zubairi"]:
		_teleport_to_coordinates(15.3490, 44.1980, "شارع الزبيري — صنعاء")
		return
	if normalized in ["شارع حدة", "حدة", "hadda"]:
		_teleport_to_coordinates(15.3240, 44.1850, "شارع حدة — صنعاء")
		return
	if normalized in ["الحديدة", "مدينة الحديدة", "hodeidah", "hudaydah", "al hudaydah"]:
		_teleport_to_coordinates(14.798, 42.955, "مدينة الحديدة")
		return
	if normalized in ["الضحي", "الضحى", "بلدة الضحي", "ad dahi", "ad-dahi", "al dahi"]:
		_teleport_to_coordinates(15.21467, 43.06974, "بلدة الضحي")
		return
	var district := DISTRICTS.find_by_name(query)
	if not district.is_empty():
		_teleport_to_coordinates(float(district.get("lat", 15.3694)), float(district.get("lon", 44.1910)), str(district.get("name_ar", query)))
		return
	var mapped_place := OSM_PLACES.find_by_name(query)
	if not mapped_place.is_empty():
		_teleport_to_coordinates(float(mapped_place.get("lat", 15.3694)), float(mapped_place.get("lon", 44.1910)), str(mapped_place.get("name", query)))
		return
	var governorate := DISTRICTS.find_governorate_by_name(query)
	if not governorate.is_empty():
		_teleport_to_coordinates(float(governorate.get("lat", 15.3694)), float(governorate.get("lon", 44.1910)), str(governorate.get("name_ar", query)))
		return
	if _status_label != null:
		_status_label.text = "لم أجد الاسم في سجل المديريات أو أسماء المستوطنات المستوردة من OSM. جرّب اسمًا آخر أو تهجئة عربية/إنجليزية."

func _teleport_to_place(district_id: String) -> void:
	var district := DISTRICTS.find_by_id(district_id)
	if district.is_empty():
		_status_label.text = "الموقع غير موجود في سجل المراكز الإدارية."
		return
	_teleport_to_coordinates(float(district.get("lat", 15.3694)), float(district.get("lon", 44.1910)), str(district.get("name_ar", district_id)))

func _teleport_to_coordinates(lat: float, lon: float, display_name: String) -> void:
	var xy := PROJECTION.lat_lon_to_xy(lat, lon)
	if not _streamer.has_sector_data_at_world_xy(xy):
		_status_label.text = "لا يمكن الانتقال إلى %s: لا توجد بلاطة OSM أو DEM مستوردة عند هذه النقطة. لا أعرض أرضًا مخترعة مكان البيانات المفقودة." % display_name
		return
	_streamer.teleport_to_world_xy(xy, 8.0)
	if _status_label != null:
		_status_label.text = "الوجهة: %s — جارٍ تحميل القطاعات والطرق المسجلة. علامة المركز الإداري مرجعية وليست حدودًا رسمية أو عنوان منزل." % display_name
