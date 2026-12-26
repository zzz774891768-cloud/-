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

static func _data() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg

static func level(key: String) -> int:
	return int(_data().get_value("upgrades", key, 0))

static func city_level(id: String) -> int:
	return int(_data().get_value("cities", id, 0))

static func reset() -> void:
	_data().clear()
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
