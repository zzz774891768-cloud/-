class_name TownBuilding
extends RefCounted
## مبانٍ تُدخل بشكل المجسمات القديمة: باب مفتوح ونوافذ وطوابق ودرج وأثاث.
## كل الأشكال تدخل في StaticBatch واحد، فيُرسم الحي كله بأوامر رسم قليلة.

const H := 3.2 # ارتفاع الطابق
const T := 0.3 # سماكة الجدار
const DOOR_W := 2.2
const DOOR_H := 2.6
const MAX_ACCESS := 4 # الطوابق التي يمكن صعودها، وما فوقها واجهة فقط
const MIN_SIDE := 8.0

const WOOD := Color(0.45, 0.29, 0.16)
const WHITE := Color(0.92, 0.91, 0.87)
const GREY := Color(0.45, 0.47, 0.53)
const GLASS := Color(0.16, 0.23, 0.29)
const PLINTH := Color(0.28, 0.27, 0.25)
const SILL := Color(0.72, 0.70, 0.65)
const TEAL := Color(0.10, 0.55, 0.55)
const DARK := Color(0.16, 0.17, 0.20)

# w عرض الواجهة، d العمق، h الارتفاع (مقاسات المجسمات الأصلية)
const SPECS := {
	"house_cube_1f": {"w": 8.0, "d": 8.0, "h": 5.6, "floors": 1, "wall": Color(0.87, 0.72, 0.48), "trim": Color(0.95, 0.90, 0.78), "door": Color(0.10, 0.55, 0.55), "win": "small", "roof": "flat", "use": "home"},
	"house_dome": {"w": 8.0, "d": 8.0, "h": 7.6, "floors": 1, "wall": Color(0.95, 0.91, 0.78), "trim": Color(0.85, 0.74, 0.52), "door": Color(0.10, 0.55, 0.55), "win": "small", "roof": "dome", "use": "home"},
	"shop_a": {"w": 13.0, "d": 8.0, "h": 7.0, "wall": Color(0.80, 0.81, 0.83), "trim": Color(0.55, 0.57, 0.62), "win": "punched", "roof": "flat", "use": "shop", "sign": "بقالة"},
	"shop_b": {"w": 8.0, "d": 8.0, "h": 9.0, "wall": Color(0.84, 0.85, 0.87), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.55, 0.57, 0.62), "win": "punched", "roof": "hut", "use": "shop", "sign": "دكان"},
	"corner_shop": {"w": 8.6, "d": 8.2, "h": 7.0, "wall": Color(0.76, 0.80, 0.84), "trim": Color(0.35, 0.55, 0.70), "win": "glass", "roof": "flat", "use": "shop", "sign": "سوبرماركت"},
	"villa": {"w": 11.5, "d": 14.0, "h": 7.0, "wall": Color(0.78, 0.68, 0.54), "base": Color(0.45, 0.28, 0.20), "trim": Color(0.93, 0.90, 0.84), "roofc": Color(0.22, 0.18, 0.16), "win": "punched", "roof": "pitched", "use": "home"},
	"town_house": {"w": 18.8, "d": 8.0, "h": 9.8, "wall": Color(0.72, 0.68, 0.60), "base": Color(0.55, 0.50, 0.44), "trim": Color(0.90, 0.87, 0.80), "roofc": Color(0.55, 0.16, 0.13), "win": "punched", "roof": "pitched", "use": "home"},
	"apartments": {"w": 11.4, "d": 8.0, "h": 19.6, "wall": Color(0.68, 0.33, 0.28), "trim": Color(0.90, 0.85, 0.76), "roofc": Color(0.14, 0.14, 0.18), "win": "punched", "roof": "flat", "use": "home", "balcony": true},
	"old_hotel": {"w": 11.8, "d": 9.8, "h": 13.0, "wall": Color(0.62, 0.62, 0.62), "base": Color(0.45, 0.44, 0.44), "trim": Color(0.82, 0.80, 0.76), "win": "punched", "roof": "gable", "use": "hotel", "sign": "الفندق القديم"},
	"hospital": {"w": 15.2, "d": 22.0, "h": 12.8, "wall": Color(0.82, 0.91, 0.94), "trim": Color(0.35, 0.62, 0.85), "win": "band", "roof": "flat", "use": "hospital", "sign": "المستشفى"},
	"office_a": {"w": 15.0, "d": 11.7, "h": 16.0, "wall": Color(0.85, 0.86, 0.88), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.55, 0.57, 0.62), "win": "band", "roof": "hut", "use": "office"},
	"office_b": {"w": 18.2, "d": 11.1, "h": 15.0, "wall": Color(0.83, 0.84, 0.86), "trim": Color(0.30, 0.32, 0.36), "win": "punched", "roof": "flat", "use": "office", "balcony": true},
	"office_c": {"w": 10.7, "d": 11.6, "h": 18.0, "wall": Color(0.86, 0.87, 0.89), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.55, 0.57, 0.62), "win": "band", "roof": "flat", "use": "office"},
	"office_d": {"w": 17.7, "d": 8.0, "h": 13.0, "wall": Color(0.84, 0.85, 0.87), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.55, 0.57, 0.62), "win": "punched", "roof": "flat", "use": "office"},
	"block_a": {"w": 10.4, "d": 8.0, "h": 12.8, "wall": Color(0.85, 0.86, 0.87), "trim": Color(0.60, 0.62, 0.68), "win": "band", "roof": "flat", "use": "home"},
	"slim_a": {"w": 8.0, "d": 8.0, "h": 24.0, "wall": Color(0.87, 0.87, 0.89), "trim": Color(0.60, 0.62, 0.68), "win": "band", "roof": "flat", "use": "office"},
	"tower_a": {"w": 8.6, "d": 9.5, "h": 38.0, "wall": Color(0.85, 0.86, 0.88), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.55, 0.57, 0.62), "win": "glass", "roof": "hut", "use": "office"},
	"tower_b": {"w": 12.6, "d": 12.6, "h": 32.0, "wall": Color(0.82, 0.83, 0.85), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.55, 0.57, 0.62), "win": "punched", "roof": "green", "use": "office"},
	"tower_c": {"w": 12.9, "d": 12.9, "h": 30.0, "wall": Color(0.82, 0.83, 0.85), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.55, 0.57, 0.62), "win": "glass", "roof": "flat", "use": "office"},
	"tower_d": {"w": 10.9, "d": 10.9, "h": 36.0, "wall": Color(0.90, 0.90, 0.92), "base": Color(0.45, 0.47, 0.53), "trim": Color(0.62, 0.64, 0.70), "win": "glass", "roof": "flat", "use": "office"},
	"tower_tall": {"w": 11.5, "d": 17.6, "h": 45.0, "wall": Color(0.82, 0.72, 0.50), "base": Color(0.68, 0.58, 0.40), "trim": Color(0.94, 0.88, 0.66), "win": "punched", "roof": "spire", "use": "office", "sign": "برج المدينة"},
}

var _b: StaticBatch
var _det: StaticBatch # تفاصيل صغيرة تظهر من قريب (اختيارية)
var _x: Transform3D
var _s: Dictionary
var _architecture_style := "central_stone"
var _w: float
var _d: float

static func footprint(kind: String) -> Vector3:
	var s: Dictionary = SPECS[kind]
	return Vector3(s["w"], s["h"], s["d"])

static func floor_count(kind: String) -> int:
	var s: Dictionary = SPECS[kind]
	return int(s.get("floors", maxi(1, roundi(float(s["h"]) / H))))

# مركز المبنى على الأرض عند xform، والباب في الواجهة +Z
static func build(batch: StaticBatch, parent: Node3D, xform: Transform3D, kind: String, detail: StaticBatch = null, architecture_style: String = "central_stone") -> void:
	var t := TownBuilding.new()
	t._b = batch
	t._det = detail
	t._x = xform
	t._s = SPECS[kind].duplicate(true)
	t._architecture_style = architecture_style
	t._apply_architecture_profile()
	var regional_floors := floor_count(kind)
	if architecture_style in ["sanaani_tower", "hadhrami_tower"]:
		regional_floors = maxi(regional_floors, 3)
	elif architecture_style == "saada_mud":
		regional_floors = maxi(regional_floors, 2)
	t._w = t._s["w"]
	t._d = t._s["d"]
	t._construct(parent, regional_floors)
	var mark := Marker3D.new()
	mark.transform = xform
	mark.set_meta("kind", kind)
	mark.add_to_group("town_buildings")
	parent.add_child(mark)

func _box(pos: Vector3, size: Vector3, color: Color, solid: bool, rot: Vector3 = Vector3.ZERO) -> void:
	_b.box(_x, pos, size, color, solid, null, 0.0, rot)

# يغيّر لوحة الألوان والتفاصيل الأساسية وفق الطراز المحلي للمنطقة.
func _apply_architecture_profile() -> void:
	match _architecture_style:
		"sanaani_tower":
			_s["wall"] = Color(0.78, 0.70, 0.58)
			_s["base"] = Color(0.43, 0.39, 0.33)
			_s["trim"] = Color(0.94, 0.91, 0.83)
			_s["win"] = "small"
			_s["roof"] = "flat"
		"mountain_stone":
			_s["wall"] = Color(0.57, 0.55, 0.50)
			_s["base"] = Color(0.39, 0.38, 0.35)
			_s["trim"] = Color(0.76, 0.73, 0.66)
			_s["win"] = "small"
		"saada_mud", "desert_mud":
			_s["wall"] = Color(0.69, 0.49, 0.33)
			_s["base"] = Color(0.48, 0.34, 0.25)
			_s["trim"] = Color(0.88, 0.76, 0.62)
			_s["win"] = "small"
		"hadhrami_tower":
			_s["wall"] = Color(0.72, 0.48, 0.31)
			_s["base"] = Color(0.55, 0.37, 0.27)
			_s["trim"] = Color(0.95, 0.88, 0.75)
			_s["win"] = "small"
			_s["roof"] = "flat"
		"tihama":
			_s["wall"] = Color(0.84, 0.75, 0.62)
			_s["base"] = Color(0.61, 0.49, 0.37)
			_s["trim"] = Color(0.94, 0.86, 0.72)
		"coastal":
			_s["wall"] = Color(0.83, 0.86, 0.81)
			_s["base"] = Color(0.56, 0.57, 0.53)
			_s["trim"] = Color(0.38, 0.57, 0.62)
		"socotra_stone":
			_s["wall"] = Color(0.70, 0.66, 0.56)
			_s["base"] = Color(0.48, 0.46, 0.40)
			_s["trim"] = Color(0.87, 0.82, 0.70)

# زخارف محلية خفيفة غير صلبة، حتى لا تضيف حواجز أو تغيّر التصادم.
func _regional_details(top: float) -> void:
	var wall: Color = _s["wall"]
	var trim: Color = _s["trim"]
	match _architecture_style:
		"sanaani_tower":
			for f in range(maxi(1, int(ceil(top / H)))):
				var y := f * H + 1.65
				for x in [-_w * 0.32, _w * 0.32]:
					_box(Vector3(x, y, _d * 0.5 + 0.035), Vector3(0.18, 1.15, 0.07), Color(0.20, 0.47, 0.60), false)
					_box(Vector3(x + 0.24, y, _d * 0.5 + 0.04), Vector3(0.08, 1.20, 0.07), Color(0.87, 0.69, 0.34), false)
				_box(Vector3(0, f * H + H - 0.08, _d * 0.5 + 0.05), Vector3(_w + 0.12, 0.12, 0.10), trim, false)
			for x in [-_w * 0.5 + 0.18, _w * 0.5 - 0.18]:
				_box(Vector3(x, top * 0.5, _d * 0.5 + 0.04), Vector3(0.22, maxf(1.0, top), 0.08), trim.darkened(0.08), false)
		"mountain_stone":
			for f in range(3):
				var y := 0.55 + float(f) * 0.48
				for i in range(5):
					var x := -_w * 0.42 + float(i) * (_w * 0.21) + (0.5 if f % 2 == 1 else 0.0)
					_box(Vector3(x, y, _d * 0.5 + 0.04), Vector3(minf(1.45, _w * 0.16), 0.30, 0.08), wall.darkened(0.12 + float((i + f) % 3) * 0.035), false)
		"saada_mud", "desert_mud":
			for f in range(maxi(1, int(ceil(top / H)))):
				_box(Vector3(0, f * H + H - 0.12, _d * 0.5 + 0.04), Vector3(_w + 0.1, 0.10, 0.08), trim, false)
			for x in [-_w * 0.38, _w * 0.38]:
				_box(Vector3(x, 1.55, _d * 0.5 + 0.04), Vector3(0.12, 1.25, 0.08), trim.darkened(0.1), false)
		"hadhrami_tower":
			for f in range(maxi(1, int(ceil(top / H)))):
				var y := f * H + H - 0.10
				for side in range(4):
					if side == 0 or side == 1:
						_box(Vector3(0, y, (_d * 0.5 + 0.05) * (1.0 if side == 0 else -1.0)), Vector3(_w + 0.12, 0.16, 0.10), trim, false)
					else:
						_box(Vector3((_w * 0.5 + 0.05) * (1.0 if side == 3 else -1.0), y, 0), Vector3(0.10, 0.16, _d + 0.12), trim, false)
		"tihama":
			_box(Vector3(0, 3.0, _d * 0.5 + 0.45), Vector3(_w + 1.0, 0.14, 1.0), Color(0.48, 0.32, 0.22), false)
			_box(Vector3(0, 2.86, _d * 0.5 + 0.85), Vector3(_w + 0.8, 0.10, 0.10), trim, false)
		"coastal":
			for x in [-_w * 0.32, _w * 0.32]:
				_box(Vector3(x, 2.5, _d * 0.5 + 0.08), Vector3(0.14, 2.1, 0.12), trim, false)
		"socotra_stone":
			_box(Vector3(0, top + 0.08, 0), Vector3(_w + 0.25, 0.16, _d + 0.25), trim, false)

func _construct(parent: Node3D, floors: int) -> void:
	# فتح الطابق الأول والثاني دائماً مع الدرج على كل الأجهزة وفي LAN لتطابق اللعب؛ توفير الأداء يكون بحذف الديكور فقط.
	var access_limit: int = 2 if (PerfOptimizer.is_low_end() or GameState.is_multiplayer) else MAX_ACCESS
	var access := mini(floors, access_limit)
	var wall: Color = _s["wall"]
	var trim: Color = _s["trim"]
	# أرضية بلا عتبة حتى يدخل اللاعب مباشرة
	_box(Vector3(0, 0.03, 0), Vector3(_w - 0.1, 0.04, _d - 0.1), Color(0.50, 0.46, 0.40), false)
	for f in range(access):
		var y := f * H
		var col: Color = _s.get("base", wall) if f == 0 else wall
		_facade(y, 0, col, f == 0)
		for side in [1, 2, 3]:
			_facade(y, side, col, false)
		# في الأبراج لا يوجد درج من آخر طابق مفتوح إلى الكتلة المغلقة
		if f < access - 1 or floors <= access:
			_stairs(y)
			_slab(y + H)
		else:
			_box(Vector3(0, y + H - 0.1, 0), Vector3(_w - T * 2.0, 0.2, _d - T * 2.0), Color(0.58, 0.55, 0.50), true)
		_furnish(y, f)
		if _det != null:
			_decorate(y, f)
		_band(y + H, trim)
		if f > 0 and _s.has("balcony"):
			_balcony(y)
	var top := access * H
	if floors > access:
		_shell(access, floors, wall, trim)
		top = floors * H
	else:
		_parapet(top, trim)
	_roof(top, floors > access)
	_regional_details(top)
	_entrance(parent)
	if _det != null:
		_decorate_outside(access, top, floors > access)

# جدار واحد: أسفل النافذة وأعلاها ودعامات، والفراغات نوافذ
func _facade(y: float, side: int, color: Color, door: bool) -> void:
	var half := (_w if side < 2 else _d) * 0.5
	var sill := 1.0
	var head := 2.4
	var gap := 1.4
	match str(_s["win"]):
		"small":
			gap = 0.9
		"band":
			gap = 2.2
		"glass":
			sill = 0.6
			head = 2.8
			gap = 2.4
	var spans := [[-half, -DOOR_W * 0.5], [DOOR_W * 0.5, half]] if door else [[-half, half]]
	for sp in spans:
		var a: float = sp[0]
		var b: float = sp[1]
		var len_ := b - a
		var mid := (a + b) * 0.5
		_wall(side, mid, y + sill * 0.5, len_, sill, color, true)
		_wall(side, mid, y + (head + H) * 0.5, len_, H - head, color, true)
		var n := maxi(1, int(len_ / (gap + 1.1)))
		var pier := maxf(0.35, (len_ - n * gap) / float(n + 1))
		var opening := (len_ - pier * (n + 1)) / float(n)
		for i in range(n + 1):
			_wall(side, a + pier * 0.5 + i * (pier + opening), y + (sill + head) * 0.5, pier, head - sill, color, true)
		if str(_s["win"]) == "glass":
			_wall(side, mid, y + sill + 0.04, len_, 0.08, GLASS, false, 0.04)
			_wall(side, mid, y + head - 0.04, len_, 0.08, GLASS, false, 0.04)
	# قاعدة خرسانية داكنة للطابق الأرضي وإطارات بارزة للنوافذ لمظهر معماري واقعي
	if y < 0.1:
		_wall(side, 0.0, 0.22, _w if side < 2 else _d, 0.44, PLINTH, false, 0.04)
	for sp in spans:
		var a2: float = sp[0]
		var b2: float = sp[1]
		_wall(side, (a2 + b2) * 0.5, y + sill - 0.04, b2 - a2, 0.09, SILL, false, 0.06)
		_wall(side, (a2 + b2) * 0.5, y + head + 0.04, b2 - a2, 0.08, SILL.darkened(0.12), false, 0.05)
	if door:
		_wall(side, 0.0, y + (DOOR_H + H) * 0.5, DOOR_W, H - DOOR_H, color, true)
		# إطار باب بارز وعتبة حجرية
		_wall(side, -DOOR_W * 0.5 - 0.06, y + DOOR_H * 0.5, 0.12, DOOR_H, DARK, false, 0.05)
		_wall(side, DOOR_W * 0.5 + 0.06, y + DOOR_H * 0.5, 0.12, DOOR_H, DARK, false, 0.05)
		_wall(side, 0.0, y + DOOR_H + 0.08, DOOR_W + 0.36, 0.16, DARK, false, 0.08)
		_wall(side, 0.0, y + 0.05, DOOR_W + 0.4, 0.10, PLINTH, false, 0.12)

# side: 0 أمام، 1 خلف، 2 يسار، 3 يمين
func _wall(side: int, along: float, y: float, len_: float, h: float, color: Color, solid: bool, out: float = 0.0) -> void:
	if side < 2:
		var z := (_d * 0.5 - T * 0.5 + out) * (1.0 if side == 0 else -1.0)
		_box(Vector3(along, y, z), Vector3(len_, h, T), color, solid)
	else:
		var x := (_w * 0.5 - T * 0.5 + out) * (-1.0 if side == 2 else 1.0)
		_box(Vector3(x, y, along), Vector3(T, h, len_), color, solid)

# الدرج على الجدار الأيسر: يبدأ قرب الباب ويصعد نحو الخلف
func _stair_span() -> Vector2:
	var z0 := _d * 0.5 - 1.9
	return Vector2(z0, z0 - minf(5.6, _d - 3.7))

func _stairs(y: float) -> void:
	var z := _stair_span()
	var x := -_w * 0.5 + T + 0.8
	var run := z.x - z.y
	var n := 10
	for i in range(n):
		var sh := H / n
		_box(Vector3(x, y + sh * (i + 0.5), z.x - run / n * (i + 0.5)), Vector3(1.5, sh, run / n), Color(0.48, 0.42, 0.37), false)
	var angle := atan2(H, run)
	var mid := Vector3(x, y + H * 0.5 - 0.1 / cos(angle), (z.x + z.y) * 0.5)
	_b.add_collider(_x * Transform3D(Basis.from_euler(Vector3(angle, 0, 0)), mid), Vector3(1.5, 0.2, Vector2(run, H).length()))

# سقف الطابق مع فتحة الدرج
func _slab(y: float) -> void:
	var z := _stair_span()
	var col := Color(0.58, 0.55, 0.50)
	var left := -_w * 0.5 + T
	var cut := left + 1.6
	var right := _w * 0.5 - T
	var inner := _d * 0.5 - T
	_box(Vector3((cut + right) * 0.5, y - 0.1, 0), Vector3(right - cut, 0.2, inner * 2.0), col, true)
	_box(Vector3((left + cut) * 0.5, y - 0.1, (z.y - inner) * 0.5), Vector3(cut - left, 0.2, z.y + inner), col, true)
	_box(Vector3((left + cut) * 0.5, y - 0.1, (z.x + inner) * 0.5), Vector3(cut - left, 0.2, inner - z.x), col, true)

func _band(y: float, color: Color) -> void:
	for s in [-1.0, 1.0]:
		_box(Vector3(0, y - 0.1, (_d * 0.5 + 0.08) * s), Vector3(_w + 0.3, 0.2, 0.16), color, false)
		_box(Vector3((_w * 0.5 + 0.08) * s, y - 0.1, 0), Vector3(0.16, 0.2, _d), color, false)

# شرفة أمامية للزينة
func _balcony(y: float) -> void:
	var z := _d * 0.5 + 0.45
	for x in [-_w * 0.25, _w * 0.25]:
		_box(Vector3(x, y + 0.06, z), Vector3(_w * 0.32, 0.1, 0.9), DARK, false)
		_box(Vector3(x, y + 0.95, z + 0.42), Vector3(_w * 0.32, 0.07, 0.07), DARK, false)
		for k in [-0.15, -0.05, 0.05, 0.15]:
			_box(Vector3(x + _w * k, y + 0.5, z + 0.42), Vector3(0.05, 0.9, 0.05), DARK, false)

func _parapet(y: float, color: Color) -> void:
	for s in [-1.0, 1.0]:
		_box(Vector3(0, y + 0.5, (_d * 0.5 - 0.15) * s), Vector3(_w, 1.0, 0.3), color, true)
		_box(Vector3((_w * 0.5 - 0.15) * s, y + 0.5, 0), Vector3(0.3, 1.0, _d - 0.6), color, true)
		# تاج خرساني علوي لسور السطح
		_box(Vector3(0, y + 1.05, (_d * 0.5 - 0.15) * s), Vector3(_w + 0.16, 0.12, 0.42), color.darkened(0.28), false)
		_box(Vector3((_w * 0.5 - 0.15) * s, y + 1.05, 0), Vector3(0.42, 0.12, _d - 0.4), color.darkened(0.28), false)

# الأبراج: الطوابق العليا كتلة مغلقة بنوافذ مرسومة (مضيئة ليلاً)
func _shell(from: int, to: int, wall: Color, trim: Color) -> void:
	var y0 := from * H
	var height := (to - from) * H
	_box(Vector3(0, y0 + height * 0.5 + 0.01, 0), Vector3(_w - 0.05, height, _d - 0.05), wall, true)
	var night := GameState.time_of_day == 2
	var lit := _b.special("glow", Color(1.0, 0.85, 0.52), 1.4)
	var glass := str(_s["win"]) == "glass"
	for f in range(from, to):
		var y := f * H
		for side in range(4):
			var width := _w if side < 2 else _d
			var count := 1 if glass else maxi(2, int(width / 3.0))
			var pane := (width - 1.2) / count
			for i in range(count):
				var along := -width * 0.5 + 0.6 + pane * (i + 0.5)
				var size := Vector2(pane - (0.1 if glass else 1.0), 2.7 if glass else 1.4)
				var pos: Vector3
				var dims: Vector3
				if side < 2:
					pos = Vector3(along, y + 1.7, (_d * 0.5 + 0.01) * (1.0 if side == 0 else -1.0))
					dims = Vector3(size.x, size.y, 0.04)
				else:
					pos = Vector3((_w * 0.5 + 0.01) * (-1.0 if side == 2 else 1.0), y + 1.7, along)
					dims = Vector3(0.04, size.y, size.x)
				if night and (f * 7 + side * 3 + i * 5) % 4 == 0:
					_b.box(_x, pos, dims, Color.WHITE, false, lit)
				else:
					_box(pos, dims, GLASS if glass else Color(0.30, 0.42, 0.55), false)
		if not glass:
			_band(y + H, trim)

func _roof(y: float, tower: bool) -> void:
	var trim: Color = _s["trim"]
	var rc: Color = _s.get("roofc", Color(0.40, 0.41, 0.46))
	match str(_s["roof"]):
		"flat":
			if tower:
				_parapet(y, trim)
			elif _s.has("roofc"):
				_box(Vector3(0, y + 1.02, -_d * 0.5 + 0.15), Vector3(_w + 0.2, 0.14, 0.5), rc, false)
				_box(Vector3(0, y + 1.02, _d * 0.5 - 0.15), Vector3(_w + 0.2, 0.14, 0.5), rc, false)
		"hut":
			_box(Vector3(_w * 0.22, y + 1.1, -_d * 0.22), Vector3(_w * 0.35, 2.2, _d * 0.35), trim, true)
		"dome":
			_b.cylinder(_x, Vector3(1.0, y + 0.35, 0), 2.6, 2.6, 0.7, _s["wall"], false, null, 16)
			_b.sphere(_x, Vector3(1.0, y + 0.7, 0), 2.5, 5.0, Color(0.96, 0.95, 0.90))
			_box(Vector3(1.0, y + 3.5, 0), Vector3(0.12, 0.8, 0.12), Color(0.85, 0.70, 0.25), false)
		"pitched", "gable":
			# سقف مائل مرفوع فوق السترة: السطح تحته يبقى صالحاً للوقوف
			var rise := 1.3
			var lift := 2.3
			var slope := atan2(rise, _d * 0.5)
			var length := Vector2(rise, _d * 0.5).length() + 0.15
			for s in [-1.0, 1.0]:
				_box(Vector3(0, y + lift + rise * 0.5, _d * 0.25 * s), Vector3(_w + 0.4, 0.16, length), rc if _s.has("roofc") else GREY, false, Vector3(slope * s, 0, 0))
				for px in [-1.0, 1.0]:
					_box(Vector3((_w * 0.5 - 0.2) * px, y + lift * 0.5, (_d * 0.5 - 0.2) * s), Vector3(0.2, lift, 0.2), trim, false)
		"green":
			_box(Vector3(0, y + 1.0, 0), Vector3(_w * 0.5, 2.0, _d * 0.5), trim, true)
			_b.cylinder(_x, Vector3(0, y + 3.0, 0), 0.3, _w * 0.3, 2.0, Color(0.25, 0.75, 0.55), false, null, 8)
			_box(Vector3(0, y + 5.0, 0), Vector3(0.14, 2.0, 0.14), DARK, false)
		"spire":
			_parapet(y, trim)
			var size := Vector2(_w * 0.7, _d * 0.6)
			var at := y
			for i in range(3):
				_box(Vector3(0, at + 2.0, 0), Vector3(size.x, 4.0, size.y), _s["wall"] if i % 2 == 0 else trim, true)
				at += 4.0
				size *= 0.62
			_b.cylinder(_x, Vector3(0, at + 3.0, 0), 0.0, 0.7, 6.0, trim, false, null, 8)

# إطار الباب وباب مفتوح للخارج ولافتة ومظلة
func _entrance(parent: Node3D) -> void:
	var z := _d * 0.5
	var door: Color = _s.get("door", WOOD)
	var trim: Color = _s["trim"]
	for s in [-1.0, 1.0]:
		_box(Vector3((DOOR_W * 0.5 + 0.08) * s, DOOR_H * 0.5, z + 0.04), Vector3(0.16, DOOR_H, 0.12), trim, false)
	_box(Vector3(0, DOOR_H + 0.08, z + 0.04), Vector3(DOOR_W + 0.32, 0.16, 0.12), trim, false)
	# الضلفة مفتوحة تماماً على الواجهة حتى لا تسد المدخل
	_box(Vector3(DOOR_W * 0.5 + 0.72, DOOR_H * 0.5, z + 0.14), Vector3(1.1, DOOR_H - 0.1, 0.07), door, false)
	_box(Vector3(0, DOOR_H + 0.35, z + 0.55), Vector3(DOOR_W + 1.2, 0.12, 1.1), door if _s.has("door") else trim, false)
	if _s.has("sign"):
		var label := Label3D.new()
		label.text = _s["sign"]
		label.font_size = 96
		label.pixel_size = 0.007
		label.outline_size = 24
		label.visibility_range_end = 80.0
		label.transform = _x * Transform3D(Basis.IDENTITY, Vector3(0, DOOR_H + 0.85, z + 0.2))
		parent.add_child(label)

# أثاث حسب نوع المبنى، بعيداً عن الدرج والممر أمام الباب
func _furnish(y: float, f: int) -> void:
	var rx := _w * 0.5 - T # حافة الجدار الأيمن
	var bz := -_d * 0.5 + T # حافة الجدار الخلفي
	var use: String = _s["use"]
	var rows := int((_d - 4.0) / 3.0) + 1
	match use:
		"shop":
			if f == 0:
				for i in range(rows):
					var z := bz + 1.1 + i * 2.6
					_box(Vector3(rx - 0.35, y + 0.9, z), Vector3(0.7, 1.8, 2.0), WOOD, true)
					for k in range(3):
						_box(Vector3(rx - 0.75, y + 1.1, z - 0.6 + k * 0.6), Vector3(0.2, 0.35, 0.4), Color.from_hsv(fmod(i * 0.31 + k * 0.17, 1.0), 0.7, 0.9), false)
				_box(Vector3(0.2, y + 0.55, bz + 1.0), Vector3(2.4, 1.1, 0.7), Color(0.30, 0.45, 0.60), true)
			else:
				_home(y, rx, bz)
		"office":
			if f == 0:
				_box(Vector3(0.8, y + 0.55, bz + 1.2), Vector3(3.0, 1.1, 0.7), Color(0.30, 0.32, 0.40), true)
				_box(Vector3(rx - 0.4, y + 0.3, 1.0), Vector3(0.8, 0.6, 2.4), Color(0.20, 0.35, 0.55), true)
			else:
				for i in range(rows):
					var z := bz + 1.3 + i * 2.6
					_box(Vector3(rx - 1.1, y + 0.75, z), Vector3(1.5, 0.08, 0.8), WOOD, false)
					_b.add_collider(_x * Transform3D(Basis.IDENTITY, Vector3(rx - 1.1, y + 0.4, z)), Vector3(1.5, 0.8, 0.8))
					_box(Vector3(rx - 1.1, y + 0.36, z - 0.3), Vector3(1.4, 0.72, 0.06), WOOD.darkened(0.3), false)
					_box(Vector3(rx - 1.1, y + 1.05, z - 0.2), Vector3(0.6, 0.45, 0.06), DARK, false)
					_box(Vector3(rx - 1.1, y + 0.45, z + 0.7), Vector3(0.55, 0.1, 0.55), Color(0.20, 0.35, 0.55), false)
		"hospital":
			for i in range(rows):
				var z := bz + 1.2 + i * 3.0
				_box(Vector3(rx - 1.1, y + 0.4, z), Vector3(2.1, 0.5, 1.0), WHITE, true)
				_box(Vector3(rx - 0.35, y + 0.72, z), Vector3(0.45, 0.14, 0.8), Color(0.60, 0.80, 0.95), false)
			_box(Vector3(0.4, y + 1.7, bz + 0.06), Vector3(1.2, 0.35, 0.06), Color(0.85, 0.12, 0.10), false)
			_box(Vector3(0.4, y + 1.7, bz + 0.07), Vector3(0.35, 1.2, 0.06), Color(0.85, 0.12, 0.10), false)
		"hotel":
			if f == 0:
				_box(Vector3(1.0, y + 0.55, bz + 1.0), Vector3(3.2, 1.1, 0.7), WOOD, true)
				_box(Vector3(rx - 0.55, y + 0.35, 0.8), Vector3(1.1, 0.7, 2.6), Color(0.55, 0.15, 0.15), true)
			else:
				_home(y, rx, bz)
		_:
			if f == 0:
				_box(Vector3(rx - 2.0, y + 0.06, -0.3), Vector3(3.2, 0.02, 3.0), Color(0.55, 0.12, 0.10), false)
				_box(Vector3(rx - 0.55, y + 0.35, -0.3), Vector3(1.0, 0.7, 3.0), Color(0.25, 0.42, 0.50), true)
				_box(Vector3(rx - 0.15, y + 0.95, -0.3), Vector3(0.25, 0.6, 3.0), Color(0.18, 0.32, 0.40), false)
				_box(Vector3(rx - 2.0, y + 0.42, -0.3), Vector3(1.2, 0.1, 0.8), WOOD, false)
				_box(Vector3(1.0, y + 0.5, bz + 0.4), Vector3(2.6, 1.0, 0.7), WHITE, true)
				_box(Vector3(3.0, y + 1.0, bz + 0.4), Vector3(0.9, 2.0, 0.7), Color(0.72, 0.76, 0.80), true)
			else:
				_home(y, rx, bz)

# غرفة نوم
func _home(y: float, rx: float, bz: float) -> void:
	_box(Vector3(rx - 1.3, y + 0.3, bz + 1.6), Vector3(2.2, 0.6, 2.9), WOOD, true)
	_box(Vector3(rx - 1.3, y + 0.66, bz + 1.85), Vector3(2.0, 0.14, 2.2), Color(0.30, 0.45, 0.70), false)
	_box(Vector3(rx - 1.3, y + 0.70, bz + 0.6), Vector3(1.4, 0.16, 0.5), WHITE, false)
	_box(Vector3(rx - 0.45, y + 1.0, _d * 0.5 - 1.6), Vector3(0.8, 2.0, 1.8), WOOD.darkened(0.2), true)

func _dbox(pos: Vector3, size: Vector3, color: Color, _solid: bool) -> void:
	_det.box(_x, pos, size, color, false)

# الدرج يسار المبنى، والأثاث الأساسي يمينه وخلفه
func _decorate(y: float, f: int) -> void:
	var d := Callable(self, "_dbox")
	var rx := _w * 0.5 - T
	var bz := -_d * 0.5 + T
	var front := _d * 0.5 - T
	var n := int(absf(_x.origin.x) + absf(_x.origin.z)) + f
	var use: String = _s["use"]
	HouseProps.lamp(d, Vector3(0.6, y + H - 0.2, 0.0))
	HouseProps.plant(d, Vector3(1.75, y, front - 0.35), true)
	if _w >= 10.0:
		HouseProps.shelf(d, Vector3(-1.6, y, bz + 0.22), false, n)
	match use:
		"home":
			if f == 0 and rx > 4.0:
				HouseProps.majlis(d, Vector3((2.2 + rx) * 0.5, y, front - 0.36), rx - 2.3, false, 1.0, n)
			if _w >= 10.0:
				HouseProps.rug(d, Vector3(-0.3, y, 0.2), Vector2(2.6, 2.2), HouseProps.tone(n, 0.65, 0.5))
				HouseProps.table_set(d, Vector3(-0.3, y, 0.2), n)
		"shop":
			if f == 0:
				HouseProps.sacks(d, Vector3(2.4, y, front - 0.4), n)
				HouseProps.produce(d, Vector3(0.3, y, -0.2), true, n)
		"office":
			HouseProps.cooler(d, Vector3(rx - 0.25, y, front - 0.3))
			if _w >= 10.0:
				HouseProps.rug(d, Vector3(0.2, y, 0.4), Vector2(3.0, 2.4), Color(0.25, 0.32, 0.45))
		"hospital":
			HouseProps.cooler(d, Vector3(rx - 0.25, y, front - 0.3))
			for i in range(3):
				_dbox(Vector3(-1.2 + i * 0.7, y + 0.42, front - 0.4), Vector3(0.55, 0.1, 0.5), Color(0.25, 0.55, 0.75), false)
				_dbox(Vector3(-1.2 + i * 0.7, y + 0.75, front - 0.18), Vector3(0.55, 0.55, 0.08), Color(0.25, 0.55, 0.75), false)
		"hotel":
			HouseProps.rug(d, Vector3(0.4, y, 0.6), Vector2(3.0, 2.6), Color(0.55, 0.14, 0.14))
			HouseProps.table_set(d, Vector3(0.4, y, 0.6), n)

func _decorate_outside(access: int, top: float, tower: bool) -> void:
	var d := Callable(self, "_dbox")
	var z := _d * 0.5
	var n := int(absf(_x.origin.x) + absf(_x.origin.z))
	for s in [-1.0, 1.0]:
		HouseProps.lantern(d, Vector3((DOOR_W * 0.5 + 0.42) * s, 2.15, z + 0.12))
	HouseProps.mat(d, Vector3(0, 0, z + 0.55), n)
	HouseProps.plant(d, Vector3(-DOOR_W * 0.5 - 0.6, 0, z + 0.35), true)
	HouseProps.plant(d, Vector3(DOOR_W * 0.5 + 1.6, 0, z + 0.35))
	if _w >= 11.0:
		HouseProps.bench(d, Vector3(-_w * 0.5 + 1.4, 0, z + 0.45))
	if str(_s["use"]) == "shop":
		HouseProps.produce(d, Vector3(_w * 0.5 - 1.1, 0, z + 0.5), false, n)
	if str(_s["use"]) in ["home", "office", "hotel"]:
		for f in range(1, access):
			for s in [-1.0, 1.0]:
				HouseProps.air_unit(d, Vector3((_w * 0.5 + 0.16) * s, f * H + 0.55, 0.8), true)
	if not tower and str(_s["roof"]) == "flat":
		HouseProps.dish(d, Vector3(_w * 0.5 - 1.2, top, _d * 0.5 - 1.2))
