class_name MapScreen
extends CanvasLayer
## خريطة القطاع المحلي داخل اللعبة (4.4×4.4 كم) مع فهرس مرجعي للمحافظات:
## اضغط على الرادار لفتحها، المس لتحديد وجهة، اسحب للتحريك، قرّب بإصبعين، واطّلع على عادات كل مدينة وقرية.

const WORLD := 2200.0
const TAP_SLOP := 16.0
const ProvinceCatalog := preload("res://scripts/world/place_catalog.gd")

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
	_info_title = UITheme.make_label("خريطة القطاع الحالي (4.4×4.4 كم)", 18, UITheme.GOLD)
	iv.add_child(_info_title)
	_info_body = UITheme.make_label("اضغط على أي مدينة أو قرية من القائمة لمعرفة عاداتها وتحديد وجهة السفر.", 14, UITheme.TEXT_MAIN)
	_info_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(_info_body)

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
		_center = _flat(player.global_position)
		_canvas.queue_redraw())
	_button(side, "مسح الوجهة", UITheme.SLATE, clear_waypoint)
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
	set_waypoint(target)
	_center = _flat(target)
	_zoom = maxf(_zoom, _fit_zoom() * 3.8)
	_info_title.text = title
	_info_body.text = body
	_canvas.queue_redraw()

func _button(parent: Node, text: String, color: Color, action: Callable) -> void:
	var b := TapButton.new()
	b.text = text
	b.custom_minimum_size = Vector2(214, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 17)
	UITheme.style_button(b, color, Color(1, 1, 1, 0.28), 12, 1)
	b.pressed.connect(action)
	parent.add_child(b)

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
	_center = _flat(player.global_position)
	_zoom = _fit_zoom() * 1.4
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
		_center = (_center - relative / _zoom).clamp(Vector2(-WORLD, -WORLD), Vector2(WORLD, WORLD))
		_canvas.queue_redraw()

func _tap(pos: Vector2) -> void:
	var w := _center + (pos - _canvas.size * 0.5) / _zoom
	set_waypoint(Vector3(w.x, 0, w.y))
	_canvas.queue_redraw()

func _fit_zoom() -> float:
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

func _hud() -> Node:
	return get_tree().get_first_node_in_group("hud")
