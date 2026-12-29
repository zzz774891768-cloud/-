class_name PublicBuildings
extends RefCounted
## الجزء 6: المباني العامة اليمنية القابلة للدخول (من الداخل والخارج).
## قاعدة المناطق الآمنة: المسجد والمدرسة والمستشفى مناطق آمنة يُمنع فيها إطلاق النار أو الإيذاء.

const SAFE_ZONE_TYPES := ["mosque", "school", "hospital"]

static func is_safe_zone(building_type: String) -> bool:
	return SAFE_ZONE_TYPES.has(building_type)

static func build_public(parent: Node3D, xf: Transform3D, building_type: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Public_" + building_type
	root.set_meta("building_type", building_type)
	root.set_meta("is_safe_zone", is_safe_zone(building_type))
	parent.add_child(root)
	if is_safe_zone(building_type):
		root.add_to_group("safe_zone")
	var batch := StaticBatch.new(root)
	match building_type:
		"mosque": _build_mosque(batch, xf)
		"school": _build_school(batch, xf)
		"grocery": _build_grocery(batch, xf)
		"bakery": _build_bakery(batch, xf)
		"hospital": _build_hospital(batch, xf)
		"cafe": _build_cafe(batch, xf)
		"gas_fridge": _build_fixed_gas_fridge(batch, xf)
		_: _build_grocery(batch, xf)
	batch.commit(0.0)
	return root

static func _build_mosque(batch: StaticBatch, xf: Transform3D) -> void:
	var wall := Color(0.94, 0.92, 0.86)
	var trim := Color(0.18, 0.48, 0.30)
	var carpet := Color(0.62, 0.14, 0.14)
	# صحن وقاعة صلاة واسعة
	batch.box(xf, Vector3(0, 0.1, 0), Vector3(16, 0.2, 14), Color(0.76, 0.74, 0.68), false)
	batch.box(xf, Vector3(0, 2.5, -6.8), Vector3(16, 5.0, 0.4), wall, true)
	batch.box(xf, Vector3(-7.8, 2.5, 0), Vector3(0.4, 5.0, 14), wall, true)
	batch.box(xf, Vector3(7.8, 2.5, 0), Vector3(0.4, 5.0, 14), wall, true)
	batch.box(xf, Vector3(0, 5.2, 0), Vector3(16.4, 0.4, 14.4), trim, false)
	# فرش الصلاة + المحراب + المنبر + رف المصاحف
	batch.box(xf, Vector3(0, 0.23, -1.0), Vector3(13.6, 0.06, 9.6), carpet, false)
	batch.box(xf, Vector3(0, 1.4, -6.4), Vector3(1.8, 2.4, 0.5), trim, true) # محراب
	batch.box(xf, Vector3(2.1, 1.1, -5.8), Vector3(1.2, 2.0, 1.4), Color(0.42, 0.26, 0.14), true) # منبر
	batch.box(xf, Vector3(-6.2, 1.0, -5.8), Vector3(1.8, 1.6, 0.4), Color(0.44, 0.28, 0.15), true) # رف مصاحف
	# مئذنة شامخة
	batch.box(xf, Vector3(6.6, 7.5, -5.8), Vector3(2.0, 15.0, 2.0), wall, true)
	batch.box(xf, Vector3(6.6, 15.6, -5.8), Vector3(2.3, 1.2, 2.3), trim, false)
	batch.box(xf, Vector3(6.6, 17.2, -5.8), Vector3(1.4, 2.2, 1.4), wall, false)
	# مكان الوضوء خارج القاعة
	batch.box(xf, Vector3(-6.0, 0.55, 5.2), Vector3(3.6, 0.8, 1.2), Color(0.76, 0.82, 0.86), true)

static func _build_school(batch: StaticBatch, xf: Transform3D) -> void:
	var wall := Color(0.90, 0.88, 0.80)
	var accent := Color(0.18, 0.36, 0.60)
	# سور وساحة طابور وعلم
	batch.box(xf, Vector3(0, 0.08, 0), Vector3(22, 0.16, 18), Color(0.74, 0.72, 0.66), false)
	batch.box(xf, Vector3(-10.8, 0.9, 0), Vector3(0.3, 1.8, 18), wall, true)
	batch.box(xf, Vector3(10.8, 0.9, 0), Vector3(0.3, 1.8, 18), wall, true)
	batch.box(xf, Vector3(0, 0.9, -8.8), Vector3(22, 1.8, 0.3), wall, true)
	# مبنى الفصول + سبورة ومقاعد
	batch.box(xf, Vector3(0, 2.1, -5.2), Vector3(15, 4.2, 0.3), wall, true)
	batch.box(xf, Vector3(0, 4.35, -3.0), Vector3(15.4, 0.35, 5.2), accent, false)
	batch.box(xf, Vector3(0, 1.7, -4.95), Vector3(3.6, 1.3, 0.08), Color(0.10, 0.24, 0.14), false) # سبورة
	for sx in [-4.0, -1.6, 1.6, 4.0]:
		batch.box(xf, Vector3(sx, 0.62, -2.6), Vector3(1.4, 0.7, 0.6), Color(0.50, 0.34, 0.18), true)
	# سارية العلم (الأحمر والأبيض والأسود)
	batch.box(xf, Vector3(0, 3.2, 4.6), Vector3(0.12, 6.4, 0.12), Color(0.85, 0.85, 0.85), true)
	batch.box(xf, Vector3(0.65, 5.9, 4.6), Vector3(1.2, 0.28, 0.06), Color(0.82, 0.12, 0.14), false)
	batch.box(xf, Vector3(0.65, 5.62, 4.6), Vector3(1.2, 0.28, 0.06), Color(0.96, 0.96, 0.96), false)
	batch.box(xf, Vector3(0.65, 5.34, 4.6), Vector3(1.2, 0.28, 0.06), Color(0.08, 0.08, 0.09), false)

static func _build_grocery(batch: StaticBatch, xf: Transform3D) -> void:
	var wall := Color(0.86, 0.84, 0.78)
	batch.box(xf, Vector3(0, 0.1, 0), Vector3(7.0, 0.2, 6.0), Color(0.64, 0.62, 0.58), false)
	batch.box(xf, Vector3(0, 1.8, -2.85), Vector3(7.0, 3.6, 0.3), wall, true)
	batch.box(xf, Vector3(-3.35, 1.8, 0), Vector3(0.3, 3.6, 6.0), wall, true)
	batch.box(xf, Vector3(3.35, 1.8, 0), Vector3(0.3, 3.6, 6.0), wall, true)
	batch.box(xf, Vector3(0, 3.7, 0), Vector3(7.4, 0.3, 6.4), Color(0.24, 0.42, 0.64), false)
	# رفوف بضائع + طاولة بائع + ثلاجة مشروبات
	batch.box(xf, Vector3(0, 1.1, -2.3), Vector3(5.2, 1.8, 0.5), Color(0.46, 0.32, 0.18), true)
	batch.box(xf, Vector3(-1.4, 0.55, 1.2), Vector3(2.2, 0.9, 0.7), Color(0.42, 0.28, 0.16), true)
	_build_fixed_gas_fridge(batch, xf * Transform3D(Basis.IDENTITY, Vector3(2.3, 0.1, -2.0)))

## إصلاح مجسم ثلاجة المشروبات المكسور في محطة الوقود بكود نظيف ومغلق
static func _build_fixed_gas_fridge(batch: StaticBatch, xf: Transform3D) -> void:
	batch.box(xf, Vector3(0, 1.0, 0), Vector3(1.15, 2.0, 0.76), Color(0.90, 0.92, 0.94), true)
	batch.box(xf, Vector3(0, 1.05, 0.39), Vector3(0.96, 1.56, 0.04), Color(0.18, 0.36, 0.48), false)
	batch.box(xf, Vector3(0, 1.88, 0.40), Vector3(1.02, 0.18, 0.05), Color(0.82, 0.18, 0.16), false)

static func _build_bakery(batch: StaticBatch, xf: Transform3D) -> void:
	var wall := Color(0.86, 0.78, 0.66)
	batch.box(xf, Vector3(0, 0.1, 0), Vector3(8.0, 0.2, 6.0), Color(0.58, 0.52, 0.44), false)
	batch.box(xf, Vector3(0, 1.8, -2.85), Vector3(8.0, 3.6, 0.3), wall, true)
	batch.box(xf, Vector3(-3.85, 1.8, 0), Vector3(0.3, 3.6, 6.0), wall, true)
	batch.box(xf, Vector3(3.85, 1.8, 0), Vector3(0.3, 3.6, 6.0), wall, true)
	batch.box(xf, Vector3(0, 3.7, 0), Vector3(8.4, 0.3, 6.4), Color(0.62, 0.36, 0.18), false)
	# تنور خبز + طاولة عرض
	batch.box(xf, Vector3(-2.0, 0.6, -1.6), Vector3(1.6, 1.2, 1.6), Color(0.56, 0.38, 0.24), true)
	batch.box(xf, Vector3(1.4, 0.55, 1.2), Vector3(2.8, 0.9, 0.8), Color(0.74, 0.68, 0.58), true)

static func _build_cafe(batch: StaticBatch, xf: Transform3D) -> void:
	var wall := Color(0.82, 0.76, 0.66)
	batch.box(xf, Vector3(0, 0.1, 0), Vector3(9.0, 0.2, 7.0), Color(0.62, 0.58, 0.52), false)
	batch.box(xf, Vector3(0, 1.7, -3.35), Vector3(9.0, 3.4, 0.3), wall, true)
	batch.box(xf, Vector3(0, 3.5, 0), Vector3(9.4, 0.3, 7.4), Color(0.38, 0.24, 0.14), false)
	for cx in [-2.6, 0.0, 2.6]:
		batch.box(xf, Vector3(cx, 0.55, 0.8), Vector3(1.2, 0.08, 1.0), Color(0.46, 0.30, 0.16), true)

static func _build_hospital(batch: StaticBatch, xf: Transform3D) -> void:
	var wall := Color(0.94, 0.96, 0.98)
	var cross := Color(0.82, 0.14, 0.14)
	batch.box(xf, Vector3(0, 0.1, 0), Vector3(18, 0.2, 12), Color(0.82, 0.84, 0.86), false)
	batch.box(xf, Vector3(0, 2.4, -5.8), Vector3(18, 4.8, 0.4), wall, true)
	batch.box(xf, Vector3(-8.8, 2.4, 0), Vector3(0.4, 4.8, 12), wall, true)
	batch.box(xf, Vector3(8.8, 2.4, 0), Vector3(0.4, 4.8, 12), wall, true)
	batch.box(xf, Vector3(0, 5.0, 0), Vector3(18.4, 0.4, 12.4), Color(0.76, 0.82, 0.88), false)
	# شعار الصليب/الهلال الطبي + أسرّة
	batch.box(xf, Vector3(0, 4.2, 6.02), Vector3(1.8, 0.5, 0.1), cross, false)
	batch.box(xf, Vector3(0, 4.2, 6.02), Vector3(0.5, 1.8, 0.1), cross, false)
	for bx in [-5.2, -1.8, 1.8, 5.2]:
		batch.box(xf, Vector3(bx, 0.46, -2.6), Vector3(1.2, 0.6, 2.1), Color(0.88, 0.92, 0.96), true)
