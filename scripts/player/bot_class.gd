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
]
# ترتيب ثابت حتى تظهر الأصناف المختلفة في كل جولة
const SOLDIER_MIX := [0, 1, 2, 3, 0, 4, 5, 1]
const ZOMBIE_MIX := [0, 0, 1, 0, 0, 1, 2, 0]

static var _soldiers := 0
static var _zombies := 0

static func next_soldier() -> int:
	_soldiers += 1
	return SOLDIER_MIX[(_soldiers - 1) % SOLDIER_MIX.size()]

static func next_zombie() -> int:
	_zombies += 1
	return ZOMBIE_MIX[(_zombies - 1) % ZOMBIE_MIX.size()]

static func gear(team: String, v: int, zombie: bool) -> Mesh:
	if zombie:
		if v == 0:
			return null
		return MeshKit.build("zgear_%d" % v, _fill_zombie.bind(v))
	return MeshKit.build("gear_%s_%d" % [team, v], _fill_gear.bind(team, v))

static func gun(v: int) -> Mesh:
	return MeshKit.build("botgun_%d" % v, _fill_gun.bind(v))

static func _fill_zombie(b: StaticBatch, v: int) -> void:
	var I := Transform3D.IDENTITY
	if v == 1:
		b.cylinder(I, Vector3(0, 1.74, 0), 0.19, 0.19, 0.07, Color(0.85, 0.08, 0.06))
		b.box(I, Vector3(0.08, 1.64, 0.20), Vector3(0.07, 0.24, 0.03), Color(0.85, 0.08, 0.06), false)
	else:
		for x in [-0.34, 0.34]:
			b.box(I, Vector3(x, 1.47, 0), Vector3(0.26, 0.14, 0.30), Color(0.36, 0.20, 0.10), false)
			b.box(I, Vector3(x, 1.59, 0), Vector3(0.06, 0.14, 0.06), Color(0.75, 0.72, 0.65), false)
		b.box(I, Vector3(0, 1.20, -0.17), Vector3(0.44, 0.40, 0.08), Color(0.30, 0.18, 0.10), false)

static func _fill_gear(b: StaticBatch, team: String, v: int) -> void:
	var I := Transform3D.IDENTITY
	var tc := GameState.get_team_color(team)
	var dark := tc.darkened(0.6)
	var cloth := tc.darkened(0.35)
	var black := Color(0.07, 0.08, 0.10)
	match v:
		0: # جندي: خوذة ونظارة وواقيات كتف
			b.sphere(I, Vector3(0, 1.76, 0), 0.175, 0.20, dark)
			b.box(I, Vector3(0, 1.66, -0.13), Vector3(0.24, 0.06, 0.07), black, false)
			for x in [-0.27, 0.27]:
				b.box(I, Vector3(x, 1.40, 0), Vector3(0.13, 0.09, 0.19), dark, false)
		1: # سريع: عصابة رأس ولثام وحقيبة صغيرة
			b.cylinder(I, Vector3(0, 1.75, 0), 0.17, 0.17, 0.07, tc)
			b.box(I, Vector3(0, 1.60, -0.13), Vector3(0.22, 0.10, 0.07), cloth, false)
			b.box(I, Vector3(0, 1.22, 0.21), Vector3(0.26, 0.32, 0.13), dark, false)
		2: # مدرّع: خوذة كاملة بواقي وجه ودرع
			b.sphere(I, Vector3(0, 1.75, 0), 0.20, 0.27, dark)
			b.box(I, Vector3(0, 1.66, -0.17), Vector3(0.30, 0.17, 0.04), Color(0.35, 0.65, 0.80), false)
			b.box(I, Vector3(0, 1.22, 0), Vector3(0.50, 0.46, 0.40), dark, false)
			b.box(I, Vector3(0, 1.22, -0.215), Vector3(0.32, 0.26, 0.04), tc, false)
			for x in [-0.31, 0.31]:
				b.box(I, Vector3(x, 1.42, 0), Vector3(0.18, 0.14, 0.26), black, false)
		3: # قنّاص: غطاء رأس تمويهي ووشاح طويل
			var camo := Color(0.34, 0.38, 0.22)
			b.sphere(I, Vector3(0, 1.75, 0.03), 0.21, 0.25, camo)
			b.box(I, Vector3(0, 1.57, -0.12), Vector3(0.26, 0.10, 0.09), camo.darkened(0.25), false)
			b.box(I, Vector3(0, 1.20, 0.20), Vector3(0.46, 0.66, 0.07), camo.darkened(0.15), false)
			for x in [-0.2, 0.0, 0.2]:
				b.box(I, Vector3(x, 0.84, 0.21), Vector3(0.10, 0.16, 0.05), camo, false)
			b.box(I, Vector3(0, 1.46, 0), Vector3(0.52, 0.07, 0.34), tc, false)
		4: # رشّاش: خوذة عريضة وأحزمة ذخيرة وحقيبة كبيرة
			b.cylinder(I, Vector3(0, 1.79, 0), 0.13, 0.22, 0.13, dark)
			b.box(I, Vector3(0, 1.22, 0), Vector3(0.48, 0.42, 0.38), cloth, false)
			for i in range(6):
				b.box(I, Vector3(-0.19 + i * 0.076, 1.04 + i * 0.076, -0.21), Vector3(0.055, 0.11, 0.035), Color(0.85, 0.66, 0.20), false)
			b.box(I, Vector3(0, 1.25, 0.30), Vector3(0.42, 0.52, 0.22), black, false)
		5: # قائد: بيريه أحمر وكتّافات ذهبية
			b.cylinder(I, Vector3(0.02, 1.80, 0), 0.15, 0.18, 0.07, Color(0.62, 0.06, 0.08))
			b.box(I, Vector3(0.06, 1.83, -0.15), Vector3(0.06, 0.05, 0.02), Color(0.95, 0.78, 0.20), false)
			b.box(I, Vector3(0, 1.66, -0.13), Vector3(0.22, 0.05, 0.06), black, false)
			for x in [-0.27, 0.27]:
				b.box(I, Vector3(x, 1.42, 0), Vector3(0.14, 0.05, 0.20), Color(0.95, 0.78, 0.20), false)
			b.box(I, Vector3(0, 1.08, 0.19), Vector3(0.40, 0.72, 0.04), cloth, false)

static func _fill_gun(b: StaticBatch, v: int) -> void:
	var I := Transform3D.IDENTITY
	var metal := Color(0.11, 0.12, 0.14)
	var wood := Color(0.36, 0.22, 0.12)
	var length: float = [0.46, 0.34, 0.50, 0.90, 0.66, 0.44][v]
	var thick := 0.10 if v == 4 else 0.06
	b.box(I, Vector3(0, 0.02, 0.10 - length * 0.5), Vector3(thick * 0.85, thick, length), metal, false)
	b.box(I, Vector3(0, -0.06, 0.05), Vector3(0.044, 0.11, 0.058), metal, false, null, 0.0, Vector3(0.26, 0, 0))
	if v != 1:
		b.box(I, Vector3(0, -0.01, 0.17), Vector3(0.05, 0.09, 0.16), wood if v == 3 else metal, false)
	if v == 3:
		b.box(I, Vector3(0, 0.09, -0.08), Vector3(0.045, 0.045, 0.24), Color(0.04, 0.05, 0.08), false)
	if v == 4:
		b.box(I, Vector3(0, -0.08, -0.16), Vector3(0.13, 0.13, 0.13), Color(0.22, 0.28, 0.14), false)
