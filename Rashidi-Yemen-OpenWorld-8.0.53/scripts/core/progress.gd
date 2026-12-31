class_name Progress
extends RefCounted
## التقدم الدائم: مستويات المدن وتطويرات اللاعب (user://progress.cfg)

const PATH := "user://progress.cfg"
const CITY_COSTS := [300, 600, 1000]
const UPGRADE_MAX := 5
const UPGRADES := {
	"health": {"name": "الصحة (+10)", "cost": 200},
	"armor": {"name": "الدرع (+10)", "cost": 180},
	"damage": {"name": "ضرر السلاح (+8%)", "cost": 250},
	"energy": {"name": "الطاقة (+10)", "cost": 150},
}

static var _cfg: ConfigFile = null
static var _last_save := 0

static func _data() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg

static func level(key: String) -> int:
	return int(_data().get_value("upgrades", key, 0))

static func city_level(id: String) -> int:
	if GameState.is_multiplayer and GameState.multiplayer_city_levels.has(id):
		return clampi(int(GameState.multiplayer_city_levels[id]), 0, 3)
	return clampi(int(_data().get_value("cities", id, 0)), 0, 3)

static func reset() -> void:
	_data().clear()
	_data().save(PATH)

static func mission_index() -> int:
	return int(_data().get_value("missions", "index", 0))

static func mission_count() -> int:
	return int(_data().get_value("missions", "count", 0))

static func set_mission_count(value: int) -> void:
	_data().set_value("missions", "count", value)
	# الكتابة المتكررة على الهاتف تسبب تقطيعاً: نحفظ كل 5 ثوانٍ على الأكثر
	if Time.get_ticks_msec() - _last_save > 5000:
		flush()

static func flush() -> void:
	_last_save = Time.get_ticks_msec()
	_data().save(PATH)

# يسجّل عنصراً مرة واحدة ويعيد عدد العناصر المسجلة
static func mark_seen(id: String) -> int:
	var seen: Array = _data().get_value("missions", "seen", [])
	if not seen.has(id):
		seen = seen.duplicate()
		seen.append(id)
		_data().set_value("missions", "seen", seen)
		_data().set_value("missions", "count", seen.size())
		_data().save(PATH)
	return seen.size()

static func complete_mission() -> void:
	_data().set_value("missions", "index", mission_index() + 1)
	_data().set_value("missions", "count", 0)
	_data().set_value("missions", "seen", [])
	_data().save(PATH)

static func upgrade_cost(key: String) -> int:
	return int(UPGRADES[key]["cost"]) * (level(key) + 1)

static func buy_upgrade(key: String) -> bool:
	if level(key) >= UPGRADE_MAX or not GameState.spend_money(upgrade_cost(key), "تطوير"):
		return false
	_data().set_value("upgrades", key, level(key) + 1)
	_data().save(PATH)
	return true

static func buy_city(id: String) -> bool:
	var lv := city_level(id)
	if lv >= CITY_COSTS.size() or not GameState.spend_money(CITY_COSTS[lv], "تطوير مدينة"):
		return false
	_data().set_value("cities", id, lv + 1)
	_data().save(PATH)
	return true
