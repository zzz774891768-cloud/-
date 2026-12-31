class_name SanaaHouse
extends RefCounted
## البيت الصنعاني: دور أرضي من الحجر، أدوار من الآجر بأحزمة جص أبيض،
## نوافذ تعلوها قمريات ملونة وشرفات مسننة. الواجهة نحو +Z وأصل البيت منتصف أسفلها.

const GROUND_H := 3.0
const FLOOR_H := 2.9
const GYPSUM := Color(0.95, 0.93, 0.86)
const STONES := [Color(0.50, 0.43, 0.35), Color(0.57, 0.50, 0.41), Color(0.45, 0.39, 0.33)]
const BRICKS := [Color(0.60, 0.38, 0.23), Color(0.66, 0.45, 0.28), Color(0.52, 0.32, 0.20), Color(0.70, 0.52, 0.34)]
const WOOD := Color(0.27, 0.16, 0.09)
const GLASS := Color(0.16, 0.24, 0.30)
const INNER := Color(0.86, 0.80, 0.68)
const PANES := [Color(0.82, 0.16, 0.14), Color(0.12, 0.34, 0.74), Color(0.96, 0.72, 0.12), Color(0.12, 0.55, 0.30), Color(0.82, 0.16, 0.14)]

## detail يمكن أن يكون null على الأجهزة الضعيفة.
static func build(main: StaticBatch, detail: StaticBatch, xf: Transform3D, width: float, depth: float, floors: int, variant: int, shop: bool = false) -> void:
	var stone: Color = STONES[variant % STONES.size()]
	var brick: Color = BRICKS[variant % BRICKS.size()]
	var top := GROUND_H + FLOOR_H * (floors - 1)
	var mid_z := -depth * 0.5
	if shop:
		_shop_floor(main, detail, xf, width, depth, stone, variant)
	else:
		main.box(xf, Vector3(0, GROUND_H * 0.5, mid_z), Vector3(width, GROUND_H, depth), stone, true)
		_door(main, xf, variant)
		if width >= 6.0:
			for s in [-1.0, 1.0]:
				_window(main, detail, xf, Vector3(s * (width * 0.5 - 1.1), 1.75, 0), 0.6, 0.7, false)
	main.box(xf, Vector3(0, GROUND_H, mid_z), Vector3(width + 0.14, 0.18, depth + 0.14), GYPSUM, false)
	# الأدوار العليا: كتلة مصمتة واحدة للتصادم
	if floors > 1:
		main.box(xf, Vector3(0, (GROUND_H + top) * 0.5, mid_z), Vector3(width - 0.02, top - GROUND_H, depth - 0.02), brick, true)
	var cols := maxi(1, int((width - 0.5) / 1.45))
	for f in range(1, floors):
		var y := GROUND_H + FLOOR_H * (f - 1) + 1.45
		for i in range(cols):
			var x := -width * 0.5 + width / cols * (i + 0.5)
			_window(main, detail, xf, Vector3(x, y, 0), 0.78, 1.0, true)
		# نوافذ الجانبين من التفاصيل القريبة
		if detail != null:
			for s in [-1.0, 1.0]:
				var side := xf * Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(s * width * 0.5, 0, mid_z))
				for i in range(maxi(1, int(depth / 2.6))):
					var x := -depth * 0.5 + depth / maxi(1, int(depth / 2.6)) * (i + 0.5)
					_window(detail, detail, side, Vector3(x, y, 0), 0.62, 0.85, true)
		main.box(xf, Vector3(0, y + 1.45, mid_z), Vector3(width + 0.12, 0.16, depth + 0.12), GYPSUM, false)
	# السطح: جدار قصير وشرفات مسننة بيضاء
	for s in [-1.0, 1.0]:
		main.box(xf, Vector3(s * (width * 0.5 - 0.1), top + 0.35, mid_z), Vector3(0.2, 0.7, depth), brick, true)
		main.box(xf, Vector3(0, top + 0.35, mid_z + s * (depth * 0.5 - 0.1)), Vector3(width, 0.7, 0.2), brick, true)
	var x := -width * 0.5 + 0.3
	while x <= width * 0.5 - 0.29:
		main.box(xf, Vector3(x, top + 0.86, -0.1), Vector3(0.32, 0.34, 0.24), GYPSUM, false)
		x += 0.7
	for s in [-1.0, 1.0]:
		main.box(xf, Vector3(s * (width * 0.5 - 0.1), top + 0.9, -0.14), Vector3(0.28, 0.45, 0.28), GYPSUM, false)
		main.box(xf, Vector3(s * (width * 0.5 - 0.1), top + 0.9, -depth + 0.14), Vector3(0.28, 0.45, 0.28), GYPSUM, false)
	if variant % 3 == 0:
		main.box(xf, Vector3(width * 0.2, top + 0.6, -depth * 0.65), Vector3(1.1, 1.2, 1.1), Color(0.82, 0.84, 0.86), false)

# نافذة مغلقة بإطار جص، وقمرية ملونة فوقها
static func _window(main: StaticBatch, detail: StaticBatch, xf: Transform3D, at: Vector3, w: float, h: float, arch: bool) -> void:
	main.box(xf, at + Vector3(0, 0, 0.02), Vector3(w + 0.22, h + 0.22, 0.05), GYPSUM, false)
	main.box(xf, at + Vector3(0, 0, 0.04), Vector3(w, h, 0.05), WOOD, false)
	if detail == null:
		return
	detail.box(xf, at + Vector3(0, h * 0.12, 0.07), Vector3(w - 0.16, h * 0.55, 0.02), GLASS, false)
	detail.box(xf, at + Vector3(0, 0, 0.085), Vector3(0.05, h, 0.02), GYPSUM, false)
	detail.box(xf, at + Vector3(0, -h * 0.5 - 0.14, 0.09), Vector3(w + 0.34, 0.09, 0.18), GYPSUM, false)
	if arch:
		var base := xf * Transform3D(Basis.IDENTITY, at + Vector3(0, h * 0.5 + 0.13, 0.06))
		_fan(detail, base, w * 0.5 + 0.13, 0.0, [GYPSUM, GYPSUM, GYPSUM, GYPSUM, GYPSUM])
		_fan(detail, base, w * 0.5, 0.012, PANES)

# نصف دائرة من خمسة أقسام ملونة
static func _fan(batch: StaticBatch, xf: Transform3D, radius: float, z: float, colors: Array) -> void:
	for i in range(colors.size()):
		var a0 := PI - PI * i / colors.size()
		var a1 := PI - PI * (i + 1) / colors.size()
		var am := (a0 + a1) * 0.5
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, z),
			Vector3(cos(a0) * radius, sin(a0) * radius, z), Vector3(cos(am) * radius, sin(am) * radius, z),
			Vector3(cos(a1) * radius, sin(a1) * radius, z)])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		batch._append(arrays, xf, colors[i], null, 0.0, Vector2.ONE)

# باب خشبي منقوش بعقد من الجص
static func _door(main: StaticBatch, xf: Transform3D, variant: int) -> void:
	main.box(xf, Vector3(0, 1.2, 0.03), Vector3(1.55, 2.4, 0.06), GYPSUM, false)
	var wood := WOOD.lightened(0.08 * (variant % 3))
	main.box(xf, Vector3(0, 1.1, 0.06), Vector3(1.2, 2.2, 0.06), wood, false)
	main.box(xf, Vector3(0, 1.1, 0.095), Vector3(0.05, 2.2, 0.02), wood.darkened(0.4), false)
	for y in [0.5, 1.15, 1.8]:
		for s in [-1.0, 1.0]:
			main.box(xf, Vector3(s * 0.3, y, 0.095), Vector3(0.36, 0.36, 0.02), wood.lightened(0.12), false)
	_fan(main, xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.4, 0.065)), 0.78, 0.0, [GYPSUM, GYPSUM, GYPSUM, GYPSUM, GYPSUM])
	_fan(main, xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.4, 0.075)), 0.6, 0.0, PANES)

# محل مفتوح الواجهة يُدخَل: جدران، رفوف ببضائع، طاولة بيع وأكياس
static func _shop_floor(main: StaticBatch, detail: StaticBatch, xf: Transform3D, width: float, depth: float, stone: Color, variant: int) -> void:
	var half := width * 0.5
	main.box(xf, Vector3(0, 0.03, -depth * 0.5), Vector3(width, 0.06, depth), Color(0.55, 0.42, 0.30), false)
	for s in [-1.0, 1.0]:
		main.box(xf, Vector3(s * (half - 0.12), GROUND_H * 0.5, -depth * 0.5), Vector3(0.24, GROUND_H, depth), stone, true)
		main.box(xf, Vector3(s * (half - 0.45), GROUND_H * 0.5, -0.15), Vector3(0.5, GROUND_H, 0.3), stone, true)
		main.box(xf, Vector3(s * (half - 0.72), 1.3, 0.01), Vector3(0.1, 2.6, 0.06), WOOD, false)
	main.box(xf, Vector3(0, GROUND_H * 0.5, -depth + 0.12), Vector3(width - 0.4, GROUND_H, 0.24), INNER, true)
	main.box(xf, Vector3(0, 2.78, -0.15), Vector3(width - 1.2, 0.44, 0.3), stone, true)
	# طاولة البيع على يمين الداخل، ويبقى الممر واسعاً
	main.box(xf, Vector3(half - 1.15, 0.5, -depth + 1.55), Vector3(1.5, 1.0, 0.55), WOOD.lightened(0.12), true)
	var deco: StaticBatch = detail if detail != null else main
	for row in range(3):
		var y := 0.75 + row * 0.6
		deco.box(xf, Vector3(0, y, -depth + 0.4), Vector3(width - 0.6, 0.06, 0.34), WOOD, false)
		var x := -half + 0.5
		var k := variant + row
		while x < half - 0.45:
			var tall := 0.22 + 0.06 * (k % 3)
			deco.box(xf, Vector3(x, y + 0.03 + tall * 0.5, -depth + 0.42), Vector3(0.24, tall, 0.22), PANES[k % PANES.size()].lerp(INNER, 0.25), false)
			x += 0.36
			k += 1
	# أكياس بن وبهارات وزبيب قرب المدخل
	var goods := [Color(0.35, 0.20, 0.10), Color(0.80, 0.30, 0.10), Color(0.88, 0.66, 0.15), Color(0.38, 0.16, 0.26)]
	for i in range(3):
		var at := Vector3(-half + 0.62, 0, -0.9 - i * 0.72)
		deco.cylinder(xf, at + Vector3(0, 0.3, 0), 0.27, 0.31, 0.6, Color(0.66, 0.55, 0.38), false)
		deco.sphere(xf, at + Vector3(0, 0.6, 0), 0.25, 0.24, goods[(i + variant) % goods.size()])
	deco.box(xf, Vector3(0, 2.92, -depth * 0.5), Vector3(0.5, 0.06, 0.5), Color(1.0, 0.93, 0.7), false)
