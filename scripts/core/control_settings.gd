class_name ControlSettings
extends RefCounted
## تخصيص التحكم: أحجام الأزرار وأماكنها والحساسية ونعومة النظر (user://controls.cfg)

const PATH := "user://controls.cfg"
const DEFAULTS := {"sens_x": 1.0, "sens_y": 1.0, "sens_ads": 0.48, "smooth": 0.35}

static var _cfg: ConfigFile = null

static func _data() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg

static func value(key: String) -> float:
	return float(_data().get_value("look", key, DEFAULTS[key]))

static func set_value(key: String, amount: float) -> void:
	_data().set_value("look", key, amount)

static func button_scale(key: String) -> float:
	return clampf(float(_data().get_value("scale", key, 1.0)), 0.7, 1.7)

static func set_button_scale(key: String, amount: float) -> void:
	_data().set_value("scale", key, clampf(amount, 0.7, 1.7))

static func button_offset(key: String) -> Vector2:
	var stored: Vector2 = _data().get_value("offset", key, Vector2.ZERO)
	return stored

static func set_button_offset(key: String, amount: Vector2) -> void:
	_data().set_value("offset", key, amount)

static func save() -> void:
	_data().save(PATH)

static func reset() -> void:
	_data().clear()
	_data().save(PATH)
