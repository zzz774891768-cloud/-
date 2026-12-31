class_name EnterableBuilding
extends Node3D
## مبنى يُدخل: باب ونوافذ مفتوحة وطوابق ومنحدرات درج إلى السطح.
## كل المبنى يُدمج في مجسم واحد بخامة مشتركة حفاظاً على الأداء.

const FLOOR_H := 3.2
const HALF := 7.0

enum Kind { HOUSE_A, HOUSE_B, HOUSE_C, CAFE, RESTAURANT, SHOP, MOSQUE, SCHOOL }
const SIGNS := {Kind.CAFE: "مقهى الواحة", Kind.RESTAURANT: "مطعم البلدة", Kind.SHOP: "دكان الحارة", Kind.MOSQUE: "مسجد الحي", Kind.SCHOOL: "مدرسة المدينة"}
const WOOD := Color(0.45, 0.29, 0.16)
const WHITE := Color(0.94, 0.92, 0.86)
const GREEN := Color(0.16, 0.45, 0.30)
const RED := Color(0.70, 0.18, 0.14)
var kind: int = Kind.HOUSE_A

var floors := 2
var style := 0
var wall_color := Color(0.8, 0.7, 0.6)
var architecture_style := "central_stone"
var _b: StaticBatch
var _det: StaticBatch # التفاصيل الصغيرة: مجسم ثانٍ يظهر من قريب فقط
var _body: StaticBody3D

# نقاط الدورية بالإحداثيات العالمية: الباب ثم أسفل الدرج ثم أعلاه
func patrol_path() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in [Vector3(0, 0, 9.0), Vector3(0, 0, 5.2), Vector3(-5.6, 0, 4.8), Vector3(-5.6, FLOOR_H, -4.2), Vector3(0, FLOOR_H, -3.0)]:
		out.append(global_transform * p)
	return out

func _ready() -> void:
	add_to_group("enterable")
	_b = StaticBatch.new(self)
	_b.CHUNK_OVERRIDE = 1.0
	_det = StaticBatch.new(self)
	_det.CHUNK_OVERRIDE = 1.0
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	add_child(_body)
	# لون مميز لكل نوع
	match kind:
		Kind.HOUSE_B: wall_color = wall_color.lerp(Color(0.80, 0.52, 0.38), 0.6)
		Kind.HOUSE_C: wall_color = wall_color.lerp(Color(0.62, 0.74, 0.80), 0.6)
		Kind.CAFE: wall_color = Color(0.72, 0.56, 0.40)
		Kind.RESTAURANT: wall_color = Color(0.86, 0.66, 0.44)
		Kind.SHOP: wall_color = Color(0.70, 0.76, 0.66)
		Kind.MOSQUE: wall_color = Color(0.95, 0.93, 0.87)
		Kind.SCHOOL: wall_color = Color(0.93, 0.80, 0.46)
	match architecture_style:
		"sanaani_tower":
			wall_color = wall_color.lerp(Color(0.77, 0.69, 0.57), 0.4)
		"mountain_stone":
			wall_color = wall_color.lerp(Color(0.57, 0.54, 0.48), 0.42)
		"saada_mud", "desert_mud":
			wall_color = wall_color.lerp(Color(0.67, 0.47, 0.30), 0.45)
		"hadhrami_tower":
			wall_color = wall_color.lerp(Color(0.73, 0.49, 0.31), 0.45)
		"tihama":
			wall_color = wall_color.lerp(Color(0.85, 0.77, 0.63), 0.45)
		"coastal":
			wall_color = wall_color.lerp(Color(0.82, 0.87, 0.84), 0.42)
		"socotra_stone":
			wall_color = wall_color.lerp(Color(0.70, 0.66, 0.55), 0.45)
	var trim := wall_color.darkened(0.4)
	if kind == Kind.MOSQUE:
		trim = GREEN
	var slab := Color(0.55, 0.52, 0.48)
	# الديكور شكلي. يُحذف على الأجهزة الضعيفة وفي LAN مثل بيوت الأحياء.
	var detailed := not (PerfOptimizer.is_low_end() or GameState.is_multiplayer)
	for f in range(floors):
		var y := f * FLOOR_H
		_facade(y, Vector3.BACK, f == 0)
		_facade(y, Vector3.FORWARD, false)
		_facade(y, Vector3.LEFT, false)
		_facade(y, Vector3.RIGHT, false)
		_flight(y)
		_floor_with_hole(y + FLOOR_H, slab)
		# حزام بارز بين الطوابق
		for s in [-1.0, 1.0]:
			_box(Vector3(0, y + FLOOR_H - 0.1, 7.12 * s), Vector3(14.6, 0.2, 0.25), trim, false)
			_box(Vector3(7.12 * s, y + FLOOR_H - 0.1, 0), Vector3(0.25, 0.2, 14.6), trim, false)
		_furnish(y, f)
		if detailed:
			_decorate(y, f)
	var roof := floors * FLOOR_H
	for s in [-1.0, 1.0]:
		_box(Vector3(0, roof + 0.5, 6.8 * s), Vector3(14, 1.0, 0.4), trim, true)
		_box(Vector3(6.8 * s, roof + 0.5, 0), Vector3(0.4, 1.0, 13.2), trim, true)
		_box(Vector3(0, roof + 1.05, 6.8 * s), Vector3(14.2, 0.12, 0.52), trim.darkened(0.25), false)
		_box(Vector3(6.8 * s, roof + 1.05, 0), Vector3(0.52, 0.12, 13.4), trim.darkened(0.25), false)
	_exterior(roof, trim)
	_regional_exterior_details(roof, trim)
	if detailed:
		_decorate_outside(roof)
	_add_spots()
	_commit()

# واجهة واحدة: جدار سفلي وعتب علوي ودعامات، والفراغ بينها نوافذ
func _facade(y: float, side: Vector3, door: bool) -> void:
	var spans := [[-7.0, -1.3], [1.3, 7.0]] if door else [[-7.0, 7.0]]
	for sp in spans:
		var a: float = sp[0]
		var b: float = sp[1]
		var mid := (a + b) * 0.5
		var w := b - a
		_wall_part(side, mid, y + 0.5, w, 1.0, wall_color)
		_wall_part(side, mid, y + 2.8, w, 0.8, wall_color)
		var count := int(ceil(w / 3.5))
		for i in range(count + 1):
			var x := clampf(a + w * i / count, a + 0.4, b - 0.4)
			_wall_part(side, x, y + 1.7, 0.8, 1.4, wall_color.lightened(0.1))
	# قاعدة خرسانية داكنة، عتبات نوافذ، وإطار باب واقعي مدمج في StaticBatch
	if y < 0.1:
		if absf(side.z) > 0.5:
			_box(Vector3(0.0, 0.22, side.z * 7.03), Vector3(14.1, 0.44, 0.08), Color(0.28, 0.27, 0.25), false)
		else:
			_box(Vector3(side.x * 7.03, 0.22, 0.0), Vector3(0.08, 0.44, 14.1), Color(0.28, 0.27, 0.25), false)
	for sp2 in spans:
		var mid2 := (float(sp2[0]) + float(sp2[1])) * 0.5
		var w2 := float(sp2[1]) - float(sp2[0])
		if absf(side.z) > 0.5:
			_box(Vector3(mid2, y + 0.98, side.z * 7.04), Vector3(w2, 0.09, 0.12), Color(0.70, 0.68, 0.63), false)
			_box(Vector3(mid2, y + 2.42, side.z * 7.03), Vector3(w2, 0.08, 0.10), Color(0.56, 0.54, 0.50), false)
		else:
			_box(Vector3(side.x * 7.04, y + 0.98, mid2), Vector3(0.12, 0.09, w2), Color(0.70, 0.68, 0.63), false)
			_box(Vector3(side.x * 7.03, y + 2.42, mid2), Vector3(0.10, 0.08, w2), Color(0.56, 0.54, 0.50), false)
	if door:
		_wall_part(side, 0.0, y + 2.95, 2.6, 0.5, wall_color)
		var dz := side.z * 7.04
		_box(Vector3(-1.32, y + 1.35, dz), Vector3(0.14, 2.7, 0.14), Color(0.20, 0.19, 0.18), false)
		_box(Vector3(1.32, y + 1.35, dz), Vector3(0.14, 2.7, 0.14), Color(0.20, 0.19, 0.18), false)
		_box(Vector3(0.0, y + 2.72, dz), Vector3(2.86, 0.16, 0.18), Color(0.20, 0.19, 0.18), false)
		_box(Vector3(0.0, y + 0.05, side.z * 7.10), Vector3(2.9, 0.10, 0.36), Color(0.32, 0.30, 0.28), false)

func _wall_part(side: Vector3, along: float, y: float, w: float, h: float, color: Color) -> void:
	if absf(side.z) > 0.5:
		_box(Vector3(along, y, side.z * 6.8), Vector3(w, h, 0.4), color, true)
	else:
		_box(Vector3(side.x * 6.8, y, along), Vector3(0.4, h, w), color, true)

# درج: درجات للشكل ومنحدر خفي للتصادم (أسهل للاعب والروبوت)
func _flight(y: float) -> void:
	for i in range(11):
		var h := FLOOR_H / 11.0
		_box(Vector3(-5.6, y + h * (i + 0.5), 3.2 - i * 0.6), Vector3(2.0, h, 0.6), Color(0.45, 0.4, 0.36), false)
	var length := Vector2(6.6, FLOOR_H).length()
	var angle := atan2(FLOOR_H, 6.6)
	var cs := _collider(Vector3(-5.6, y + FLOOR_H * 0.5 - 0.1 / cos(angle), 0.2), Vector3(2.0, 0.2, length))
	cs.rotation.x = angle

func _floor_with_hole(y: float, color: Color) -> void:
	_box(Vector3(1.0, y - 0.1, 0), Vector3(11.2, 0.2, 13.2), color, true)
	_box(Vector3(-5.6, y - 0.1, -4.85), Vector3(2.0, 0.2, 3.5), color, true)
	_box(Vector3(-5.6, y - 0.1, 5.05), Vector3(2.0, 0.2, 3.1), color, true)

func _exterior(roof: float, trim: Color) -> void:
	var accent := RED if kind == Kind.CAFE or kind == Kind.RESTAURANT else GREEN
	# مظلة الباب: مخططة للمحلات
	if kind in [Kind.CAFE, Kind.RESTAURANT, Kind.SHOP]:
		for i in range(10):
			_box(Vector3(-4.05 + i * 0.9, 2.98, 7.7), Vector3(0.9, 0.12, 1.5), accent if i % 2 == 0 else WHITE, false)
	else:
		_box(Vector3(0, 2.95, 7.6), Vector3(3.6, 0.15, 1.2), trim, false)
	if SIGNS.has(kind):
		_box(Vector3(0, 3.65, 7.2), Vector3(6.4, 0.85, 0.18), accent.darkened(0.3), false)
		var sign_label := Label3D.new()
		sign_label.text = SIGNS[kind]
		sign_label.position = Vector3(0, 3.65, 7.32)
		sign_label.font_size = 96
		sign_label.pixel_size = 0.0065
		sign_label.visibility_range_end = 90.0
		add_child(sign_label)
	# مصاريع النوافذ للبيوت
	if kind <= Kind.HOUSE_C:
		for x in [-5.6, -3.0, 3.0, 5.6]:
			_box(Vector3(x, 1.7, 7.05), Vector3(0.35, 1.4, 0.08), WOOD if kind != Kind.HOUSE_C else Color(0.2, 0.4, 0.55), false)
	match kind:
		Kind.HOUSE_A: # خزان ماء على السطح
			_box(Vector3(3.8, roof + 0.9, -3.8), Vector3(2.4, 1.8, 2.4), WHITE, true)
		Kind.HOUSE_B: # شرفة أمامية بدرابزين
			_box(Vector3(0, FLOOR_H - 0.08, 7.75), Vector3(9.0, 0.16, 1.5), trim, true)
			_box(Vector3(0, FLOOR_H + 0.95, 8.45), Vector3(9.0, 0.1, 0.1), WOOD, false)
			for i in range(10):
				_box(Vector3(-4.4 + i * 0.977, FLOOR_H + 0.45, 8.45), Vector3(0.08, 0.95, 0.08), WOOD, false)
		Kind.HOUSE_C: # مظلة خشبية على السطح
			for x in [1.0, 5.4]:
				for z in [-5.4, -1.0]:
					_box(Vector3(x, roof + 1.2, z), Vector3(0.16, 2.4, 0.16), WOOD, true)
			for i in range(7):
				_box(Vector3(3.2, roof + 2.45, -5.4 + i * 0.73), Vector3(5.0, 0.1, 0.22), WOOD, false)
		Kind.CAFE, Kind.RESTAURANT: # جلسات خارجية على جانبي الباب
			for x in [-4.8, 4.8]:
				_table(Vector3(x, 0, 8.4), accent)
		Kind.SHOP: # صناديق بضاعة عند الواجهة
			for x in [-5.2, -4.2, 4.2, 5.2]:
				_box(Vector3(x, 0.35, 7.6), Vector3(0.8, 0.7, 0.8), WOOD, true)
				_box(Vector3(x, 0.8, 7.6), Vector3(0.65, 0.25, 0.65), Color.from_hsv(absf(x) * 0.17, 0.7, 0.9), false)
		Kind.MOSQUE: # قبة ومئذنة
			var dome := SphereMesh.new()
			dome.radius = 3.4
			dome.height = 3.4
			dome.is_hemisphere = true
			_shape_mesh(dome, Vector3(1.5, roof + 0.05, 0), GREEN)
			_box(Vector3(1.5, roof + 4.0, 0), Vector3(0.14, 1.2, 0.14), Color(0.95, 0.76, 0.2), false)
			_box(Vector3(8.0, 6.0, -8.0), Vector3(1.6, 12.0, 1.6), wall_color, true)
			_box(Vector3(8.0, 10.2, -8.0), Vector3(2.4, 0.3, 2.4), trim, false)
			var tip := CylinderMesh.new()
			tip.top_radius = 0.0
			tip.bottom_radius = 1.0
			tip.height = 2.2
			_shape_mesh(tip, Vector3(8.0, 13.1, -8.0), GREEN)
		Kind.SCHOOL: # سارية علم
			_box(Vector3(-6.0, roof + 2.2, 6.4), Vector3(0.12, 3.4, 0.12), WHITE, false)
			_box(Vector3(-5.2, roof + 3.5, 6.4), Vector3(1.5, 0.8, 0.06), RED, false)


# زخارف إقليمية غير صلبة حتى لا تغيّر مسارات الحركة أو تصادم المبنى.
func _regional_exterior_details(roof: float, trim: Color) -> void:
	match architecture_style:
		"sanaani_tower":
			for f in range(floors):
				var y := f * FLOOR_H + 1.7
				for x in [-4.8, -1.8, 1.8, 4.8]:
					_box(Vector3(x, y, 7.08), Vector3(0.52, 0.78, 0.07), Color(0.18, 0.48, 0.65), false)
					_box(Vector3(x, y, 7.13), Vector3(0.16, 0.82, 0.04), Color(0.91, 0.72, 0.30), false)
				_box(Vector3(0, f * FLOOR_H + FLOOR_H - 0.08, 7.10), Vector3(14.35, 0.12, 0.12), WHITE, false)
		"mountain_stone":
			for i in range(7):
				var x := -6.0 + i * 2.0
				_box(Vector3(x, 0.55 + float(i % 2) * 0.12, 7.08), Vector3(1.65, 0.48, 0.10), Color(0.43, 0.42, 0.38), false)
		"hadhrami_tower":
			for f in range(floors):
				_box(Vector3(0, f * FLOOR_H + FLOOR_H - 0.08, 7.10), Vector3(14.4, 0.16, 0.16), Color(0.95, 0.89, 0.75), false)
			for x in [-6.5, 6.5]:
				_box(Vector3(x, roof * 0.5, 7.08), Vector3(0.20, minf(roof, 13.0), 0.14), Color(0.91, 0.84, 0.69), false)
		"tihama":
			_box(Vector3(0, 3.0, 8.10), Vector3(15.0, 0.16, 1.45), Color(0.59, 0.37, 0.23), false)
		"coastal":
			_box(Vector3(0, 3.25, 8.0), Vector3(10.0, 0.12, 0.9), Color(0.36, 0.57, 0.62), false)
		"saada_mud", "desert_mud":
			for f in range(floors):
				_box(Vector3(0, f * FLOOR_H + FLOOR_H - 0.08, 7.10), Vector3(14.2, 0.10, 0.14), Color(0.87, 0.77, 0.62), false)
		"socotra_stone":
			_box(Vector3(0, roof + 0.15, 0), Vector3(14.5, 0.18, 14.5), Color(0.76, 0.72, 0.62), false)

# الأثاث مدمج مع المبنى (أخف على الهاتف). يبقى الدرج والممر أمام الباب خاليين
func _furnish(y: float, f: int) -> void:
	match kind:
		Kind.CAFE:
			_box(Vector3(3.6, y + 0.55, -5.4), Vector3(4.6, 1.1, 0.8), WOOD, true)
			_box(Vector3(2.4, y + 1.3, -5.4), Vector3(0.6, 0.4, 0.5), Color(0.75, 0.76, 0.8), false)
			for p in [Vector3(0.8, y, -1.5), Vector3(4.6, y, -1.5), Vector3(4.6, y, 2.4)]:
				_table(p, RED)
		Kind.RESTAURANT:
			# طاولة المطبخ صلبة: تبقى على كل الأجهزة حتى يتطابق التصادم.
			_box(Vector3(-0.8, y + 0.55, -6.05), Vector3(2.0, 1.1, 0.8), HouseProps.METAL, true)
			_box(Vector3(3.6, y + 0.55, -5.4), Vector3(4.6, 1.1, 0.8), RED, true)
			_box(Vector3(3.6, y + 1.14, -5.4), Vector3(4.8, 0.08, 1.0), WHITE, false)
			for p in [Vector3(0.6, y, -1.8), Vector3(4.6, y, -1.8), Vector3(0.9, y, 1.9), Vector3(4.6, y, 2.6)]:
				_table(p, WHITE)
		Kind.SHOP:
			for z in [-5.6, -2.6, 0.4]:
				_box(Vector3(5.8, y + 0.9, z), Vector3(0.9, 1.8, 2.4), WOOD, true)
				for i in range(4):
					_box(Vector3(5.25, y + 1.0, z - 0.85 + i * 0.57), Vector3(0.25, 0.35, 0.4), Color.from_hsv(fmod(i * 0.23 + z * 0.1 + 1.0, 1.0), 0.75, 0.9), false)
			_box(Vector3(1.4, y + 0.55, -3.4), Vector3(2.4, 1.1, 0.7), Color(0.3, 0.45, 0.6), true)
		Kind.MOSQUE:
			_box(Vector3(1.0, y + 0.03, -1.5), Vector3(10.0, 0.04, 8.5), RED.darkened(0.2), false)
			for i in range(4):
				_box(Vector3(1.0, y + 0.06, -4.6 + i * 2.0), Vector3(10.0, 0.02, 0.18), Color(0.95, 0.8, 0.4), false)
			_box(Vector3(1.5, y + 1.3, -6.5), Vector3(2.2, 2.6, 0.25), GREEN, false)
			_box(Vector3(4.6, y + 0.6, -5.8), Vector3(1.0, 1.2, 0.8), WOOD, true)
		Kind.SCHOOL:
			_box(Vector3(2.8, y + 1.7, -6.5), Vector3(5.5, 1.6, 0.12), Color(0.08, 0.22, 0.16), false)
			for x in [0.6, 3.0, 5.4]:
				for z in [-3.2, -0.8, 1.6]:
					_box(Vector3(x, y + 0.72, z), Vector3(1.3, 0.1, 0.7), WOOD, true)
					_box(Vector3(x, y + 0.36, z), Vector3(1.1, 0.72, 0.08), WOOD.darkened(0.3), false)
					_box(Vector3(x, y + 0.42, z + 0.75), Vector3(0.6, 0.1, 0.5), Color(0.2, 0.35, 0.55), false)
		_: # البيوت: الأرضي مجلس ومطبخ، والأعلى غرف نوم
			var cloth := Color.from_hsv(fmod(style * 0.137, 1.0), 0.5, 0.65)
			if f == 0:
				_box(Vector3(3.5, y + 0.02, -2.5), Vector3(4.6, 0.03, 3.6), RED.darkened(0.3), false)
				_box(Vector3(5.9, y + 0.35, -2.5), Vector3(1.1, 0.7, 4.0), cloth, true)
				_box(Vector3(6.35, y + 0.95, -2.5), Vector3(0.25, 0.7, 4.0), cloth.darkened(0.2), false)
				_box(Vector3(3.5, y + 0.45, -2.5), Vector3(1.4, 0.12, 0.9), WOOD, true)
				_box(Vector3(1.6, y + 0.5, -6.1), Vector3(3.6, 1.0, 0.8), WHITE, true)
				_box(Vector3(4.6, y + 1.0, -6.1), Vector3(1.0, 2.0, 0.8), Color(0.72, 0.76, 0.8), true)
				_box(Vector3(5.6, y + 1.2, 3.6), Vector3(1.2, 0.8, 0.12), Color(0.05, 0.05, 0.07), false)
			else:
				_box(Vector3(4.9, y + 0.3, -4.2), Vector3(2.6, 0.6, 3.4), WOOD, true)
				_box(Vector3(4.9, y + 0.68, -3.9), Vector3(2.4, 0.16, 2.7), cloth, false)
				_box(Vector3(4.9, y + 0.72, -5.4), Vector3(1.6, 0.18, 0.6), WHITE, false)
				_box(Vector3(6.1, y + 1.1, 1.8), Vector3(0.9, 2.2, 2.2), WOOD.darkened(0.2), true)
				_box(Vector3(2.2, y + 0.4, -6.1), Vector3(1.2, 0.8, 0.6), WOOD, true)

func _table(p: Vector3, color: Color) -> void:
	_box(p + Vector3(0, 0.75, 0), Vector3(1.1, 0.09, 1.1), color, false)
	_box(p + Vector3(0, 0.37, 0), Vector3(0.14, 0.74, 0.14), WOOD, false)
	_collider(p + Vector3(0, 0.4, 0), Vector3(1.0, 0.8, 1.0))
	for side in [-0.85, 0.85]:
		_box(p + Vector3(side, 0.45, 0), Vector3(0.45, 0.08, 0.45), WOOD, false)
		_box(p + Vector3(side * 1.24, 0.75, 0), Vector3(0.08, 0.6, 0.45), WOOD, false)

func _shape_mesh(mesh: PrimitiveMesh, pos: Vector3, color: Color) -> void:
	_b._append(mesh.get_mesh_arrays(), Transform3D(Basis.IDENTITY, pos), color, null, 0.0, Vector2.ONE)

# علامات يقف عندها الناس (الوجه نحو باب المبنى)
func _add_spots() -> void:
	var spots: Array = []
	match kind:
		Kind.CAFE:
			spots = [[Vector3(3.6, 0.02, -6.15), "vendor", PI], [Vector3(1.4, 0.02, -2.9), "casual", 0.0]]
		Kind.RESTAURANT:
			spots = [[Vector3(2.2, 0.02, -5.4), "vendor", PI], [Vector3(2.6, 0.02, 0.4), "thobe", 0.0]]
		Kind.SHOP:
			spots = [[Vector3(1.4, 0.02, -4.4), "vendor", PI], [Vector3(2.6, 0.02, 0.4), "abaya", 0.0]]
	for info in spots:
		var spot := Node3D.new()
		spot.position = info[0]
		spot.rotation.y = info[2]
		spot.set_meta("type", info[1])
		spot.add_to_group("person_spot")
		add_child(spot)

func _collider(pos: Vector3, size: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	_body.add_child(cs)
	return cs

func _box(pos: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	_b.box(Transform3D.IDENTITY, pos, size, color, false)
	if solid:
		_collider(pos, size)

func _commit() -> void:
	_b.commit(170.0 if PerfOptimizer.is_low_end() else 280.0)
	_b = null
	_det.commit(55.0, false)
	_det = null

func _dbox(pos: Vector3, size: Vector3, color: Color, _solid: bool) -> void:
	_det.box(Transform3D.IDENTITY, pos, size, color, false)

# إضافات داخلية. يبقى خاليين: الممر أمام الباب، وطريق الدرج في الأرضي (z≈5) وفي الأعلى (z≈-3.5)
func _decorate(y: float, f: int) -> void:
	var d := Callable(self, "_dbox")
	var n := style + f
	var top := y + FLOOR_H - 0.2
	HouseProps.lamp(d, Vector3(1.5, top, -1.0))
	HouseProps.lamp(d, Vector3(1.5, top, 3.4))
	HouseProps.plant(d, Vector3(6.1, y, 6.1), true)
	HouseProps.plant(d, Vector3(6.15, y, -6.15))
	if kind != Kind.MOSQUE:
		HouseProps.picture(d, Vector3(6.57, y + 1.75, 0.0), true, n)
		HouseProps.picture(d, Vector3(6.57, y + 1.75, 3.5), true, n + 4)
		HouseProps.picture(d, Vector3(0.0, y + 1.75, -6.57), false, n + 2)
	match kind:
		Kind.CAFE:
			for x in [2.0, 3.2, 4.4]:
				_dbox(Vector3(x, y + 0.7, -4.4), Vector3(0.42, 0.08, 0.42), RED, false)
				_dbox(Vector3(x, y + 0.34, -4.4), Vector3(0.08, 0.68, 0.08), WOOD, false)
				_dbox(Vector3(x + 0.6, y + 1.18, -5.3), Vector3(0.12, 0.14, 0.12), WHITE, false)
			HouseProps.shelf(d, Vector3(-1.4, y, -6.35), false, n, true)
			HouseProps.majlis(d, Vector3(3.2, y, 6.15), 3.4, false, 1.0, n)
		Kind.RESTAURANT:
			HouseProps.kitchen_top(d, Vector3(-0.6, y + 1.1, -6.05), false)
			for p in [Vector3(0.6, y, -1.8), Vector3(4.6, y, -1.8), Vector3(0.9, y, 1.9), Vector3(4.6, y, 2.6)]:
				for side in [-0.3, 0.3]:
					_dbox(p + Vector3(side, 0.81, 0), Vector3(0.3, 0.03, 0.3), WHITE, false)
					_dbox(p + Vector3(side, 0.85, 0), Vector3(0.18, 0.05, 0.18), HouseProps.tone(n + int(p.x), 0.8, 0.7), false)
			HouseProps.cooler(d, Vector3(6.1, y, -4.6))
		Kind.SHOP:
			HouseProps.shelf(d, Vector3(0.4, y, -6.35), false, n, true)
			HouseProps.shelf(d, Vector3(3.4, y, -6.35), false, n + 3, true)
			HouseProps.sacks(d, Vector3(2.6, y, 5.9), n)
			HouseProps.produce(d, Vector3(2.6, y, 2.2), false, n)
		Kind.MOSQUE:
			HouseProps.shelf(d, Vector3(6.35, y, 1.8), true, n)
			HouseProps.shelf(d, Vector3(-2.4, y, -6.35), false, n + 5)
			for x in [-2.0, 1.0, 4.0]:
				HouseProps.lamp(d, Vector3(x, top, 1.6))
		Kind.SCHOOL:
			HouseProps.shelf(d, Vector3(-1.8, y, -6.35), false, n, true)
			HouseProps.shelf(d, Vector3(3.0, y, 6.35), false, n + 2)
			HouseProps.cooler(d, Vector3(6.1, y, 4.2))
		_:
			if f == 0:
				HouseProps.majlis(d, Vector3(3.6, y, 6.15), 4.2, false, 1.0, n)
				HouseProps.rug(d, Vector3(3.2, y, 4.6), Vector2(4.0, 1.9), HouseProps.tone(n, 0.7, 0.5))
				HouseProps.table_set(d, Vector3(3.4, y, 1.4), n)
				HouseProps.shelf(d, Vector3(-1.8, y, -6.35), false, n)
				HouseProps.kitchen_top(d, Vector3(1.9, y + 1.0, -6.1), false)
			else:
				HouseProps.rug(d, Vector3(1.8, y, 0.8), Vector2(4.0, 3.0), HouseProps.tone(n + 2, 0.55, 0.55))
				HouseProps.majlis(d, Vector3(2.4, y, 6.15), 3.6, false, 1.0, n + 3)
				HouseProps.table_set(d, Vector3(1.8, y, 0.8), n + 1)
				_dbox(Vector3(3.1, y + 0.28, -5.9), Vector3(0.6, 0.56, 0.5), WOOD, false)
				_dbox(Vector3(3.1, y + 0.72, -5.9), Vector3(0.26, 0.3, 0.26), HouseProps.LIGHT, false)

func _decorate_outside(roof: float) -> void:
	var d := Callable(self, "_dbox")
	for x in [-1.65, 1.65]:
		HouseProps.lantern(d, Vector3(x, 2.25, 7.12))
	HouseProps.mat(d, Vector3(0, 0, 7.45), style)
	for x in [-2.3, 2.3]:
		HouseProps.plant(d, Vector3(x, 0, 7.4))
	HouseProps.dish(d, Vector3(4.6, roof, 4.6))
	if floors < 2 or kind == Kind.MOSQUE:
		return
	for f in range(1, floors):
		for x in [-5.0, 1.75, 5.0]:
			HouseProps.flower_box(d, Vector3(x, f * FLOOR_H + 0.92, 7.14), false, style + f)
		for s in [-1.0, 1.0]:
			HouseProps.air_unit(d, Vector3(7.18 * s, f * FLOOR_H + 0.55, 1.75), true)
	if kind <= Kind.HOUSE_C:
		HouseProps.bench(d, Vector3(-4.4, 0, 7.45))
		HouseProps.bench(d, Vector3(4.4, 0, 7.45))
