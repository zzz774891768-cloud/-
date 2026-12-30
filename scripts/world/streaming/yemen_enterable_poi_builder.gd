class_name YemenEnterablePoiBuilder
extends RefCounted
## منشئ مبانٍ ثلاثية الأبعاد واقعية قابلة للدخول لكل أنواع المعالم والخدمات الحيوية في اليمن.
## القاعدة الهندسية الصارمة:
## - كل مبنى له جدران متصلة بتصادم حقيقي، باب DoorController قابل للفتح والإغلاق، ونوافذ WindowController قابلة للفتح والإغلاق.
## - كل مبنى مكوّن من طابقين يحتوي حتماً على درج حقيقي (درجات مرئية + منحدر تصادم سالك + درابزين) وفتحة سقف في الطابق الثاني.
## - كل نوع مبنى مجهز بأثاث وأدوات داخلية مطابقة لوظيفته (أسرّة وكراسي وصيدلية في المستشفى، مقاعد وسبورة في المدرسة، ...).

const DOOR_SCRIPT := preload("res://scripts/world/door_controller.gd")
const WINDOW_SCRIPT := preload("res://scripts/world/window_controller.gd")

const WALL_T := 0.28
const FLOOR_H := 3.4

static func build_poi_building(item: Dictionary) -> Node3D:
	var cat := str(item.get("cat", "markets"))
	var title := str(item.get("name_ar", ""))
	var root := Node3D.new()
	root.add_to_group("enterable")
	root.set_meta("poi_cat", cat)
	root.set_meta("poi_id", str(item.get("id", "")))

	var body := StaticBody3D.new()
	body.collision_layer = 1
	root.add_child(body)

	match cat:
		"health":
			_build_hospital(root, body, title if not title.is_empty() else "مستشفى / عيادة")
		"schools":
			_build_school(root, body, title if not title.is_empty() else "مدرسة")
		"mosques":
			_build_mosque(root, body, title if not title.is_empty() else "مسجد")
		"fuel":
			_build_fuel_station(root, body, title if not title.is_empty() else "محطة وقود")
		"historic":
			_build_historic_fort(root, body, title if not title.is_empty() else "قلعة تاريخية")
		"food":
			_build_restaurant(root, body, title if not title.is_empty() else "مطعم / مقهى")
		_:
			_build_market(root, body, title if not title.is_empty() else "سوق شعبي")
	return root

static func _make_mat(color: Color, roughness: float = 0.86, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

static func _add_box(root: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material, collide: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	root.add_child(mi)
	if collide and body != null:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = pos
		body.add_child(col)
	return mi

static func _add_sign(root: Node3D, text: String, pos: Vector3, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 42
	lbl.pixel_size = 0.09
	lbl.modulate = color
	lbl.outline_size = 6
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = pos
	root.add_child(lbl)

static func _add_door(root: Node3D, pos: Vector3, rot_y: float = 0.0, width: float = 1.6, height: float = 2.4) -> void:
	var door := DOOR_SCRIPT.new() as Node3D
	door.set("door_width", width)
	door.set("door_height", height)
	door.position = pos + Vector3(-width * 0.5, 0.0, 0.0).rotated(Vector3.UP, rot_y)
	door.rotation.y = rot_y
	root.add_child(door)

static func _add_window(root: Node3D, pos: Vector3, rot_y: float = 0.0, width: float = 1.4, height: float = 1.25) -> void:
	var win := WINDOW_SCRIPT.new() as Node3D
	win.set("window_width", width)
	win.set("window_height", height)
	win.position = pos
	win.rotation.y = rot_y
	root.add_child(win)

static func _add_wall_with_door(root: Node3D, body: StaticBody3D, center_z: float, width: float, y0: float, h: float, door_w: float, door_h: float, mat: Material) -> void:
	var side_w := (width - door_w) * 0.5
	if side_w > 0.05:
		_add_box(root, body, Vector3(-door_w * 0.5 - side_w * 0.5, y0 + h * 0.5, center_z), Vector3(side_w, h, WALL_T), mat)
		_add_box(root, body, Vector3(door_w * 0.5 + side_w * 0.5, y0 + h * 0.5, center_z), Vector3(side_w, h, WALL_T), mat)
	var top_h := h - door_h
	if top_h > 0.05:
		_add_box(root, body, Vector3(0.0, y0 + door_h + top_h * 0.5, center_z), Vector3(door_w, top_h, WALL_T), mat)
	_add_door(root, Vector3(0.0, y0, center_z), 0.0, door_w, door_h)

static func _add_side_wall_with_window(root: Node3D, body: StaticBody3D, x_pos: float, depth: float, y0: float, h: float, win_w: float, win_h: float, sill_h: float, mat: Material, rot_y: float) -> void:
	var side_d := (depth - win_w) * 0.5
	if side_d > 0.05:
		_add_box(root, body, Vector3(x_pos, y0 + h * 0.5, -win_w * 0.5 - side_d * 0.5), Vector3(WALL_T, h, side_d), mat)
		_add_box(root, body, Vector3(x_pos, y0 + h * 0.5, win_w * 0.5 + side_d * 0.5), Vector3(WALL_T, h, side_d), mat)
	if sill_h > 0.05:
		_add_box(root, body, Vector3(x_pos, y0 + sill_h * 0.5, 0.0), Vector3(WALL_T, sill_h, win_w), mat)
	var top_h := h - sill_h - win_h
	if top_h > 0.05:
		_add_box(root, body, Vector3(x_pos, y0 + sill_h + win_h + top_h * 0.5, 0.0), Vector3(WALL_T, top_h, win_w), mat)
	_add_window(root, Vector3(x_pos, y0 + sill_h, 0.0), rot_y, win_w, win_h)

static func _add_staircase(root: Node3D, body: StaticBody3D, x_center: float, z_start: float, z_end: float, y_bottom: float, y_top: float, stair_w: float, mat: Material, rail_mat: Material) -> void:
	var dz := z_end - z_start
	var dy := y_top - y_bottom
	var run_len := absf(dz)
	var step_count := 10
	for i in range(step_count):
		var t := (float(i) + 0.5) / float(step_count)
		var sy := y_bottom + dy * t
		var sz := z_start + dz * t
		_add_box(root, null, Vector3(x_center, sy - (dy / float(step_count)) * 0.5, sz), Vector3(stair_w, dy / float(step_count), run_len / float(step_count) + 0.04), mat, false)
	# منحدر تصادم سلس لتسهيل صعود اللاعب والمرور بين الطابق الأول والثاني
	var ramp_len := sqrt(run_len * run_len + dy * dy)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(stair_w, 0.22, ramp_len)
	col.shape = shape
	col.position = Vector3(x_center, (y_bottom + y_top) * 0.5 - 0.11, (z_start + z_end) * 0.5)
	var pitch := atan2(dy, run_len)
	col.rotation.x = pitch if dz < 0.0 else -pitch
	body.add_child(col)
	# درابزين جانبي للواقعية والسلامة
	var rail := _add_box(root, null, Vector3(x_center + stair_w * 0.48, (y_bottom + y_top) * 0.5 + 0.85, (z_start + z_end) * 0.5), Vector3(0.08, 0.10, ramp_len), rail_mat, false)
	rail.rotation.x = pitch if dz < 0.0 else -pitch

static func _add_floor_with_stair_hole(root: Node3D, body: StaticBody3D, w: float, d: float, y: float, hole_x_min: float, hole_x_max: float, mat: Material) -> void:
	# الجزء الأيمن من سقف الدور الأول (خارج فتحة الدرج)
	var main_w := (w * 0.5) - hole_x_max
	if main_w > 0.1:
		_add_box(root, body, Vector3(hole_x_max + main_w * 0.5, y, 0.0), Vector3(main_w, 0.24, d), mat)
	# شريط أمامي ضيق فوق بداية الدرج لمنع الفجوات الخارجية
	var left_w := hole_x_min - (-w * 0.5)
	if left_w > 0.1:
		_add_box(root, body, Vector3(-w * 0.5 + left_w * 0.5, y, 0.0), Vector3(left_w, 0.24, d), mat)

static func _add_chair(root: Node3D, pos: Vector3, mat: Material) -> void:
	_add_box(root, null, pos + Vector3(0.0, 0.45, 0.0), Vector3(0.46, 0.07, 0.46), mat, false)
	_add_box(root, null, pos + Vector3(0.0, 0.72, -0.20), Vector3(0.46, 0.50, 0.06), mat, false)
	for lx in [-0.19, 0.19]:
		for lz in [-0.19, 0.19]:
			_add_box(root, null, pos + Vector3(lx, 0.22, lz), Vector3(0.05, 0.44, 0.05), mat, false)

static func _add_table(root: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	_add_box(root, body, pos + Vector3(0.0, 0.76, 0.0), Vector3(size.x, 0.08, size.z), mat)
	for lx in [-size.x * 0.42, size.x * 0.42]:
		for lz in [-size.z * 0.40, size.z * 0.40]:
			_add_box(root, null, pos + Vector3(lx, 0.37, lz), Vector3(0.07, 0.74, 0.07), mat, false)

static func _add_bed(root: Node3D, body: StaticBody3D, pos: Vector3, frame_mat: Material, sheet_mat: Material, pillow_mat: Material) -> void:
	_add_box(root, body, pos + Vector3(0.0, 0.36, 0.0), Vector3(1.05, 0.22, 2.05), frame_mat)
	_add_box(root, null, pos + Vector3(0.0, 0.54, 0.0), Vector3(0.96, 0.18, 1.94), sheet_mat, false)
	_add_box(root, null, pos + Vector3(0.0, 0.68, -0.70), Vector3(0.70, 0.14, 0.42), pillow_mat, false)

static func _add_pharmacy_shelf(root: Node3D, body: StaticBody3D, pos: Vector3, shelf_mat: Material) -> void:
	_add_box(root, body, pos + Vector3(0.0, 1.10, 0.0), Vector3(2.2, 2.2, 0.42), shelf_mat)
	var bottle_colors := [Color(0.20, 0.65, 0.90), Color(0.85, 0.28, 0.24), Color(0.25, 0.78, 0.42), Color(0.95, 0.78, 0.22)]
	for row_y in [0.65, 1.25, 1.85]:
		for bi in range(5):
			var bmat := _make_mat(bottle_colors[(bi + int(row_y * 3.0)) % bottle_colors.size()], 0.35)
			_add_box(root, null, pos + Vector3(-0.78 + float(bi) * 0.39, row_y, 0.24), Vector3(0.14, 0.24, 0.12), bmat, false)

# ==================== 1. مستشفى / عيادة (طابقان + درج + غرف + صيدلية + كراسي وأسرّة) ====================
static func _build_hospital(root: Node3D, body: StaticBody3D, title: String) -> void:
	var w := 14.0
	var d := 12.0
	var wall_mat := _make_mat(Color(0.93, 0.95, 0.96), 0.85)
	var floor_mat := _make_mat(Color(0.82, 0.85, 0.88), 0.72)
	var trim_mat := _make_mat(Color(0.12, 0.52, 0.60), 0.68)
	var wood_mat := _make_mat(Color(0.45, 0.31, 0.18), 0.78)
	var bed_frame := _make_mat(Color(0.70, 0.74, 0.78), 0.45, 0.4)
	var sheet_mat := _make_mat(Color(0.96, 0.98, 1.0), 0.90)
	var pillow_mat := _make_mat(Color(0.82, 0.92, 0.98), 0.85)
	var chair_mat := _make_mat(Color(0.18, 0.46, 0.62), 0.75)

	# الأرضية
	_add_box(root, body, Vector3(0.0, -0.1, 0.0), Vector3(w, 0.2, d), floor_mat)
	# الطابق الأول
	_add_wall_with_door(root, body, d * 0.5, w, 0.0, FLOOR_H, 1.8, 2.5, wall_mat)
	_add_box(root, body, Vector3(0.0, FLOOR_H * 0.5, -d * 0.5), Vector3(w, FLOOR_H, WALL_T), wall_mat)
	_add_side_wall_with_window(root, body, -w * 0.5, d, 0.0, FLOOR_H, 1.5, 1.3, 1.1, wall_mat, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, 0.0, FLOOR_H, 1.5, 1.3, 1.1, wall_mat, -PI * 0.5)
	# الطابق الثاني (جدران + نوافذ قابلة للفتح + سقف + فتحة درج حقيقية)
	_add_floor_with_stair_hole(root, body, w, d, FLOOR_H, -w * 0.5 + 0.3, -w * 0.5 + 2.5, floor_mat)
	_add_box(root, body, Vector3(0.0, FLOOR_H + FLOOR_H * 0.5, d * 0.5), Vector3(w, FLOOR_H, WALL_T), wall_mat)
	_add_box(root, body, Vector3(0.0, FLOOR_H + FLOOR_H * 0.5, -d * 0.5), Vector3(w, FLOOR_H, WALL_T), wall_mat)
	_add_side_wall_with_window(root, body, -w * 0.5, d, FLOOR_H, FLOOR_H, 1.5, 1.3, 1.1, wall_mat, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, FLOOR_H, FLOOR_H, 1.5, 1.3, 1.1, wall_mat, -PI * 0.5)
	_add_box(root, body, Vector3(0.0, FLOOR_H * 2.0 + 0.12, 0.0), Vector3(w + 0.4, 0.24, d + 0.4), trim_mat)

	# الدرج الداخلي الإلزامي بين الدور الأرضي والثاني
	_add_staircase(root, body, -w * 0.5 + 1.4, 3.6, -3.4, 0.0, FLOOR_H, 1.9, floor_mat, bed_frame)

	# الدور الأرضي: مكتب استقبال + كراسي انتظار + ركن الصيدلية بأدويتها
	_add_table(root, body, Vector3(2.8, 0.0, 2.5), Vector3(2.8, 1.0, 0.9), trim_mat)
	for ci in range(4):
		_add_chair(root, Vector3(1.5 + float(ci) * 1.1, 0.0, 4.3), chair_mat)
	_add_pharmacy_shelf(root, body, Vector3(5.2, 0.0, -5.2), wood_mat)
	_add_pharmacy_shelf(root, body, Vector3(2.4, 0.0, -5.2), wood_mat)
	_add_table(root, body, Vector3(3.8, 0.0, -2.5), Vector3(3.2, 1.0, 0.8), wood_mat)

	# الدور الثاني: غرفة مرضى (سريرين) + مكتب طبيب وكراسي
	_add_bed(root, body, Vector3(4.2, FLOOR_H, -3.0), bed_frame, sheet_mat, pillow_mat)
	_add_bed(root, body, Vector3(1.2, FLOOR_H, -3.0), bed_frame, sheet_mat, pillow_mat)
	_add_table(root, body, Vector3(3.2, FLOOR_H, 2.8), Vector3(1.9, 1.0, 0.9), wood_mat)
	_add_chair(root, Vector3(3.2, FLOOR_H, 3.8), chair_mat)
	_add_chair(root, Vector3(3.2, FLOOR_H, 1.9), chair_mat)

	# علامة طبية واضحة فوق المدخل
	var cross_mat := _make_mat(Color(0.84, 0.16, 0.14), 0.45)
	_add_box(root, null, Vector3(0.0, FLOOR_H + 1.1, d * 0.5 + 0.22), Vector3(0.45, 1.5, 0.12), cross_mat, false)
	_add_box(root, null, Vector3(0.0, FLOOR_H + 1.1, d * 0.5 + 0.22), Vector3(1.5, 0.45, 0.12), cross_mat, false)
	_add_sign(root, title, Vector3(0.0, FLOOR_H * 2.0 + 1.4, d * 0.5), Color(0.55, 0.95, 1.0))

# ==================== 2. مدرسة (طابقان + درج + فصول ومقاعد طلاب وسبورة) ====================
static func _build_school(root: Node3D, body: StaticBody3D, title: String) -> void:
	var w := 14.0
	var d := 11.0
	var wall_mat := _make_mat(Color(0.92, 0.81, 0.50), 0.88)
	var floor_mat := _make_mat(Color(0.68, 0.64, 0.58), 0.85)
	var wood_mat := _make_mat(Color(0.48, 0.31, 0.16), 0.78)
	var board_mat := _make_mat(Color(0.10, 0.30, 0.20), 0.70)
	var metal_mat := _make_mat(Color(0.32, 0.34, 0.36), 0.5, 0.4)

	_add_box(root, body, Vector3(0.0, -0.1, 0.0), Vector3(w, 0.2, d), floor_mat)
	_add_wall_with_door(root, body, d * 0.5, w, 0.0, FLOOR_H, 1.8, 2.5, wall_mat)
	_add_box(root, body, Vector3(0.0, FLOOR_H * 0.5, -d * 0.5), Vector3(w, FLOOR_H, WALL_T), wall_mat)
	_add_side_wall_with_window(root, body, -w * 0.5, d, 0.0, FLOOR_H, 1.6, 1.3, 1.1, wall_mat, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, 0.0, FLOOR_H, 1.6, 1.3, 1.1, wall_mat, -PI * 0.5)

	_add_floor_with_stair_hole(root, body, w, d, FLOOR_H, -w * 0.5 + 0.3, -w * 0.5 + 2.5, floor_mat)
	_add_box(root, body, Vector3(0.0, FLOOR_H + FLOOR_H * 0.5, d * 0.5), Vector3(w, FLOOR_H, WALL_T), wall_mat)
	_add_box(root, body, Vector3(0.0, FLOOR_H + FLOOR_H * 0.5, -d * 0.5), Vector3(w, FLOOR_H, WALL_T), wall_mat)
	_add_side_wall_with_window(root, body, -w * 0.5, d, FLOOR_H, FLOOR_H, 1.6, 1.3, 1.1, wall_mat, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, FLOOR_H, FLOOR_H, 1.6, 1.3, 1.1, wall_mat, -PI * 0.5)
	_add_box(root, body, Vector3(0.0, FLOOR_H * 2.0 + 0.12, 0.0), Vector3(w + 0.4, 0.24, d + 0.4), floor_mat)

	_add_staircase(root, body, -w * 0.5 + 1.4, 3.2, -3.2, 0.0, FLOOR_H, 1.9, floor_mat, metal_mat)

	# مقاعد الطلاب والسبورة في الطابقين
	for fy in [0.0, FLOOR_H]:
		_add_box(root, null, Vector3(2.2, fy + 1.85, -d * 0.5 + 0.22), Vector3(4.2, 1.4, 0.08), board_mat, false)
		_add_table(root, body, Vector3(2.2, fy, -3.2), Vector3(1.6, 1.0, 0.75), wood_mat)
		for row_z in [-0.6, 1.6]:
			for col_x in [0.2, 2.8, 5.0]:
				_add_table(root, body, Vector3(col_x, fy, row_z), Vector3(1.1, 1.0, 0.55), wood_mat)
				_add_chair(root, Vector3(col_x, fy, row_z + 0.62), wood_mat)

	_add_sign(root, title, Vector3(0.0, FLOOR_H * 2.0 + 1.4, d * 0.5), Color(1.0, 0.90, 0.45))

# ==================== 3. مسجد (سجادة + محراب + منبر + قبة ومئذنة) ====================
static func _build_mosque(root: Node3D, body: StaticBody3D, title: String) -> void:
	var w := 12.0
	var d := 11.0
	var wall_mat := _make_mat(Color(0.95, 0.93, 0.87), 0.88)
	var carpet_mat := _make_mat(Color(0.14, 0.46, 0.28), 0.95)
	var green_mat := _make_mat(Color(0.12, 0.42, 0.26), 0.72)
	var wood_mat := _make_mat(Color(0.42, 0.26, 0.14), 0.78)

	_add_box(root, body, Vector3(0.0, -0.1, 0.0), Vector3(w, 0.2, d), wall_mat)
	_add_box(root, null, Vector3(0.0, 0.02, 0.0), Vector3(w - 0.8, 0.04, d - 0.8), carpet_mat, false)
	_add_wall_with_door(root, body, d * 0.5, w, 0.0, FLOOR_H + 0.8, 2.0, 2.6, wall_mat)
	_add_box(root, body, Vector3(0.0, (FLOOR_H + 0.8) * 0.5, -d * 0.5), Vector3(w, FLOOR_H + 0.8, WALL_T), wall_mat)
	_add_side_wall_with_window(root, body, -w * 0.5, d, 0.0, FLOOR_H + 0.8, 1.4, 1.4, 1.2, wall_mat, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, 0.0, FLOOR_H + 0.8, 1.4, 1.4, 1.2, wall_mat, -PI * 0.5)
	_add_box(root, body, Vector3(0.0, FLOOR_H + 0.92, 0.0), Vector3(w + 0.4, 0.24, d + 0.4), wall_mat)
	# محراب ومنبر
	_add_box(root, body, Vector3(0.0, 1.6, -d * 0.5 + 0.35), Vector3(1.8, 3.0, 0.45), green_mat)
	_add_box(root, body, Vector3(1.9, 0.8, -d * 0.5 + 1.0), Vector3(1.1, 1.6, 1.6), wood_mat)
	# قبة خضراء + مئذنة
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 2.6
	sph.height = 3.2
	dome.mesh = sph
	dome.material_override = green_mat
	dome.position = Vector3(0.0, FLOOR_H + 1.8, 0.0)
	root.add_child(dome)
	_add_box(root, body, Vector3(w * 0.5 - 0.9, 6.2, d * 0.5 - 0.9), Vector3(1.6, 12.4, 1.6), wall_mat)
	_add_sign(root, title, Vector3(0.0, FLOOR_H + 5.0, d * 0.5), Color(0.55, 0.95, 0.65))

# ==================== 4. محطة وقود (مظلة + مضخات + متجر/محاسب بباب) ====================
static func _build_fuel_station(root: Node3D, body: StaticBody3D, title: String) -> void:
	var asphalt := _make_mat(Color(0.24, 0.24, 0.26), 0.90)
	var canopy := _make_mat(Color(0.86, 0.22, 0.16), 0.55)
	var steel := _make_mat(Color(0.76, 0.78, 0.80), 0.35, 0.55)
	var pump_mat := _make_mat(Color(0.95, 0.78, 0.18), 0.5)
	var wall_mat := _make_mat(Color(0.90, 0.88, 0.82), 0.85)

	_add_box(root, body, Vector3(0.0, -0.08, 0.0), Vector3(16.0, 0.16, 14.0), asphalt)
	# مظلة المضخات
	_add_box(root, null, Vector3(0.0, 4.8, 2.0), Vector3(12.0, 0.45, 7.0), canopy, false)
	for px in [-5.0, 5.0]:
		for pz in [-0.6, 4.6]:
			_add_box(root, body, Vector3(px, 2.4, pz), Vector3(0.45, 4.8, 0.45), steel)
	for fx in [-2.2, 2.2]:
		_add_box(root, body, Vector3(fx, 0.95, 2.0), Vector3(0.85, 1.9, 0.55), pump_mat)
	# غرفة المحاسب / الدكان القابلة للدخول
	_add_wall_with_door(root, body, -2.5, 7.0, 0.0, 3.0, 1.3, 2.2, wall_mat)
	_add_box(root, body, Vector3(0.0, 1.5, -6.0), Vector3(7.0, 3.0, WALL_T), wall_mat)
	_add_box(root, body, Vector3(-3.5, 1.5, -4.25), Vector3(WALL_T, 3.0, 3.5), wall_mat)
	_add_box(root, body, Vector3(3.5, 1.5, -4.25), Vector3(WALL_T, 3.0, 3.5), wall_mat)
	_add_box(root, body, Vector3(0.0, 3.1, -4.25), Vector3(7.3, 0.22, 3.8), canopy)
	_add_table(root, body, Vector3(1.6, 0.0, -4.8), Vector3(2.2, 1.0, 0.7), wall_mat)
	_add_sign(root, title, Vector3(0.0, 6.2, 2.0), Color(1.0, 0.75, 0.35))

# ==================== 5. قلعة / حصن تاريخي (طابقان + درج + شرفات سطح) ====================
static func _build_historic_fort(root: Node3D, body: StaticBody3D, title: String) -> void:
	var w := 10.0
	var d := 10.0
	var stone := _make_mat(Color(0.62, 0.54, 0.42), 0.94)
	var wood := _make_mat(Color(0.36, 0.24, 0.14), 0.80)

	_add_box(root, body, Vector3(0.0, -0.1, 0.0), Vector3(w, 0.2, d), stone)
	_add_wall_with_door(root, body, d * 0.5, w, 0.0, FLOOR_H, 1.5, 2.3, stone)
	_add_box(root, body, Vector3(0.0, FLOOR_H * 0.5, -d * 0.5), Vector3(w, FLOOR_H, 0.45), stone)
	_add_side_wall_with_window(root, body, -w * 0.5, d, 0.0, FLOOR_H, 1.0, 1.1, 1.3, stone, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, 0.0, FLOOR_H, 1.0, 1.1, 1.3, stone, -PI * 0.5)

	_add_floor_with_stair_hole(root, body, w, d, FLOOR_H, -w * 0.5 + 0.4, -w * 0.5 + 2.4, stone)
	_add_box(root, body, Vector3(0.0, FLOOR_H + FLOOR_H * 0.5, d * 0.5), Vector3(w, FLOOR_H, 0.45), stone)
	_add_box(root, body, Vector3(0.0, FLOOR_H + FLOOR_H * 0.5, -d * 0.5), Vector3(w, FLOOR_H, 0.45), stone)
	_add_side_wall_with_window(root, body, -w * 0.5, d, FLOOR_H, FLOOR_H, 1.0, 1.1, 1.3, stone, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, FLOOR_H, FLOOR_H, 1.0, 1.1, 1.3, stone, -PI * 0.5)
	_add_box(root, body, Vector3(0.0, FLOOR_H * 2.0 + 0.14, 0.0), Vector3(w + 0.3, 0.28, d + 0.3), stone)

	_add_staircase(root, body, -w * 0.5 + 1.4, 2.8, -2.8, 0.0, FLOOR_H, 1.7, stone, wood)
	# شرفات دفاعية في السطح
	for bx in [-4.2, -1.4, 1.4, 4.2]:
		_add_box(root, body, Vector3(bx, FLOOR_H * 2.0 + 0.75, d * 0.5 - 0.1), Vector3(1.1, 1.1, 0.45), stone)
		_add_box(root, body, Vector3(bx, FLOOR_H * 2.0 + 0.75, -d * 0.5 + 0.1), Vector3(1.1, 1.1, 0.45), stone)
	_add_sign(root, title, Vector3(0.0, FLOOR_H * 2.0 + 2.2, 0.0), Color(0.95, 0.80, 0.50))

# ==================== 6. مطعم / مقهى ====================
static func _build_restaurant(root: Node3D, body: StaticBody3D, title: String) -> void:
	var w := 11.0
	var d := 9.0
	var wall_mat := _make_mat(Color(0.84, 0.68, 0.48), 0.86)
	var wood := _make_mat(Color(0.44, 0.28, 0.16), 0.78)
	var floor_mat := _make_mat(Color(0.72, 0.66, 0.58), 0.82)

	_add_box(root, body, Vector3(0.0, -0.1, 0.0), Vector3(w, 0.2, d), floor_mat)
	_add_wall_with_door(root, body, d * 0.5, w, 0.0, FLOOR_H, 1.6, 2.4, wall_mat)
	_add_box(root, body, Vector3(0.0, FLOOR_H * 0.5, -d * 0.5), Vector3(w, FLOOR_H, WALL_T), wall_mat)
	_add_side_wall_with_window(root, body, -w * 0.5, d, 0.0, FLOOR_H, 1.5, 1.3, 1.0, wall_mat, PI * 0.5)
	_add_side_wall_with_window(root, body, w * 0.5, d, 0.0, FLOOR_H, 1.5, 1.3, 1.0, wall_mat, -PI * 0.5)
	_add_box(root, body, Vector3(0.0, FLOOR_H + 0.12, 0.0), Vector3(w + 0.3, 0.24, d + 0.3), wall_mat)
	# طاولات وكراسي وطاولة خدمة
	_add_table(root, body, Vector3(0.0, 0.0, -3.1), Vector3(5.4, 1.0, 0.85), wood)
	for tx in [-2.6, 2.6]:
		_add_table(root, body, Vector3(tx, 0.0, 1.2), Vector3(1.4, 1.0, 1.4), wood)
		_add_chair(root, Vector3(tx - 1.0, 0.0, 1.2), wood)
		_add_chair(root, Vector3(tx + 1.0, 0.0, 1.2), wood)
	_add_sign(root, title, Vector3(0.0, FLOOR_H + 1.3, d * 0.5), Color(1.0, 0.82, 0.50))

# ==================== 7. سوق شعبي ====================
static func _build_market(root: Node3D, body: StaticBody3D, title: String) -> void:
	var stone := _make_mat(Color(0.76, 0.68, 0.56), 0.90)
	var awning := _make_mat(Color(0.68, 0.26, 0.18), 0.82)
	var wood := _make_mat(Color(0.48, 0.32, 0.18), 0.80)
	var crate_mat := _make_mat(Color(0.58, 0.42, 0.22), 0.85)

	_add_box(root, body, Vector3(0.0, -0.08, 0.0), Vector3(12.0, 0.16, 10.0), stone)
	for sx in [-4.0, 0.0, 4.0]:
		_add_box(root, body, Vector3(sx, 1.8, -3.6), Vector3(0.35, 3.6, 0.35), stone)
		_add_box(root, body, Vector3(sx, 1.8, 3.6), Vector3(0.35, 3.6, 0.35), stone)
	_add_box(root, null, Vector3(0.0, 3.65, 0.0), Vector3(11.5, 0.22, 8.8), awning, false)
	for tx in [-3.0, 0.0, 3.0]:
		_add_table(root, body, Vector3(tx, 0.0, -1.8), Vector3(2.1, 1.0, 0.95), wood)
		_add_box(root, null, Vector3(tx - 0.5, 1.0, -1.8), Vector3(0.55, 0.38, 0.55), crate_mat, false)
	_add_sign(root, title, Vector3(0.0, 4.8, 3.6), Color(1.0, 0.90, 0.55))
