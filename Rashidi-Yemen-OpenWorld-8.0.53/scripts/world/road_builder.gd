class_name RoadBuilder
extends Node3D
## كل الشوارع: أسفلت متشقق، أرصفة داخل المدن وأكتاف حصى خارجها، مطبات وحفر محسوسة،
## رمل زاحف وجدران حجرية على مداخل المدن والقرى.

const SIDEWALK := Color(0.60, 0.56, 0.50)
const CURB := Color(0.44, 0.42, 0.38)
const GRAVEL := Color(0.56, 0.47, 0.35)
const WHITE := Color(0.78, 0.77, 0.72)
const YELLOW := Color(0.80, 0.63, 0.18)
const STONE := Color(0.60, 0.50, 0.38)
const SURFACE := "res://assets/textures/road_surface.png"
const TILE_M := 16.0
const BUMP_HALF := 0.9 # نصف عرض المطب باتجاه السير (م)
const BUMP_H := 0.13
const HOLE_DEPTH := 0.09
const CELL := 16.0

# [المحور: 0 شمال-جنوب / 1 شرق-غرب، الموضع، البداية، النهاية، العرض]
const CENTER_ROADS := [
	[0, 0.0, -1920.0, 1920.0, 14.0], # خط السفر الرئيسي شمال-جنوب (صعدة - عمران - صنعاء - ذمار - إب - عدن)
	[0, -75.0, -139.0, 139.0, 8.0],
	[0, 75.0, -139.0, 139.0, 8.0],
	[1, 0.0, -1920.0, 1920.0, 14.0], # خط السفر الرئيسي شرق-غرب (الحديدة - صنعاء - مأرب - حضرموت)
	[1, -75.0, -139.0, 139.0, 8.0],
	[1, 75.0, -139.0, 139.0, 8.0],
	[0, -290.0, -295.0, 85.0, 10.0],
	[0, 290.0, -295.0, 85.0, 10.0],
	[1, -290.0, -295.0, 295.0, 10.0],
	[0, 190.0, -295.0, 0.0, 8.0],
	[0, -190.0, -295.0, 0.0, 8.0],
	[0, -139.0, -143.0, 143.0, 8.0],
	[0, 139.0, -143.0, 143.0, 8.0],
	[1, -139.0, -143.0, 143.0, 8.0],
	[1, 139.0, -143.0, 143.0, 8.0],
	[0, -60.0, -374.0, -206.0, 6.0],
	[1, -350.0, -84.0, 84.0, 6.0],
	[0, -36.0, -374.0, -206.0, 6.0],
	[1, -326.0, -84.0, 84.0, 6.0],
	[0, 36.0, -374.0, -206.0, 6.0],
	[1, -254.0, -84.0, 84.0, 6.0],
	[0, 60.0, -374.0, -206.0, 6.0],
	[1, -230.0, -84.0, 84.0, 6.0],
	[0, 230.0, -84.0, 84.0, 6.0],
	[1, -60.0, 206.0, 374.0, 6.0],
	[0, 254.0, -84.0, 84.0, 6.0],
	[1, -36.0, 206.0, 374.0, 6.0],
	[0, 326.0, -84.0, 84.0, 6.0],
	[1, 36.0, 206.0, 374.0, 6.0],
	[0, 350.0, -84.0, 84.0, 6.0],
	[1, 60.0, 206.0, 374.0, 6.0],
	[0, -350.0, -84.0, 84.0, 6.0],
	[1, -60.0, -374.0, -206.0, 6.0],
	[0, -326.0, -84.0, 84.0, 6.0],
	[1, -36.0, -374.0, -206.0, 6.0],
	[0, -254.0, -84.0, 84.0, 6.0],
	[1, 36.0, -374.0, -206.0, 6.0],
	[0, -230.0, -84.0, 84.0, 6.0],
	[1, 60.0, -374.0, -206.0, 6.0],
]

# فروع تصل المدن البعيدة بالخطين الرئيسيين
const BRANCHES := [
	[0, 840.0, -110.0, 0.0, 11.0], # مأرب
	[0, 1720.0, 0.0, 210.0, 11.0], # المكلا
	[0, -1540.0, 0.0, 90.0, 11.0], # الحديدة
	[1, -680.0, -760.0, -110.0, 10.0], [0, -760.0, -710.0, -680.0, 10.0], # حجة
	[1, 1280.0, -670.0, -110.0, 11.0], # تعز
	[1, 680.0, 110.0, 1140.0, 10.0], [0, 1140.0, 680.0, 870.0, 10.0], # شبوة
]

static var ROADS: Array = _make_roads()
static var BUMPS: Array = []   # [x, z, المحور، نصف عرض الطريق]
static var HOLES: Array = []   # [x, z, نصف القطر]
static var _grid: Dictionary = {}

var _batch: StaticBatch = null
var _road_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _air_dust: CPUParticles3D = null
var build_complete := false
signal build_completed

static func _make_roads() -> Array:
	var out: Array = CENTER_ROADS.duplicate()
	out.append_array(BRANCHES)
	# شوارع كل مدينة محسوبة من موقعها: تقاطع في الوسط وطريق دائري خارج المباني
	for c in YemenWorld.CITIES:
		var p: Vector3 = c["pos"]
		if absf(p.x) > 1.0:
			out.append([0, p.x, p.z - 110.0, p.z + 110.0, 10.0])
		out.append([1, p.z, p.x - 110.0, p.x + 110.0, 10.0])
		for s in [-1.0, 1.0]:
			out.append([0, p.x + s * 110.0, p.z - 114.0, p.z + 114.0, 8.0])
			out.append([1, p.z + s * 110.0, p.x - 114.0, p.x + 114.0, 8.0])
	# طريق ترابي مسفلت من أقرب شارع إلى كل قرية
	var main_count := out.size()
	for v in YemenWorld.VILLAGES:
		var p: Vector3 = v["pos"]
		var best := []
		var best_d := INF
		for i in range(main_count):
			var r: Array = out[i]
			var along: float = p.z if r[0] == 0 else p.x
			var across: float = p.x if r[0] == 0 else p.z
			if along < r[2] or along > r[3]:
				continue
			var d := absf(across - float(r[1]))
			if d < best_d:
				best_d = d
				best = r
		if best.is_empty() or best_d < 4.0:
			continue
		var axis := 1 if best[0] == 0 else 0
		var here: float = p.x if axis == 1 else p.z
		var there: float = best[1]
		var far := here + (8.0 if here > there else -8.0)
		out.append([axis, p.z if axis == 1 else p.x, minf(there, far), maxf(there, far), 6.0])
	return out

static func on_road(x: float, z: float) -> bool:
	for r in ROADS:
		var across: float = x if r[0] == 0 else z
		var along: float = z if r[0] == 0 else x
		if absf(across - float(r[1])) <= float(r[4]) * 0.5 and along >= r[2] and along <= r[3]:
			return true
	return false

## ارتفاع سطح الطريق الإضافي (موجب للمطب، سالب للحفرة) — تقرؤه المركبات.
static func surface_offset(x: float, z: float) -> float:
	var cell: Array = _grid.get(Vector2i(floori(x / CELL), floori(z / CELL)), [])
	for item in cell:
		if item.size() == 4:
			var d: float = absf((z - item[1]) if item[2] == 0 else (x - item[0]))
			var side: float = absf((x - item[0]) if item[2] == 0 else (z - item[1]))
			if d < BUMP_HALF and side <= item[3]:
				return BUMP_H * 0.5 * (1.0 + cos(PI * d / BUMP_HALF))
		else:
			var q := Vector2(x - item[0], z - item[1]).length()
			if q < item[2]:
				return -HOLE_DEPTH * (1.0 - pow(q / item[2], 2.0))
	return 0.0

static func _register(item: Array, x: float, z: float, reach: float) -> void:
	for cx in range(floori((x - reach) / CELL), floori((x + reach) / CELL) + 1):
		for cz in range(floori((z - reach) / CELL), floori((z + reach) / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(item)

func _ready() -> void:
	_rng.seed = 8029 # نفس الطرق على كل الهواتف
	BUMPS.clear()
	HOLES.clear()
	_grid.clear()
	_road_mat = StandardMaterial3D.new()
	_road_mat.albedo_texture = load(SURFACE)
	_road_mat.roughness = 0.96
	_road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_batch = StaticBatch.new(self)
	_batch.CHUNK_OVERRIDE = 1.0
	for i in range(ROADS.size()):
		var r: Array = ROADS[i]
		_road(r[0], r[1], r[2], r[3], r[4])
		# لا ننشئ كل قطع الطرق والأرصفة في إطار واحد على الهواتف القديمة.
		if i % 3 == 2:
			await get_tree().process_frame
	_batch.commit(0.0, false)
	await get_tree().process_frame
	var extra := StaticBatch.new(self)
	_build_bumps(extra)
	_build_holes(extra)
	_build_sand_drifts(extra)
	await get_tree().process_frame
	_build_walls(extra)
	extra.commit(260.0, false)
	_build_sanaa_street_signs()
	_setup_air_dust()
	build_complete = true
	build_completed.emit()

# مواضع تقاطع الطريق مع الطرق المتعامدة: [المركز، نصف العرض]
func _crossings(axis: int, pos: float, from: float, to: float) -> Array:
	var out := []
	for o in ROADS:
		if o[0] != axis and pos >= o[2] and pos <= o[3] and o[1] >= from and o[1] <= to:
			out.append([o[1], o[4] * 0.5])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

static func _in_town(x: float, z: float) -> bool:
	if absf(x) < 380.0 and z > -385.0 and z < 305.0:
		return true
	for c in YemenWorld.CITIES:
		var p: Vector3 = c["pos"]
		if absf(x - p.x) < 122.0 and absf(z - p.z) < 122.0:
			return true
	return false

static func _at(axis: int, pos: float, along: float, y: float) -> Vector3:
	return Vector3(pos, y, along) if axis == 0 else Vector3(along, y, pos)

func _road(axis: int, pos: float, from: float, to: float, width: float) -> void:
	var half := width * 0.5
	var cuts := _crossings(axis, pos, from, to)
	# طريق شمال-جنوب يبقى أسفلته متصلاً، والمتعامد يُقطع لتجنب وميض الأسطح
	if axis == 0:
		_asphalt(axis, pos, from, to, width)
	var gaps := []
	for c in cuts:
		gaps.append([c[0] - c[1], c[0] + c[1]])
	var start := from
	for g in gaps + [[to, to]]:
		var end: float = g[0]
		if end - start > 0.5:
			if axis == 1:
				_asphalt(axis, pos, start, end, width)
			_edges(axis, pos, start, end, half)
			var x := start + 5.0
			while x + 3.0 < end - 4.0:
				# الخطوط باهتة ومقطوعة في أماكن بفعل الزمن
				if _rng.randf() > 0.12:
					_strip(axis, pos, x, x + _rng.randf_range(2.2, 3.0), 0.18, 0.062, YELLOW.darkened(_rng.randf() * 0.25))
				x += 6.0
		start = maxf(start, g[1])
	for c in cuts:
		# ممرات المشاة عند التقاطعات الرئيسية فقط حتى لا تزدحم الأحياء
		if width < 8.0 or c[1] < 4.0 or not _in_town(_at(axis, pos, c[0], 0).x, _at(axis, pos, c[0], 0).z):
			continue
		for s in [-1.0, 1.0]:
			var at: float = c[0] + s * (c[1] + 2.2)
			if at < from or at > to:
				continue
			var k := -half + 1.2
			while k <= half - 1.2:
				_strip(axis, pos + k, at - 1.2, at + 1.2, 0.6, 0.063, WHITE)
				k += 1.2

# داخل المدن رصيف وحافة، وخارجها كتف من الحصى
func _edges(axis: int, pos: float, a: float, b: float, half: float) -> void:
	var from := a
	while from < b - 0.01:
		var to := minf(b, from + 20.0)
		var mid := _at(axis, pos, (from + to) * 0.5, 0)
		var town := _in_town(mid.x, mid.z)
		for s in [-1.0, 1.0]:
			if town:
				_strip(axis, pos + s * (half + 1.0), from, to, 2.0, 0.07, SIDEWALK.darkened(_rng.randf() * 0.07))
				_strip(axis, pos + s * (half + 0.11), from, to, 0.22, 0.105, CURB)
			else:
				_strip(axis, pos + s * (half + 0.8), from, to, 1.6 + _rng.randf() * 0.5, 0.022 + _rng.randf() * 0.004, GRAVEL.darkened(_rng.randf() * 0.1))
			_strip(axis, pos + s * (half - 0.55), from, to, 0.13, 0.06, WHITE.darkened(_rng.randf() * 0.2))
		from = to

# سطح الأسفلت المنقوش: العرض كامل الصورة، والطول يتكرر كل 16 م
func _asphalt(axis: int, pos: float, a: float, b: float, width: float) -> void:
	var y := 0.05 if axis == 0 else 0.052
	var from := a
	while from < b - 0.01:
		var to := minf(b, from + 48.0)
		var h := width * 0.5
		var pts := [_at(axis, pos - h, from, y), _at(axis, pos + h, from, y), _at(axis, pos + h, to, y), _at(axis, pos - h, to, y)]
		var uv := PackedVector2Array([Vector2(0, from / TILE_M), Vector2(1, from / TILE_M), Vector2(1, to / TILE_M), Vector2(0, to / TILE_M)])
		# محور شرق-غرب معكوس الاتجاه فنعكس ترتيب المثلثات
		var idx := PackedInt32Array([0, 1, 2, 0, 2, 3]) if axis == 0 else PackedInt32Array([0, 2, 1, 0, 3, 2])
		_mesh(_batch, PackedVector3Array(pts), uv, idx, Color.WHITE, _road_mat)
		from = to

func _mesh(batch: StaticBatch, v: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array, color: Color, mat: Material = null) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	# نسبةً إلى أول رأس حتى يُوضع كل شكل في قطاعه الصحيح (وإلا أخفاه مدى الرؤية)
	var origin := v[0]
	for i in range(v.size()):
		v[i] -= origin
	arrays[Mesh.ARRAY_VERTEX] = v
	batch._append(arrays, Transform3D(Basis.IDENTITY, origin), color, mat, 0.0, Vector2.ONE)

# شريط مقسّم إلى قطع قصيرة
func _strip(axis: int, pos: float, a: float, b: float, width: float, top: float, color: Color) -> void:
	var from := a
	while from < b - 0.01:
		var to := minf(b, from + 50.0)
		var center := _at(axis, pos, (from + to) * 0.5, top - 0.01)
		var size := Vector3(width, 0.02, to - from) if axis == 0 else Vector3(to - from, 0.02, width)
		_batch.box(Transform3D.IDENTITY, center, size, color, false)
		from = to

# ---------------------------------------------------------------- المطبات

# هل الموضع على هذا الطريق خالٍ من تقاطع؟
func _clear_of_crossings(axis: int, pos: float, along: float, from: float, to: float) -> bool:
	if along < from + 6.0 or along > to - 6.0:
		return false
	for c in _crossings(axis, pos, from, to):
		if absf(along - float(c[0])) < float(c[1]) + 4.0:
			return false
	return true

func _bump_sites() -> Array:
	var sites := [] # [المحور، الموضع، على طول الطريق]
	# مداخل صنعاء
	for a in [-112.0, 112.0]:
		sites.append([0, 0.0, a])
		sites.append([1, 0.0, a])
	# مداخل كل مدينة على طريقيها
	for c in YemenWorld.CITIES:
		var p: Vector3 = c["pos"]
		for s in [-1.0, 1.0]:
			sites.append([0, p.x, p.z + s * 128.0])
			sites.append([0, p.x, p.z + s * 58.0])
			sites.append([1, p.z, p.x + s * 62.0])
	# قرب القرى ومحطات الوقود
	for list in [YemenWorld.VILLAGES, YemenWorld.GAS_STATIONS]:
		for v in list:
			var p: Vector3 = v["pos"]
			for s in [-1.0, 1.0]:
				sites.append([0, 0.0, p.z + s * 24.0] if absf(p.x) < 135.0 else [1, 0.0, p.x + s * 24.0] if absf(p.z) < 135.0 else [-1, 0.0, 0.0])
				sites.append([2, p.x, p.z])
	return sites

func _build_bumps(batch: StaticBatch) -> void:
	for site in _bump_sites():
		if site[0] == 2:
			# على طريق القرية نفسه
			for r in ROADS:
				var across: float = site[2] if r[0] == 1 else site[1]
				if r[4] == 6.0 and absf(across - float(r[1])) < 0.5:
					var end_near: float = site[1] if r[0] == 1 else site[2]
					var at: float = end_near + (18.0 if (float(r[2]) + float(r[3])) * 0.5 > end_near else -18.0)
					_add_bump(batch, r[0], r[1], at, r[2], r[3], r[4])
			continue
		for r in ROADS:
			if r[0] == site[0] and absf(float(r[1]) - float(site[1])) < 0.5 and site[2] >= r[2] and site[2] <= r[3]:
				_add_bump(batch, r[0], r[1], site[2], r[2], r[3], r[4])
				break

func _add_bump(batch: StaticBatch, axis: int, pos: float, along: float, from: float, to: float, width: float) -> void:
	if not _clear_of_crossings(axis, pos, along, from, to):
		return
	var at := _at(axis, pos, along, 0)
	for other in BUMPS:
		if Vector2(at.x - other[0], at.z - other[1]).length() < 14.0:
			return
	var half := width * 0.5 - 0.15
	var item := [at.x, at.z, axis, half]
	BUMPS.append(item)
	_register(item, at.x, at.z, half + BUMP_HALF)
	# مقطع مقوّس بخطوط صفراء وسوداء
	var stripes := int(ceil(half * 2.0 / 0.55))
	var sw := half * 2.0 / stripes
	const SEG := 8
	for i in range(stripes):
		var color := Color(0.92, 0.72, 0.10) if i % 2 == 0 else Color(0.09, 0.09, 0.09)
		var a0 := pos - half + i * sw
		var v := PackedVector3Array()
		var uv := PackedVector2Array()
		var idx := PackedInt32Array()
		for k in range(SEG + 1):
			var d := -BUMP_HALF + 2.0 * BUMP_HALF * k / SEG
			var y := 0.054 + BUMP_H * 0.5 * (1.0 + cos(PI * d / BUMP_HALF))
			v.append(_at(axis, a0, along + d, y))
			v.append(_at(axis, a0 + sw, along + d, y))
			uv.append(Vector2.ZERO)
			uv.append(Vector2.ZERO)
		for k in range(SEG):
			var b := k * 2
			if axis == 0:
				idx.append_array([b, b + 1, b + 3, b, b + 3, b + 2])
			else:
				idx.append_array([b, b + 3, b + 1, b, b + 2, b + 3])
		_mesh(batch, v, uv, idx, color)
	# لوحة تحذير قبل المطب
	var side := half + 1.3
	var post := _at(axis, pos + side, along - 5.0, 0)
	batch.box(Transform3D.IDENTITY, post + Vector3(0, 0.95, 0), Vector3(0.09, 1.9, 0.09), Color(0.35, 0.36, 0.38), false)
	batch.box(Transform3D.IDENTITY, post + Vector3(0, 2.05, 0), Vector3(0.62, 0.62, 0.62) * Vector3(0.1 if axis == 1 else 1.0, 1.0, 0.1 if axis == 0 else 1.0), Color(0.93, 0.70, 0.08), false)
	var text := Label3D.new()
	text.text = "مطب"
	text.font_size = 56
	text.pixel_size = 0.0055
	text.modulate = Color(0.05, 0.05, 0.05)
	text.outline_size = 0
	text.double_sided = false
	var face := Vector3(0, 0, -0.04) if axis == 0 else Vector3(-0.04, 0, 0)
	text.position = post + Vector3(0, 2.05, 0) + face
	text.rotation.y = PI if axis == 0 else -PI * 0.5
	text.visibility_range_end = 45.0
	add_child(text)

# ---------------------------------------------------------------- الحفر والرمل

func _disc(batch: StaticBatch, center: Vector3, rx: float, rz: float, color: Color) -> void:
	var v := PackedVector3Array([center])
	var uv := PackedVector2Array([Vector2.ZERO])
	var idx := PackedInt32Array()
	const N := 11
	for i in range(N):
		var a := TAU * i / N
		var k := _rng.randf_range(0.6, 1.15)
		v.append(center + Vector3(cos(a) * rx * k, 0, sin(a) * rz * k))
		uv.append(Vector2.ZERO)
	for i in range(N):
		idx.append_array([0, 1 + i, 1 + (i + 1) % N])
	_mesh(batch, v, uv, idx, color)

func _build_holes(batch: StaticBatch) -> void:
	for r in ROADS:
		var length: float = r[3] - r[2]
		for i in range(int(length / 140.0)):
			var along := _rng.randf_range(r[2] + 10.0, r[3] - 10.0)
			var side := _rng.randf_range(-1.0, 1.0) * (float(r[4]) * 0.5 - 1.4)
			var radius := _rng.randf_range(0.45, 0.85)
			if not _clear_of_crossings(r[0], r[1], along, r[2], r[3]):
				continue
			var at := _at(r[0], float(r[1]) + side, along, 0.056)
			var item := [at.x, at.z, radius]
			HOLES.append(item)
			_register(item, at.x, at.z, radius)
			_disc(batch, at, radius * 1.25, radius * 1.25, Color(0.36, 0.30, 0.23))
			_disc(batch, at + Vector3(0, 0.003, 0), radius * 0.8, radius * 0.8, Color(0.09, 0.075, 0.06))

func _build_sand_drifts(batch: StaticBatch) -> void:
	for r in ROADS:
		var length: float = r[3] - r[2]
		for i in range(int(length / 55.0)):
			var along := _rng.randf_range(r[2], r[3])
			var s := 1.0 if _rng.randf() < 0.5 else -1.0
			var at := _at(r[0], float(r[1]) + s * (float(r[4]) * 0.5 - 0.2), along, 0.066 + _rng.randf() * 0.004)
			if _in_town(at.x, at.z) and _rng.randf() < 0.6:
				continue
			var long := _rng.randf_range(1.5, 4.5)
			var wide := _rng.randf_range(0.5, 1.3)
			_disc(batch, at, wide if r[0] == 0 else long, long if r[0] == 0 else wide, Color(0.70, 0.58, 0.41).darkened(_rng.randf() * 0.08))

# ---------------------------------------------------------------- الجدران

func _wall_allowed(p: Vector3, own: int) -> bool:
	for i in range(ROADS.size()):
		if i == own:
			continue
		var r: Array = ROADS[i]
		var across: float = p.x if r[0] == 0 else p.z
		var along: float = p.z if r[0] == 0 else p.x
		if absf(across - float(r[1])) < float(r[4]) * 0.5 + 3.0 and along > r[2] - 3.0 and along < r[3] + 3.0:
			return false
	for g in YemenWorld.GAS_STATIONS:
		if (g["pos"] as Vector3).distance_to(p) < 34.0:
			return false
	for v in YemenWorld.VILLAGES:
		if (v["pos"] as Vector3).distance_to(p) < 24.0:
			return false
	return not (absf(p.x) < 150.0 and absf(p.z) < 150.0)

# قطعة سور حجري: أحجار غير متساوية وتاج، وتصادم واحد
func _wall(batch: StaticBatch, axis: int, pos: float, along: float, length: float) -> void:
	var center := _at(axis, pos, along, 0)
	var size := Vector3(0.45, 1.15, length) if axis == 0 else Vector3(length, 1.15, 0.45)
	batch.add_collider(Transform3D(Basis.IDENTITY, center + Vector3(0, 0.575, 0)), size)
	var step := length / 5.0
	for i in range(5):
		var h := _rng.randf_range(0.85, 1.15)
		var c := _at(axis, pos, along - length * 0.5 + step * (i + 0.5), h * 0.5)
		var sz := Vector3(_rng.randf_range(0.4, 0.5), h, step - 0.04) if axis == 0 else Vector3(step - 0.04, h, _rng.randf_range(0.4, 0.5))
		var tone := STONE.lightened(_rng.randf() * 0.16).darkened(_rng.randf() * 0.14)
		batch.box(Transform3D.IDENTITY, c, sz, tone, false)
		batch.box(Transform3D.IDENTITY, c + Vector3(0, h * 0.5 + 0.05, 0), Vector3(sz.x + 0.08, 0.1, sz.z + 0.02) if axis == 0 else Vector3(sz.x + 0.02, 0.1, sz.z + 0.08), tone.darkened(0.2), false)

func _wall_run(batch: StaticBatch, axis: int, pos: float, a: float, b: float) -> void:
	var half := 4.0
	var own := -1
	for i in range(ROADS.size()):
		var r: Array = ROADS[i]
		if r[0] == axis and absf(float(r[1]) - pos) < 0.5 and r[2] <= (a + b) * 0.5 and r[3] >= (a + b) * 0.5:
			half = float(r[4]) * 0.5
			own = i
			break
	if own < 0:
		return
	var along := a + 3.0
	var n := 0
	while along < b - 3.0:
		for s in [-1.0, 1.0]:
			var p: float = pos + s * (half + 3.0)
			# فتحة كل رابع قطعة للخروج إلى الصحراء
			if (n + (1 if s > 0 else 0)) % 4 != 3 and _wall_allowed(_at(axis, p, along - 2.6, 0), own) \
					and _wall_allowed(_at(axis, p, along + 2.6, 0), own) and _wall_allowed(_at(axis, p, along, 0), own):
				_wall(batch, axis, p, along, 5.6)
		along += 6.0
		n += 1

func _build_walls(batch: StaticBatch) -> void:
	for c in YemenWorld.CITIES:
		var p: Vector3 = c["pos"]
		for s in [-1.0, 1.0]:
			_wall_run(batch, 0, p.x, minf(p.z + s * 134.0, p.z + s * 182.0), maxf(p.z + s * 134.0, p.z + s * 182.0))
	for r in ROADS:
		if r[4] == 6.0 and not (absf(r[1]) < 385.0 and absf(r[2]) < 385.0 and absf(r[3]) < 385.0):
			_wall_run(batch, r[0], r[1], r[2], r[3])
	for a in [-1.0, 1.0]:
		_wall_run(batch, 0, 0.0, minf(a * 390.0, a * 440.0), maxf(a * 390.0, a * 440.0))

# ---------------------------------------------------------------- غبار الجو

func _setup_air_dust() -> void:
	if PerfOptimizer.is_low_end() or GameState.graphics_quality == 0 or GameState.weather != 0:
		return
	_air_dust = VehicleDust.create(36, 0.9, 3.2, Color(0.80, 0.66, 0.45, 0.16))
	_air_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_air_dust.emission_box_extents = Vector3(24, 0.3, 24)
	_air_dust.direction = Vector3(1.0, 0.04, 0.35)
	_air_dust.spread = 12.0
	_air_dust.initial_velocity_min = 2.0
	_air_dust.initial_velocity_max = 4.5
	_air_dust.gravity = Vector3.ZERO
	_air_dust.emitting = true
	add_child(_air_dust)

func _process(_delta: float) -> void:
	if _air_dust == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_air_dust.global_position = Vector3(cam.global_position.x, 0.5, cam.global_position.z)

# لافتات ومظلات محلات يمنية بطابع شوارع صنعاء داخل المركز
func _build_sanaa_street_signs() -> void:
	var spots := [
		{"pos": Vector3(-11.5, 0.0, -28.0), "rot": 90.0, "text": "بهارات صنعاء", "awning": Color(0.68, 0.16, 0.14)},
		{"pos": Vector3(11.5, 0.0, -28.0), "rot": -90.0, "text": "صيدلية الوادي", "awning": Color(0.11, 0.40, 0.25)},
		{"pos": Vector3(-11.5, 0.0, 26.0), "rot": 90.0, "text": "زبيب ولوز خولان", "awning": Color(0.76, 0.50, 0.14)},
		{"pos": Vector3(11.5, 0.0, 26.0), "rot": -90.0, "text": "مخبز السلام • خبز يومي", "awning": Color(0.14, 0.31, 0.56)},
		{"pos": Vector3(-28.0, 0.0, -11.5), "rot": 0.0, "text": "سوق الملح • عقيق وفضة", "awning": Color(0.45, 0.24, 0.14)},
		{"pos": Vector3(28.0, 0.0, -11.5), "rot": 0.0, "text": "سمسرة القهوة اليمنية", "awning": Color(0.68, 0.16, 0.14)},
		{"pos": Vector3(-28.0, 0.0, 11.5), "rot": 180.0, "text": "مطعم الديمة • أكلات شعبية", "awning": Color(0.11, 0.40, 0.25)},
		{"pos": Vector3(28.0, 0.0, 11.5), "rot": 180.0, "text": "بقالة باب اليمن", "awning": Color(0.76, 0.50, 0.14)},
	]
	var holder := Node3D.new()
	holder.name = "SanaaLocalShopSigns"
	add_child(holder)
	# محل حقيقي يُدخَل تحت كل لافتة
	var shops := StaticBatch.new(self)
	var shop_detail: StaticBatch = null if PerfOptimizer.is_low_end() else StaticBatch.new(self)
	for i in range(spots.size()):
		var yaw := deg_to_rad(float(spots[i]["rot"]))
		var face := Transform3D(Basis(Vector3.UP, yaw), spots[i]["pos"] as Vector3)
		SanaaHouse.build(shops, shop_detail, face * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.09)), 4.4, 5.0, 2 + i % 2, i, true)
	shops.commit(0.0)
	if shop_detail != null:
		shop_detail.commit(110.0, false)
	for spot in spots:
		var node := Node3D.new()
		node.position = spot["pos"] as Vector3
		node.rotation_degrees = Vector3(0.0, float(spot["rot"]), 0.0)
		holder.add_child(node)
		var awning := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(4.2, 0.15, 1.8)
		awning.mesh = am
		awning.position = Vector3(0.0, 2.7, 0.55)
		awning.rotation_degrees = Vector3(14.0, 0.0, 0.0)
		var amat := StandardMaterial3D.new()
		amat.albedo_color = spot["awning"] as Color
		amat.roughness = 0.88
		awning.material_override = amat
		awning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		awning.visibility_range_end = 180.0
		node.add_child(awning)
		var board := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(4.0, 0.78, 0.16)
		board.mesh = bm
		board.position = Vector3(0.0, 3.3, 0.0)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.08, 0.21, 0.17)
		bmat.roughness = 0.74
		board.material_override = bmat
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		board.visibility_range_end = 200.0
		node.add_child(board)
		var lbl := Label3D.new()
		lbl.text = str(spot["text"])
		lbl.font_size = 32
		lbl.pixel_size = 0.0085
		lbl.outline_size = 6
		lbl.modulate = Color(1.0, 0.94, 0.74)
		lbl.position = Vector3(0.0, 3.3, 0.11)
		lbl.visibility_range_end = 150.0
		node.add_child(lbl)
