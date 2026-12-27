class_name HouseProps
extends RefCounted
## قطع أثاث وديكور من صناديق، تُضاف إلى مجسم مدمج فلا تزيد أوامر الرسم لكل قطعة.
## box: دالة (الموضع، المقاس، اللون، صلب).  p: نقطة على الأرض.  turn: القطعة ممتدة على محور Z.

const WOOD := Color(0.45, 0.29, 0.16)
const DARK := Color(0.12, 0.12, 0.14)
const WHITE := Color(0.93, 0.92, 0.88)
const METAL := Color(0.62, 0.64, 0.68)
const CLAY := Color(0.68, 0.36, 0.22)
const LEAF := Color(0.20, 0.50, 0.22)
const LIGHT := Color(1.0, 0.86, 0.50)

static func tone(n: int, s: float = 0.55, v: float = 0.72) -> Color:
	return Color.from_hsv(fmod(absf(float(n)) * 0.173 + 0.03, 1.0), s, v)

# قطعة بإزاحة وحجم يدوران مع الجدار
static func _put(box: Callable, p: Vector3, off: Vector3, size: Vector3, color: Color, turn: bool) -> void:
	if turn:
		off = Vector3(off.z, off.y, off.x)
		size = Vector3(size.z, size.y, size.x)
	box.call(p + off, size, color, false)

static func plant(box: Callable, p: Vector3, big: bool = false) -> void:
	var k := 1.5 if big else 1.0
	box.call(p + Vector3(0, 0.17, 0) * k, Vector3(0.34, 0.34, 0.34) * k, CLAY, false)
	box.call(p + Vector3(0, 0.52, 0) * k, Vector3(0.44, 0.36, 0.44) * k, LEAF, false)
	box.call(p + Vector3(0.06, 0.78, -0.04) * k, Vector3(0.26, 0.24, 0.26) * k, LEAF.lightened(0.15), false)

static func rug(box: Callable, p: Vector3, size: Vector2, color: Color) -> void:
	box.call(p + Vector3(0, 0.052, 0), Vector3(size.x, 0.012, size.y), color.darkened(0.3), false)
	box.call(p + Vector3(0, 0.062, 0), Vector3(size.x - 0.3, 0.012, size.y - 0.3), color, false)

static func lamp(box: Callable, ceiling: Vector3) -> void:
	box.call(ceiling + Vector3(0, -0.12, 0), Vector3(0.04, 0.24, 0.04), DARK, false)
	box.call(ceiling + Vector3(0, -0.28, 0), Vector3(0.46, 0.12, 0.46), LIGHT, false)

static func picture(box: Callable, p: Vector3, turn: bool, n: int) -> void:
	_put(box, p, Vector3.ZERO, Vector3(0.68, 0.52, 0.04), WOOD.darkened(0.3), turn)
	_put(box, p, Vector3.ZERO, Vector3(0.56, 0.40, 0.06), tone(n, 0.35, 0.9), turn)
	_put(box, p, Vector3(0, -0.11, 0), Vector3(0.56, 0.18, 0.07), tone(n + 3, 0.5, 0.55), turn)

# خزانة رفوف فيها كتب وأوانٍ
static func shelf(box: Callable, p: Vector3, turn: bool, n: int, tall: bool = false) -> void:
	var levels := 3 if tall else 2
	for side in [-0.76, 0.76]:
		_put(box, p, Vector3(side, levels * 0.24, 0), Vector3(0.07, levels * 0.48, 0.36), WOOD, turn)
	for l in range(levels):
		_put(box, p, Vector3(0, 0.06 + l * 0.46, 0), Vector3(1.46, 0.06, 0.36), WOOD, turn)
		for i in range(5):
			var h := 0.18 + float((n + i * 3 + l) % 3) * 0.06
			_put(box, p, Vector3(-0.54 + i * 0.27, 0.09 + l * 0.46 + h * 0.5, 0), Vector3(0.16, h, 0.22), tone(n + i + l * 2), turn)

# جلسة عربية أرضية بمساند
static func majlis(box: Callable, p: Vector3, length: float, turn: bool, back: float, n: int) -> void:
	var cloth := tone(n, 0.65, 0.55)
	_put(box, p, Vector3(0, 0.13, 0), Vector3(length, 0.22, 0.66), cloth, turn)
	_put(box, p, Vector3(0, 0.45, back * 0.27), Vector3(length, 0.44, 0.14), cloth.darkened(0.25), turn)
	var count := int(length / 0.9)
	for i in range(count):
		var x := -length * 0.5 + 0.45 + i * 0.9
		_put(box, p, Vector3(x, 0.36, back * 0.14), Vector3(0.52, 0.26, 0.16), tone(n + 2 + i % 2, 0.45, 0.85), turn)

static func table_set(box: Callable, p: Vector3, n: int) -> void:
	box.call(p + Vector3(0, 0.40, 0), Vector3(1.2, 0.08, 0.8), WOOD, false)
	box.call(p + Vector3(0, 0.19, 0), Vector3(0.9, 0.38, 0.5), WOOD.darkened(0.35), false)
	box.call(p + Vector3(-0.25, 0.53, 0), Vector3(0.18, 0.18, 0.18), METAL, false) # إبريق
	for i in range(3):
		box.call(p + Vector3(0.05 + i * 0.18, 0.48, 0.12), Vector3(0.08, 0.09, 0.08), WHITE, false)
	box.call(p + Vector3(0.35, 0.47, -0.18), Vector3(0.3, 0.05, 0.3), tone(n, 0.7, 0.85), false)

static func kitchen_top(box: Callable, p: Vector3, turn: bool) -> void:
	_put(box, p, Vector3(-0.9, 0.02, 0), Vector3(0.7, 0.04, 0.5), METAL, turn)
	_put(box, p, Vector3(-0.9, 0.17, -0.18), Vector3(0.05, 0.3, 0.05), METAL, turn)
	for i in range(2):
		_put(box, p, Vector3(0.1 + i * 0.6, 0.02, 0), Vector3(0.4, 0.04, 0.4), DARK, turn)
		_put(box, p, Vector3(0.1 + i * 0.6, 0.15, 0), Vector3(0.3, 0.22, 0.3), METAL.darkened(0.15 * i), turn)

static func wardrobe(box: Callable, p: Vector3, turn: bool) -> void:
	_put(box, p, Vector3(0, 1.05, 0), Vector3(1.5, 2.1, 0.55), WOOD.darkened(0.2), turn)
	for side in [-0.06, 0.06]:
		_put(box, p, Vector3(side, 1.1, 0.29), Vector3(0.03, 0.5, 0.05), METAL, turn)
	_put(box, p, Vector3(0, 1.05, 0.28), Vector3(0.02, 1.95, 0.02), DARK, turn)

static func bed(box: Callable, p: Vector3, n: int) -> void:
	box.call(p + Vector3(0, 0.22, 0), Vector3(1.7, 0.44, 2.3), WOOD, false)
	box.call(p + Vector3(0, 0.50, 0.2), Vector3(1.6, 0.14, 1.75), tone(n, 0.5, 0.7), false)
	box.call(p + Vector3(0, 0.53, -0.85), Vector3(1.1, 0.16, 0.42), WHITE, false)
	box.call(p + Vector3(0, 0.70, -1.12), Vector3(1.7, 0.9, 0.1), WOOD.darkened(0.3), false)

static func television(box: Callable, p: Vector3, turn: bool) -> void:
	_put(box, p, Vector3(0, 0.22, 0), Vector3(1.4, 0.44, 0.4), WOOD.darkened(0.3), turn)
	_put(box, p, Vector3(0, 0.90, 0), Vector3(1.15, 0.68, 0.08), DARK, turn)
	_put(box, p, Vector3(0, 0.50, 0), Vector3(0.3, 0.12, 0.2), DARK, turn)

static func cooler(box: Callable, p: Vector3) -> void:
	box.call(p + Vector3(0, 0.5, 0), Vector3(0.36, 1.0, 0.36), WHITE, false)
	box.call(p + Vector3(0, 1.2, 0), Vector3(0.28, 0.4, 0.28), Color(0.5, 0.75, 0.95), false)

static func sacks(box: Callable, p: Vector3, n: int) -> void:
	for i in range(3):
		var at := p + Vector3(i * 0.55, 0, 0.12 * (i % 2))
		box.call(at + Vector3(0, 0.3, 0), Vector3(0.48, 0.6, 0.42), Color(0.74, 0.62, 0.42).darkened(0.08 * i), false)
		box.call(at + Vector3(0, 0.63, 0), Vector3(0.36, 0.08, 0.32), tone(n + i, 0.7, 0.6), false)

static func produce(box: Callable, p: Vector3, turn: bool, n: int) -> void:
	_put(box, p, Vector3(0, 0.3, 0), Vector3(1.5, 0.6, 0.7), WOOD, turn)
	var colors := [Color(0.85, 0.2, 0.14), Color(0.95, 0.6, 0.1), Color(0.3, 0.62, 0.18)]
	for i in range(3):
		for k in range(3):
			_put(box, p, Vector3(-0.5 + i * 0.5, 0.67, -0.2 + k * 0.2), Vector3(0.18, 0.15, 0.16), colors[(n + i) % 3], turn)

# —— الخارج ——
static func lantern(box: Callable, p: Vector3) -> void:
	box.call(p, Vector3(0.18, 0.3, 0.18), LIGHT, false)
	box.call(p + Vector3(0, 0.19, 0), Vector3(0.26, 0.07, 0.26), DARK, false)

static func bench(box: Callable, p: Vector3) -> void:
	box.call(p + Vector3(0, 0.45, 0), Vector3(1.6, 0.08, 0.45), WOOD, false)
	box.call(p + Vector3(0, 0.82, -0.2), Vector3(1.6, 0.34, 0.06), WOOD, false)
	for side in [-0.7, 0.7]:
		box.call(p + Vector3(side, 0.21, 0), Vector3(0.08, 0.42, 0.42), DARK, false)

static func mat(box: Callable, p: Vector3, n: int) -> void:
	box.call(p + Vector3(0, 0.035, 0), Vector3(1.3, 0.02, 0.7), tone(n, 0.6, 0.4), false)

static func air_unit(box: Callable, p: Vector3, turn: bool) -> void:
	_put(box, p, Vector3.ZERO, Vector3(0.9, 0.55, 0.32), WHITE.darkened(0.08), turn)
	for i in range(3):
		_put(box, p, Vector3(0, -0.14 + i * 0.14, 0), Vector3(0.7, 0.05, 0.36), METAL, turn)

static func dish(box: Callable, p: Vector3) -> void:
	box.call(p + Vector3(0, 0.45, 0), Vector3(0.08, 0.9, 0.08), METAL, false)
	box.call(p + Vector3(0, 1.0, 0), Vector3(0.9, 0.9, 0.08), WHITE, false)
	box.call(p + Vector3(0, 1.0, 0.28), Vector3(0.06, 0.06, 0.5), METAL, false)

static func flower_box(box: Callable, p: Vector3, turn: bool, n: int) -> void:
	_put(box, p, Vector3.ZERO, Vector3(1.3, 0.2, 0.26), CLAY, turn)
	for i in range(5):
		_put(box, p, Vector3(-0.48 + i * 0.24, 0.17, 0), Vector3(0.18, 0.16, 0.2), LEAF, turn)
		if i % 2 == 0:
			_put(box, p, Vector3(-0.48 + i * 0.24, 0.29, 0), Vector3(0.1, 0.09, 0.1), tone(n + i, 0.75, 0.95), turn)
