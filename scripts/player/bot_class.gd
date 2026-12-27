class_name BotClass
extends RefCounted
## أصناف الأعداء: خصائص القتال والشكل لكل صنف.

const SOLDIERS := [
	{"name": "جندي", "hp": 1.0, "speed": 1.0, "damage": 1.0, "scale": 1.0, "cadence": 1.0, "burst": Vector2i(2, 3), "mag": 12, "advance": 22.0, "retreat": 6.5, "range": 42.0},
	{"name": "سريع", "hp": 0.75, "speed": 1.3, "damage": 0.85, "scale": 0.95, "cadence": 0.8, "burst": Vector2i(2, 3), "mag": 16, "advance": 12.0, "retreat": 3.5, "range": 36.0},
	{"name": "مدرّع", "hp": 1.9, "speed": 0.78, "damage": 1.0, "scale": 1.05, "cadence": 1.1, "burst": Vector2i(2, 3), "mag": 12, "advance": 18.0, "retreat": 4.0, "range": 42.0},
	{"name": "قنّاص", "hp": 0.8, "speed": 0.85, "damage": 3.0, "scale": 1.0, "cadence": 2.3, "burst": Vector2i(1, 1), "mag": 5, "advance": 40.0, "retreat": 16.0, "range": 62.0},
	{"name": "رشّاش", "hp": 2.2, "speed": 0.68, "damage": 0.85, "scale": 1.1, "cadence": 1.5, "burst": Vector2i(6, 8), "mag": 40, "advance": 20.0, "retreat": 4.0, "range": 40.0},
	{"name": "قائد", "hp": 1.4, "speed": 1.05, "damage": 1.3, "scale": 1.04, "cadence": 0.9, "burst": Vector2i(3, 4), "mag": 20, "advance": 24.0, "retreat": 8.0, "range": 42.0},
]
const ZOMBIES := [
	{"name": "زومبي", "hp": 1.0, "speed": 1.0, "damage": 1.0, "scale": 1.0},
	{"name": "عدّاء", "hp": 0.65, "speed": 1.45, "damage": 0.8, "scale": 0.9},
	{"name": "ضخم", "hp": 2.6, "speed": 0.7, "damage": 1.8, "scale": 1.3},
	{"name": "زاحف", "hp": 0.8, "speed": 0.55, "damage": 0.9, "scale": 1.0},
]
# ترتيب ثابت حتى تظهر الأصناف المختلفة في كل جولة
const SOLDIER_MIX := [0, 1, 2, 3, 0, 4, 5, 1]
const ZOMBIE_MIX := [0, 0, 1, 0, 3, 1, 2, 0]

static var _soldiers := 0
static var _zombies := 0

static func next_soldier() -> int:
	_soldiers += 1
	return SOLDIER_MIX[(_soldiers - 1) % SOLDIER_MIX.size()]

static func next_zombie() -> int:
	_zombies += 1
	return ZOMBIE_MIX[(_zombies - 1) % ZOMBIE_MIX.size()]

# سلاح كل صنف: [المجسم، الطول بالمتر]
const GUNS := [
	["assault_rifle", 0.85], ["smg", 0.62], ["assault_rifle", 0.85],
	["sniper", 1.10], ["shotgun", 0.95], ["assault_rifle", 0.85],
]
# موضع السلاح بالنسبة لعظمة اليد اليمنى (محسوب من وضعية التصويب)
static func grip(model: String) -> Transform3D:
	if model == "swat":
		return Transform3D(Vector3(-0.00042, 0.00999, -0.00014), Vector3(-0.009835, -0.000389, 0.001769), Vector3(0.001762, 0.000212, 0.009841), Vector3(-0.000226, 0.000692, 0.000026))
	return Transform3D(Vector3(-0.000764, 0.009952, 0.000616), Vector3(-0.009591, -0.000902, 0.002682), Vector3(0.002724, -0.000385, 0.009614), Vector3(-0.000245, 0.000679, 0.000097))
